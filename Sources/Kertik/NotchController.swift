import AppKit
import Combine
import SwiftUI

/// Owns the menu bar item and the panel: where the panel sits, when it opens and when it closes.
/// On a Mac without a notch one is drawn, always in the middle of the screen, where no menu bar item can be put.
/// The item is then blank and as long as from the notch to the next icon: it keeps other icons out from under
/// the notch, and macOS hides it when the front app's menus reach that far, so the notch knows to be narrower.
@MainActor final class NotchController: NSObject {
    private static let shadowMargin: CGFloat = 28

    private let model = NotchModel()
    private let panel = NotchPanel()
    private let statusItem = NSStatusBar.system.statusItem(withLength: 240)
    /// The drawn notch while it is closed. The panel opens over it.
    private let closedNotch = NotchPanel()
    private let item: DropView
    /// Leads model.isOpen: the window has to have its size before the notch grows into it.
    private var isOpen = false
    private var watcher: Timer?
    private var lastInside = Date()
    private var holdUntil = Date.distantPast
    private var menuIsOpen = false
    private var limitsTouchBar: LimitsTouchBar?
    private var hoverPending = false
    /// Where the left edge was when the item did not fit, by the app whose menus were in the way.
    private var hiddenAt: [pid_t: CGFloat] = [:]
    private var fitCheck: DispatchWorkItem?
    private var cancellables: Set<AnyCancellable> = []

    override init() {
        item = DropView(host(ItemView(model: model)))
        super.init()
        let content = DropView(NotchView(model))
        panel.contentView = content
        closedNotch.level = .mainMenu + 2 // Over the menu bar and its items, under the panel.

        let button = statusItem.button!
        button.target = self
        button.action = #selector(pressed)
        (button.cell as? NSButtonCell)?.highlightsBy = []

        content.onHover = { [weak self] in self?.hovered() }
        // Next to a real notch the item is a small icon, which opens on a click like any other.
        item.onHover = { [weak self] in if self?.model.hasNotch == false { self?.hovered() } }
        for view in [content, item] {
            view.takesFiles = { [weak self] in self?.model.tabs.contains(.shelf) == true }
            view.onDragEntered = { [weak self] in
                self?.model.tab = .shelf
                self?.open()
            }
            view.onDrop = { [weak self] in self?.model.shelf.add($0) }
        }
        model.timer.onFocus = { [weak self] in self?.model.cub.earn() }
        model.timer.onFinish = { [weak self] in
            NSSound(named: "Glass")?.play()
            if self?.model.tabs.contains(.timer) == true { self?.model.tab = .timer }
            self?.holdUntil = Date().addingTimeInterval(6)
            self?.open()
        }

        model.timer.objectWillChange.prepend(()).receive(on: DispatchQueue.main)
            .map { [timer = model.timer] in timer.isActive ? timer.text : nil }.removeDuplicates()
            .combineLatest(model.nowPlaying.$showsControls.removeDuplicates(), model.prayers.$isInNotch, model.prayers.$city.map { $0 != nil }.removeDuplicates())
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateItem() }
            .store(in: &cancellables)
        // What the panel's height hangs on, or what the open tab shows.
        model.$tab.map { _ in }.merge(with: model.$activity.map { _ in }, model.tools.$open.map { _ in }, model.$tabPlace.map { _ in }).dropFirst(4).receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.resizeForTab()
                self?.refreshTab()
            }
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
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.activeSpaceDidChangeNotification))
            .sink { [weak self] _ in
                self?.showWithMenuBar()
                self?.checkFit()
            }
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
        model.screenTime.start()
        Quack.set(volume: Float(model.quack) / 100)
        PagesView.prepare(model.tabs.map { .tab($0) } + (model.tabs.contains(.tools) ? Utility.allCases.map { .tool($0) } : []), model)
    }

    private func updateItem() {
        let limit = hiddenAt[frontApp] ?? -.infinity, screen = menuBarScreen
        let squeeze = ItemView.squeezes.first {
            Self.fits(ItemView.width(model, squeeze: $0), middle: model.hasNotch ? nil : screen.midX, right: itemFrame.maxX, limit: limit)
        } ?? ItemView.squeezes.upperBound
        if model.squeeze != squeeze { model.squeeze = squeeze }
        var length = ItemView.width(model, squeeze: squeeze)
        if !model.hasNotch {
            closedNotch.setFrame(NSRect(x: screen.midX - length / 2, y: screen.maxY - itemFrame.height, width: length, height: itemFrame.height), display: true)
            length = max(itemFrame.maxX - closedNotch.frame.minX, 1)
        }
        if statusItem.length != length {
            statusItem.length = length
            checkFit()
        }
        statusItem.button?.setAccessibilityLabel(!model.timer.isActive ? "Kertik" : "Kertik, \(model.timer.text) \(model.timer.mode == .stopwatch ? "passed" : "left")")
    }

    /// Whether a closed notch this wide keeps clear of the front app's menus, which hid an item that began at `limit`,
    /// and, where it is drawn in the `middle` of the screen, of the icons, which begin at `right`.
    nonisolated static func fits(_ width: CGFloat, middle: CGFloat?, right: CGFloat, limit: CGFloat) -> Bool {
        guard let middle else { return right - width > limit }
        return middle - width / 2 > limit && middle + width / 2 <= right
    }

    private var frontApp: pid_t { NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0 }

    /// macOS says nothing when it hides an item that would run into the front app's menus,
    /// so look a moment later, and make the item shorter until it is back.
    private func checkFit() {
        fitCheck?.cancel()
        let check = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.showWithMenuBar()
            let owners = self.itemOwners
            guard !owners.isEmpty, !owners.contains(getpid()) else { return }
            self.hiddenAt[self.frontApp] = self.model.hasNotch ? self.itemFrame.maxX - self.statusItem.length : self.closedNotch.frame.minX
            self.updateItem()
        }
        fitCheck = check
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: check)
    }

    /// The apps with an item on screen. In full screen, or with a hidden menu bar, there are none.
    private var itemOwners: [pid_t?] {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[CFString: Any]] ?? []
        return windows.filter { $0[kCGWindowLayer] as? Int == NSWindow.Level.statusBar.rawValue }.map { $0[kCGWindowOwnerPID] as? pid_t }
    }

    /// The drawn notch comes and goes with the menu bar, so that it is never over a film in full screen.
    private func showWithMenuBar() {
        if model.hasNotch || itemOwners.isEmpty { closedNotch.orderOut(nil) } else { closedNotch.orderFrontRegardless() }
    }

    private var itemFrame: NSRect { statusItem.button?.window?.frame ?? .zero }
    private var closedFrame: NSRect { model.hasNotch ? itemFrame : closedNotch.frame }
    /// The first screen is the one with the menu bar, unless each has its own.
    private var menuBarScreen: NSRect { (statusItem.button?.window?.screen ?? NSScreen.screens.first)?.frame ?? .zero }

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
            change(\.hasNotch, true)
            if item.superview !== statusItem.button, let button = statusItem.button {
                item.onClick = nil
                // The button is a little shorter than the menu bar.
                item.frame = button.bounds.insetBy(dx: 0, dy: (button.bounds.height - NSStatusBar.system.thickness) / 2)
                item.autoresizingMask = [.width, .minYMargin, .maxYMargin]
                button.addSubview(item)
            }
            change(\.closedSize, CGSize(width: screen.frame.width - left.width - right.width, height: screen.safeAreaInsets.top))
            if !isOpen { size = model.closedSize }
            place(size, over: screen.frame.midX, in: screen.frame)
        } else {
            change(\.hasNotch, false)
            if closedNotch.contentView !== item {
                item.onClick = { [weak self] in self?.clicked() }
                closedNotch.contentView = item
                showWithMenuBar()
            }
            guard isOpen else { return panel.orderOut(nil) }
            // Lies exactly over the drawn notch and grows from there.
            change(\.closedSize, closedNotch.frame.size)
            place(size, over: menuBarScreen.midX, in: menuBarScreen)
        }
    }

    /// Quiet when it is the same already: whatever changes in the model draws every tab again.
    private func change<Value: Equatable>(_ part: ReferenceWritableKeyPath<NotchModel, Value>, _ value: Value) {
        if model[keyPath: part] != value { model[keyPath: part] = value }
    }

    private func place(_ size: CGSize, over middle: CGFloat, in area: NSRect) {
        let x = min(max(middle - size.width / 2, area.minX), area.maxX - size.width).rounded()
        change(\.closedOffset, middle - (x + size.width / 2))
        panel.setFrame(NSRect(x: x, y: area.maxY - size.height, width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless()
    }

    private var mouseInside: Bool {
        // At the very top of the screen the pointer's y equals maxY, which contains() leaves out.
        [panel.isVisible ? panel.frame : .zero, closedFrame].contains { $0.insetBy(dx: -2, dy: -2).contains(NSEvent.mouseLocation) }
    }

    /// The music button of the closed notch that the pointer is on.
    private var commandUnderPointer: NowPlaying.Command? {
        guard closedFrame.insetBy(dx: 0, dy: -2).contains(NSEvent.mouseLocation) else { return nil }
        return ItemView.command(at: NSEvent.mouseLocation.x - (closedFrame.midX - ItemView.width(model, squeeze: model.squeeze) / 2), model)
    }

    /// VoiceOver can press the blank item too, but a click on what looks like empty menu bar does nothing.
    @objc private func pressed() {
        if model.hasNotch || !itemFrame.contains(NSEvent.mouseLocation) { clicked() }
    }

    private func clicked() {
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
        refreshTab()
        watcher = .common(every: 0.15) { [weak self] in self?.closeIfLeft() }
    }

    /// These ask the internet, so only while the user looks at them.
    private func refreshTab() {
        guard isOpen else { return }
        if model.tab == .home || model.tab == .tools && model.tools.open == .prayer { Task { await model.weather.refresh() } }
        if model.tab == .tools, model.tools.open == .currency { Task { await model.currency.refresh() } }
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
    /// The view takes every click itself where this is set.
    var onClick: (() -> Void)?
    var onHover: () -> Void = {}
    var takesFiles: () -> Bool = { true }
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

    override func hitTest(_ point: NSPoint) -> NSView? {
        // In the menu bar item clicks are for the button behind.
        superview is NSStatusBarButton ? nil : onClick == nil ? super.hitTest(point) : self
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { if onClick == nil { super.mouseDown(with: event) } }
    override func mouseUp(with event: NSEvent) { onClick?() }
    override func mouseEntered(with event: NSEvent) { onHover() }
    override func mouseMoved(with event: NSEvent) { onHover() }

    private func isOwn(_ drag: NSDraggingInfo) -> Bool {
        (drag.draggingSource as? NSView)?.window === window
    }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        if isOwn(sender) || !takesFiles() { return [] }
        onDragEntered()
        return .copy
    }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { isOwn(sender) || !takesFiles() ? [] : .copy }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        onDrop(urls)
        return !urls.isEmpty
    }
}
