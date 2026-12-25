import SwiftUI

/// Something small for a pause: two games and breathing.
struct BreakView: View {
    @ObservedObject var model: NotchModel
    @AppStorage("bestRun") private var bestRun = 0
    @AppStorage("bestFish") private var bestFish = 0

    var body: some View {
        Group {
            switch model.activity {
            case .run: GameView(model: model, best: $bestRun, hint: "Space or a click jumps", make: { RunGame(width: $0) }, onQuit: quit)
            case .fish: GameView(model: model, best: $bestFish, hint: "The pointer or the arrow keys move the cub", make: { FishGame(width: $0) }, onQuit: quit)
            case .breathe: BreatheView(onQuit: quit).onAppear { model.holdsOpen = true }
            case nil: choices
            }
        }
        .onDisappear(perform: quit)
    }

    private func quit() {
        model.activity = nil
        model.holdsOpen = false
    }

    private var choices: some View {
        HStack(spacing: 12) {
            Choice(activity: .run, detail: bestRun > 0 ? "Best \(bestRun)" : "Jump over the pines", model: model) {
                HStack(alignment: .bottom, spacing: 14) { PetView(mood: .run, pixel: 2); SpriteView(sprite: .pine(15)) }
            }
            Choice(activity: .fish, detail: bestFish > 0 ? "Best \(bestFish)" : "Mind the ice", model: model) {
                HStack(alignment: .bottom, spacing: 10) { PetView(pixel: 2); SpriteView(sprite: .fish).padding(.bottom, 26) }
            }
            Choice(activity: .breathe, detail: "Slow down for a minute", model: model) { PetView(mood: .sleep, pixel: 2) }
        }
        .padding(.horizontal, -8)
    }
}

/// A scene on the snow; a click starts it.
private struct Choice<Scene: View>: View {
    let activity: Activity, detail: String, model: NotchModel
    @ViewBuilder let scene: Scene
    @State private var hovering = false

    var body: some View {
        Button { model.activity = activity } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(activity.rawValue).font(.system(size: 17, weight: .bold))
                Text(detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                Spacer(minLength: 0)
                scene.offset(y: 9)
            }
            .padding(.horizontal, 10).padding(.top, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background {
                // Light from above on the one the pointer is at.
                LinearGradient(colors: [.white.opacity(hovering ? 0.14 : 0), .clear], startPoint: .top, endPoint: .bottom)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

private struct SpriteView: View {
    let sprite: Sprite
    var body: some View {
        let picture = sprite.picture
        Image(decorative: picture, scale: 1).interpolation(.none).resizable()
            .frame(width: CGFloat(picture.width) * 2, height: CGFloat(picture.height) * 2)
    }
}

private struct GameView: View {
    let model: NotchModel
    @Binding var best: Int
    let hint: String, make: (Double) -> any Game, onQuit: () -> Void
    @State private var score = 0
    @State private var isOver = false
    @State private var round = 0

    var body: some View {
        ZStack(alignment: .top) {
            GameField(make: make, onScore: { score = $0 }, onEnd: end, onQuit: onQuit)
                .id(round)
                // The whole width of the panel, down to the snow.
                .padding(.horizontal, -30).padding(.bottom, -18)
            HStack(spacing: 10) {
                IconButton("Back", icon: "chevron.left", action: onQuit)
                PixelTime(text: "\(score)", pixel: 3)
                Spacer()
                Text(isOver ? "Best \(best)" : hint).font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
            }
            if isOver {
                Button("Play again", action: start).buttonStyle(PillButton(prominent: true)).keyboardShortcut(.space, modifiers: [])
                    .frame(maxHeight: .infinity).padding(.bottom, 30)
            }
        }
        .onAppear { model.holdsOpen = true }
    }

    private func start() {
        (score, isOver) = (0, false)
        round += 1
        model.holdsOpen = true
    }
    private func end() {
        best = max(best, score)
        isOver = true
        model.holdsOpen = false
    }
}

struct BreathPattern: Hashable {
    struct Step: Hashable { let title: String, seconds: Int, isWide: Bool }
    let name: String, steps: [Step]

    private static func make(_ name: String, _ inhale: Int, _ hold: Int, _ exhale: Int, _ rest: Int) -> BreathPattern {
        BreathPattern(name: name, steps: [
            Step(title: "Breathe in", seconds: inhale, isWide: true), Step(title: "Hold", seconds: hold, isWide: true),
            Step(title: "Breathe out", seconds: exhale, isWide: false), Step(title: "Hold", seconds: rest, isWide: false),
        ].filter { $0.seconds > 0 })
    }
    static let all = [make("Calm 5-5", 5, 0, 5, 0), make("Box 4-4-4-4", 4, 4, 4, 4), make("Sleep 4-7-8", 4, 7, 8, 0)]

    /// What to do that many seconds after the start, how long still, and how many breaths are behind.
    func at(_ elapsed: Int) -> (step: Step, left: Int, breaths: Int) {
        let round = steps.reduce(0) { $0 + $1.seconds }
        var rest = max(0, elapsed) % round
        for step in steps {
            if rest < step.seconds { return (step, step.seconds - rest, max(0, elapsed) / round) }
            rest -= step.seconds
        }
        fatalError("unreachable: rest is less than the round")
    }
}

private struct BreatheView: View {
    let onQuit: () -> Void
    @State private var pattern = BreathPattern.all[0]
    @State private var start = Date()

    var body: some View {
        ZStack(alignment: .topLeading) {
            IconButton("Back", icon: "chevron.left", action: onQuit)
            HStack(spacing: 36) {
                TimelineView(.periodic(from: start, by: 1)) { context in
                    let now = pattern.at(Int(context.date.timeIntervalSince(start).rounded()))
                    HStack(spacing: 32) {
                        ZStack {
                            BreathCircle(isWide: now.step.isWide, seconds: Double(now.left)).id(start)
                            PetView(mood: .sleep, pixel: 2)
                        }
                        .frame(width: 140, height: 140)
                        VStack(alignment: .leading, spacing: 10) {
                            Text(now.step.title).font(.system(size: 22, weight: .bold))
                            HStack(alignment: .bottom, spacing: 12) {
                                PixelTime(text: "\(now.left)", pixel: 5)
                                if now.breaths > 0 {
                                    Text("^[\(now.breaths) breath](inflect: true)").font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                                }
                            }
                        }
                        .frame(width: 150, alignment: .leading)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(BreathPattern.all, id: \.self) { choice in
                        Button(choice.name) { (pattern, start) = (choice, Date()) }
                            .buttonStyle(PillButton(prominent: choice == pattern))
                            .accessibilityAddTraits(choice == pattern ? .isSelected : [])
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Grows while breathing in and shrinks while breathing out. The window server moves it.
private struct BreathCircle: NSViewRepresentable {
    let isWide: Bool, seconds: Double
    func makeNSView(context: Context) -> BreathCircleView { BreathCircleView() }
    func updateNSView(_ view: BreathCircleView, context: Context) { view.breathe(isWide: isWide, seconds: seconds) }
}

private final class BreathCircleView: NSView {
    private static let small = 0.5
    private let edge = CAShapeLayer(), air = CAGradientLayer(), round = CAShapeLayer()
    private var isWide = false

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        (edge.fillColor, edge.strokeColor, edge.lineWidth) = (nil, CGColor(gray: 1, alpha: 0.18), 2)
        air.colors = [NSColor(.ice).withAlphaComponent(0.75).cgColor, NSColor(.lavender).withAlphaComponent(0.75).cgColor]
        air.mask = round
        layer?.addSublayer(air)
        layer?.addSublayer(edge)
        air.transform = CATransform3DMakeScale(Self.small, Self.small, 1)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        air.bounds = bounds
        air.position = CGPoint(x: bounds.midX, y: bounds.midY)
        for shape in [edge, round] {
            shape.frame = bounds
            shape.path = CGPath(ellipseIn: bounds.insetBy(dx: 1, dy: 1), transform: nil)
        }
        CATransaction.commit()
    }

    func breathe(isWide: Bool, seconds: Double) {
        guard isWide != self.isWide else { return }
        self.isWide = isWide
        CATransaction.begin()
        CATransaction.setAnimationDuration(seconds)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
        air.transform = isWide ? CATransform3DIdentity : CATransform3DMakeScale(Self.small, Self.small, 1)
        CATransaction.commit()
    }
}
