import AppKit
import Combine
import SwiftUI

/// Owns the menu bar item and the panel: where the panel sits, when it opens and when it closes.
/// On a Mac without a notch the item is drawn as one. It is still an ordinary menu bar item, so macOS
/// gives it its own room, and while closed it can never cover another app's menus or icons.
@MainActor final class NotchController: NSObject {
    private static let shadowMargin: CGFloat = 28

    private let model = NotchModel()
    private let panel = NotchPanel()
    private let statusItem = NSStatusBar.system.statusItem(withLength: 240)
    /// Leads model.isOpen: the window has to have its size before the notch grows into it.
    private var isOpen = false
    private var watcher: Timer?
    private var lastInside = Date()
    private var holdUntil = Date.distantPast
    private var menuIsOpen = false
    private var limitsTouchBar: LimitsTouchBar?
    private var hoverPending = false
    /// Where the left edge of the item was when it did not fit, by the app whose menus were in the way.
    private var hiddenAt: [pid_t: CGFloat] = [:]
    private var fitCheck: DispatchWorkItem?
    private var cancellables: Set<AnyCancellable> = []

    override init() {
        super.init()
        let content = DropView(NotchView(model))
        panel.contentView = content

        let button = statusItem.button!
        let item = DropView(host(ItemView(model: model)))
        item.letsClicksThrough = true
        item.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(item)
        NSLayoutConstraint.activate([
            item.leadingAnchor.constraint(equalTo: button.leadingAnchor), item.trailingAnchor.constraint(equalTo: button.trailingAnchor),
            // The button is a little shorter than the menu bar.
            item.centerYAnchor.constraint(equalTo: button.centerYAnchor), item.heightAnchor.constraint(equalToConstant: NSStatusBar.system.thickness),
        ])
        button.target = self
        button.action = #selector(clicked)
        (button.cell as? NSButtonCell)?.highlightsBy = []

        content.onHover = { [weak self] in self?.hovered() }
        // Next to a real notch the item is a small icon, which opens on a click like any other.
        item.onHover = { [weak self] in if self?.model.hasNotch == false { self?.hovered() } }
        for view in [content, item] {
            view.onDragEntered = { [weak self] in
                self?.model.tab = .shelf
                self?.open()
            }
            view.onDrop = { [weak self] in self?.model.shelf.add($0) }
        }
        model.timer.onFinish = { [weak self] in
            NSSound(named: "Glass")?.play()
            self?.model.tab = .timer
            self?.holdUntil = Date().addingTimeInterval(6)
            self?.open()
        }

        model.timer.$remaining.map { $0 > 0 ? clockText($0) : nil }.removeDuplicates()
            .combineLatest(model.nowPlaying.$showsControls.removeDuplicates())
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateItem() }
            .store(in: &cancellables)
        model.$tab.removeDuplicates().dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.resizeForTab() }
            .store(in: &cancellables)
        model.claude.$accounts.map(\.count).removeDuplicates().dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.model.objectWillChange.send()
                self?.resizeForTab()
            }
            .store(in: &cancellables)
        // Each app leaves the item a different amount of room, and so do the items beside it.
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .merge(with: NotificationCenter.default.publisher(for: NSWindow.didMoveNotification, object: button.window))
            .sink { [weak self] _ in self?.updateItem() }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification, object: button.window)
            .sink { [weak self] _ in self?.checkFit() }
            .store(in: &cancellables)
        // A menu reaches outside the panel, so the pointer may leave while one is open.
        NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)
            .sink { [weak self] _ in self?.menuIsOpen = true }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)
            .sink { [weak self] _ in self?.menuIsOpen = false }
            .store(in: &cancellables)
        // Hears clicks in other apps only.
        NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.model.holdsOpen = false }
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in
                self?.hiddenAt = [:]
                self?.layout()
            }
            .store(in: &cancellables)

        layout()
        model.nowPlaying.start()
        model.claude.start()
        if ClaudeStore.isInstalled { limitsTouchBar = LimitsTouchBar(model.claude, model.nowPlaying) }
        model.stats.start()
        Quack.set(volume: Float(model.quack) / 100)
        PagesView.prepare(model)
    }

    private func updateItem() {
        let timeLeft = model.timer.remaining > 0 ? clockText(model.timer.remaining) : nil
        let limit = hiddenAt[frontApp] ?? -.infinity
        let squeeze = ItemView.squeezes.first { itemFrame.maxX - ItemView.width(model, squeeze: $0) > limit } ?? ItemView.squeezes.upperBound
        if model.squeeze != squeeze { model.squeeze = squeeze }
        let length = ItemView.width(model, squeeze: squeeze)
        if statusItem.length != length {
            statusItem.length = length
            checkFit()
        }
        statusItem.button?.setAccessibilityLabel(timeLeft.map { "Kertik, \($0) left" } ?? "Kertik")
    }

    private var frontApp: pid_t { NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0 }

    /// macOS says nothing when it hides an item that would run into the front app's menus,
    /// so look a moment later, and make the item shorter until it is back.
    private func checkFit() {
        fitCheck?.cancel()
        let check = DispatchWorkItem { [weak self] in
            guard let self, self.isCrowdedOut else { return }
            self.hiddenAt[self.frontApp] = self.itemFrame.maxX - self.statusItem.length
            self.updateItem()
        }
        fitCheck = check
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: check)
    }

    /// Other items are on screen and this one is not. In full screen, or with a hidden menu bar, none are.
    private var isCrowdedOut: Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[CFString: Any]] ?? []
        let owners = windows.filter { $0[kCGWindowLayer] as? Int == NSWindow.Level.statusBar.rawValue }.map { $0[kCGWindowOwnerPID] as? pid_t }
        return !owners.isEmpty && !owners.contains(getpid())
    }

    private var itemFrame: NSRect { statusItem.button?.window?.frame ?? .zero }

    /// The window has to hold the taller of the two tabs until the animation between them is over.
    private func resizeForTab() {
        guard isOpen else { return }
        layout(minHeight: panel.frame.height - Self.shadowMargin)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            if self?.isOpen == true { self?.layout() }
        }
    }

    private func layout(minHeight: CGFloat = 0) {
        defer { updateItem() }
        // The first screen is the one with the menu bar.
        guard let screen = NSScreen.screens.first else { return }
        var size = model.openSize
        size.height = max(size.height, minHeight)
        size.width += Self.shadowMargin * 2
        size.height += Self.shadowMargin

        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            model.hasNotch = true
            model.closedSize = CGSize(width: screen.frame.width - left.width - right.width, height: screen.safeAreaInsets.top)
            if !isOpen { size = model.closedSize }
            place(size, over: screen.frame.midX, in: screen.frame)
        } else {
            model.hasNotch = false
            guard isOpen else { return panel.orderOut(nil) }
            // Lies exactly over the drawn notch and grows from there, on whichever screen it was clicked.
            model.closedSize = CGSize(width: statusItem.length, height: itemFrame.height)
            place(size, over: itemFrame.midX, in: (statusItem.button?.window?.screen ?? screen).frame)
        }
    }

    private func place(_ size: CGSize, over middle: CGFloat, in area: NSRect) {
        let x = min(max(middle - size.width / 2, area.minX), area.maxX - size.width).rounded()
        model.closedOffset = middle - (x + size.width / 2)
        panel.setFrame(NSRect(x: x, y: area.maxY - size.height, width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
    }

    private var mouseInside: Bool {
        // At the very top of the screen the pointer's y equals maxY, which contains() leaves out.
        [panel.isVisible ? panel.frame : .zero, itemFrame].contains { $0.insetBy(dx: -2, dy: -2).contains(NSEvent.mouseLocation) }
    }

    /// The music button of the closed notch that the pointer is on.
    private var commandUnderPointer: NowPlaying.Command? {
        guard itemFrame.insetBy(dx: 0, dy: -2).contains(NSEvent.mouseLocation) else { return nil }
        return ItemView.command(at: NSEvent.mouseLocation.x - (itemFrame.midX - statusItem.length / 2), model)
    }

    @objc private func clicked() {
        if let command = commandUnderPointer { return model.nowPlaying.send(command) }
        // VoiceOver can press the item while the pointer is elsewhere.
        if !mouseInside { holdUntil = Date().addingTimeInterval(4) }
        open()
    }

    private func hovered() {
        guard !isOpen, !hoverPending, NSEvent.pressedMouseButtons == 0 else { return }
        hoverPending = true
        // Wait a moment, so that passing by on the way to another menu does not open it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self else { return }
            self.hoverPending = false
            // Over a music button the notch stays closed, so that it can be clicked.
            if self.mouseInside, self.commandUnderPointer == nil { self.open() }
        }
    }

    private func open() {
        lastInside = Date()
        guard !isOpen else { return }
        isOpen = true
        layout()
        DispatchQueue.main.async { [self] in model.isOpen = isOpen }
        model.shelf.removeMissing()
        watcher = .common(every: 0.15) { [weak self] in self?.closeIfLeft() }
    }

    private func closeIfLeft() {
        let editing = panel.isKeyWindow && panel.firstResponder is NSTextView
        if mouseInside || model.pinned || model.holdsOpen || menuIsOpen || editing || NSEvent.pressedMouseButtons != 0 || Date() < holdUntil {
            lastInside = Date()
        } else if Date().timeIntervalSince(lastInside) > 0.4 {
            close()
        }
    }

    private func close() {
        watcher?.invalidate()
        holdUntil = .distantPast
        isOpen = false
        model.isOpen = false
        if panel.isKeyWindow {
            // Ordering a window out and in again gives the keyboard back to the app the user is in.
            panel.makeFirstResponder(nil)
            panel.orderOut(nil)
            panel.orderFrontRegardless()
        }
        // Shrink or remove the window only after the closing animation has played.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            guard let self, !self.isOpen else { return }
            self.layout()
        }
    }
}

private final class NotchPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .mainMenu + 3
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
    }
    override var canBecomeKey: Bool { true }
    // AppKit would otherwise push the window below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Takes files dragged onto it.
private final class DropView: NSView {
    var letsClicksThrough = false
    var onHover: () -> Void = {}
    var onDragEntered: () -> Void = {}
    var onDrop: ([URL]) -> Void = { _ in }

    init(_ content: NSView) {
        super.init(frame: .zero)
        content.autoresizingMask = [.width, .height]
        addSubview(content)
        registerForDraggedTypes([.fileURL])
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { fatalError() }

    override func hitTest(_ point: NSPoint) -> NSView? { letsClicksThrough ? nil : super.hitTest(point) }
    override func mouseEntered(with event: NSEvent) { onHover() }
    override func mouseMoved(with event: NSEvent) { onHover() }

    private func isOwn(_ drag: NSDraggingInfo) -> Bool {
        (drag.draggingSource as? NSView)?.window === window
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        if isOwn(sender) { return [] }
        onDragEntered()
        return .copy
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { isOwn(sender) ? [] : .copy }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        onDrop(urls)
        return !urls.isEmpty
    }
}
