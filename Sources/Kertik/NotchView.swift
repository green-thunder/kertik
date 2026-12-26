import Combine
import SwiftUI

/// The notch while it is open, and on its way there and back. The window server plays these movements by itself,
/// so nothing the app is busy with at the time can hold them up.
@MainActor final class NotchView: NSView {
    private let model: NotchModel
    private let glow = CAShapeLayer(), outline = CAShapeLayer()
    private let inside = FlippedView()
    private let landscape: LandscapeView, open: NSView, closed: NSView
    private let moves = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    private var shown: (isOpen: Bool, rect: CGRect, hasNotch: Bool)?
    private var watches: Set<AnyCancellable> = []

    init(_ model: NotchModel) {
        self.model = model
        landscape = LandscapeView(snows: moves)
        (open, closed) = (host(OpenView(model: model)), host(ItemView(model: model)))
        super.init(frame: .zero)
        wantsLayer = true
        // Of the outline alone: a shadow of what is inside would be blurred again for every snowflake that moves.
        (glow.shadowOpacity, glow.shadowRadius, glow.shadowOffset) = (0, 12, CGSize(width: 0, height: 4))
        layer?.addSublayer(glow)
        inside.wantsLayer = true
        inside.layer?.backgroundColor = .black
        inside.layer?.mask = outline
        inside.autoresizingMask = [.width, .height]
        addSubview(inside)
        model.objectWillChange.merge(with: model.tools.objectWillChange).receive(on: DispatchQueue.main).sink { [weak self] in self?.show() }.store(in: &watches)
        model.nowPlaying.$artwork.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.paint() }.store(in: &watches)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        show()
    }

    private func show() {
        let isOpen = model.isOpen, size = isOpen ? model.openSize : model.closedSize
        let rect = CGRect(x: bounds.midX - size.width / 2 + (isOpen ? 0 : model.closedOffset), y: 0, width: size.width, height: size.height)
        paint()
        guard shown == nil || shown! != (isOpen, rect, model.hasNotch) else { return }
        let before = shown, turns = before?.isOpen != isOpen, animated = moves && before != nil && (isOpen || before!.isOpen)
        shown = (isOpen, rect, model.hasNotch)
        let spring = animated ? CASpringAnimation(perceptualDuration: turns ? 0.38 : 0.3, bounce: turns ? 0.14 : 0) : nil

        if isOpen {
            for view in [landscape, open] {
                view.frame = rect
                if view.superview == nil { inside.addSubview(view) }
            }
            // The snow stays on the lower edge while that moves.
            if let spring, let before {
                let slide = spring.copy() as! CASpringAnimation
                (slide.keyPath, slide.fromValue, slide.toValue, slide.isAdditive) = ("position.y", before.rect.height - rect.height, 0, true)
                landscape.layer?.add(slide, forKey: turns ? "open" : nil)
            }
        } else {
            closed.frame = rect
        }
        if !model.hasNotch, closed.superview == nil { inside.addSubview(closed) }
        if turns {
            for (view, isShown) in [(landscape, isOpen), (open, isOpen), (closed, !isOpen && !model.hasNotch)] { fade(view, isShown, spring != nil) }
            if !isOpen {
                // Off the window everything in it rests.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                    guard let self, shown?.isOpen == false else { return }
                    for view in [landscape, open] { view.removeFromSuperview() }
                }
            }
        }

        let path = NotchShape(top: isOpen ? 12 : model.hasNotch ? 0 : 6, bottom: isOpen ? 24 : 9).path(in: rect).cgPath
        still {
            for (layer, key) in [(outline, "path"), (glow, "path"), (glow, "shadowPath")] {
                if let spring {
                    let grow = spring.copy() as! CASpringAnimation
                    (grow.keyPath, grow.fromValue, grow.toValue) = (key, (layer.presentation() ?? layer).value(forKey: key), path)
                    layer.add(grow, forKey: key)
                } else {
                    layer.removeAnimation(forKey: key)
                }
                layer.setValue(path, forKey: key)
            }
            let dark: Float = isOpen ? 0.35 : 0
            if spring != nil {
                let fade = CABasicAnimation(keyPath: "shadowOpacity")
                (fade.fromValue, fade.toValue, fade.duration) = ((glow.presentation() ?? glow).shadowOpacity, dark, 0.3)
                glow.add(fade, forKey: "dark")
            }
            glow.shadowOpacity = dark
        }
    }

    private func fade(_ view: NSView, _ isShown: Bool, _ animated: Bool) {
        let from = (view.layer?.presentation() ?? view.layer)?.opacity ?? 0
        view.alphaValue = isShown ? 1 : 0
        guard animated else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        (fade.fromValue, fade.toValue, fade.duration) = (view.superview == nil ? 0 : from, isShown ? 1 : 0, 0.25)
        view.layer?.add(fade, forKey: "fade")
    }

    private func paint() {
        landscape.show(.now, art: model.tab == .music ? model.nowPlaying.artwork : nil)
        landscape.travel(to: model.tabs.firstIndex(of: model.tab) ?? 0,
                         isHigh: model.tab == .home || model.tab == .rest && [.run, .fish].contains(model.activity), animated: moves && shown?.isOpen == true)
    }

    private func still(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}

final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// A SwiftUI view that takes whatever size it is given.
@MainActor func host(_ content: some View) -> NSView {
    let view = FirstClickHostingView(rootView: content)
    view.sizingOptions = []
    view.wantsLayer = true
    return view
}
