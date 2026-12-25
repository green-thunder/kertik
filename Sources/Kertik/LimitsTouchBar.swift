import AppKit
import Combine

/// Claude's limits on the Touch Bar: a small button that is always in the Control Strip, and behind it the accounts, auto-switch, the free resets and the player.
/// The public Touch Bar shows only for the app in front, which this one never is, so this uses the calls macOS has for its own strip.
@MainActor final class LimitsTouchBar: NSObject {
    private enum Page { case accounts, order, resets }
    private static let id = NSTouchBarItem.Identifier("app.kertik.limits")
    private static let keys = ["five_hour", "seven_day"]

    private let claude: ClaudeStore, player: NowPlaying
    private let setPresence: @convention(c) (NSString, Bool) -> Void
    private let present: @convention(c) (AnyClass, Selector, NSTouchBar, Int, NSString) -> Void
    private let strip = NSCustomTouchBarItem(identifier: id), bar = NSTouchBar()
    private let row = NSStackView(), tiles = NSStackView(), scroll = NSScrollView(), cub = PetLayerView()
    private var button: TouchTile!
    /// nil while the bar is closed, so that nothing moves unseen.
    private var page: Page?
    /// The account whose place and switch points are being set.
    private var chosen: Account.ID?
    private var pointLabels: [NSTextField] = []
    /// Switch points the finger has set and ccs does not know yet.
    private var unsaved: [(id: Account.ID, key: String, percent: Int)] = [], saving: DispatchWorkItem?
    private var watches: Set<AnyCancellable> = []

    private static let presentSelector = Selector(("presentSystemModalTouchBar:placement:systemTrayItemIdentifier:"))
    private static let dismissSelector = Selector(("dismissSystemModalTouchBar:"))

    /// nil on a Mac without a Touch Bar, or if a later macOS drops these calls.
    init?(_ claude: ClaudeStore, _ player: NowPlaying) {
        typealias ScreenSize = @convention(c) () -> CGSize
        let add = Selector(("addSystemTrayItem:"))
        guard let library = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_NOW),
              let screenSize = dlsym(library, "DFRGetScreenSize"), let setPresence = dlsym(library, "DFRElementSetControlStripPresenceForIdentifier"),
              unsafeBitCast(screenSize, to: ScreenSize.self)().width > 0,
              NSTouchBarItem.responds(to: add), NSTouchBar.responds(to: Self.dismissSelector), let show = class_getClassMethod(NSTouchBar.self, Self.presentSelector)
        else { return nil }
        (self.claude, self.player) = (claude, player)
        self.setPresence = unsafeBitCast(setPresence, to: (@convention(c) (NSString, Bool) -> Void).self)
        present = unsafeBitCast(method_getImplementation(show), to: (@convention(c) (AnyClass, Selector, NSTouchBar, Int, NSString) -> Void).self)
        super.init()

        button = TouchTile("Claude limits", width: 55, run: { [weak self] in self?.open() }) { _, _ in }
        strip.view = button

        cub.still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        (row.spacing, tiles.spacing) = (8, 8)
        scroll.documentView = tiles
        scroll.drawsBackground = false
        let whole = NSView()
        whole.addSubview(row)
        for view in [row, tiles] { view.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: whole.leadingAnchor), row.trailingAnchor.constraint(equalTo: whole.trailingAnchor),
            row.topAnchor.constraint(equalTo: whole.topAnchor), row.bottomAnchor.constraint(equalTo: whole.bottomAnchor),
            scroll.heightAnchor.constraint(equalToConstant: TouchTile.height), tiles.heightAnchor.constraint(equalToConstant: TouchTile.height),
            tiles.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor), tiles.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            tiles.widthAnchor.constraint(greaterThanOrEqualTo: scroll.contentView.widthAnchor),
        ])
        // It scrolls only when the tiles cannot be any narrower.
        let fits = tiles.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor)
        fits.priority = .init(100)
        fits.isActive = true
        let all = NSCustomTouchBarItem(identifier: .init("app.kertik.all"))
        all.view = whole
        bar.templateItems = [all]
        bar.defaultItemIdentifiers = [all.identifier]

        NSTouchBarItem.perform(add, with: strip)
        self.setPresence(Self.id.rawValue as NSString, true)
        // Both say so just before they change, hence the wait; it also joins changes that come together.
        claude.objectWillChange.merge(with: player.objectWillChange).debounce(for: 0.05, scheduler: DispatchQueue.main).sink { [weak self] in self?.show() }.store(in: &watches)
        // The strip has one place, and macOS gives it to its own player whenever one turns up or starts. This has those buttons too, so it takes the place back.
        player.$track.map { $0?.isPlaying }.removeDuplicates().delay(for: 1, scheduler: DispatchQueue.main).sink { [weak self] _ in
            // That would close the open bar, and closing it brings the button back anyway.
            if let self, !bar.isVisible { reappear() }
        }.store(in: &watches)
        self.show()
    }

    private func reappear() {
        setPresence(Self.id.rawValue as NSString, false)
        setPresence(Self.id.rawValue as NSString, true)
    }

    @objc private func open() {
        go(.accounts)
        present(NSTouchBar.self, Self.presentSelector, bar, 1, Self.id.rawValue as NSString)
    }

    @objc private func dismiss() {
        NSTouchBar.perform(Self.dismissSelector, with: bar)
        go(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.reappear() }
    }

    private func go(_ page: Page?) {
        self.page = page
        if page == .order, !claude.accounts.contains(where: { $0.id == chosen }) { chosen = claude.active?.id ?? claude.accounts.first?.id }
        build()
        scroll.contentView.scroll(to: .zero)
    }

    private func show() {
        showButton()
        // Not under a finger that is still moving a slider.
        if unsaved.isEmpty { build() }
    }

    /// The 5-hour limit of the account in use. The cub sleeps once either limit is nearly out.
    private func showButton() {
        let account = claude.active, used = account?.limits.first { $0.key == "five_hour" }?.pct, share = used ?? 0, old = claude.problem != nil || account?.stale?.isEmpty == false
        let head = PetArt.picture(of: PetArt.head((account?.worst ?? 0) >= 90 ? .closed : .open)), color = share >= 70 ? NSColor(levelColors(share)[0]) : TouchArt.ice
        let percent = TouchArt.line(used.map { "\(Int($0.rounded()))%" } ?? "–", share >= 99.5 ? 9 : 11, share >= 70 ? color : .white)
        button.setAccessibilityLabel("Claude limits, 5 hours \(percent.string) used")
        button.paint = { bounds, context in
            NSColor(white: 0.21, alpha: 1).setFill()
            bounds.fill()
            if old { context.setAlpha(0.55) }
            // macOS gives the button 55 pt here, whatever it asks for.
            TouchArt.ring(share, color, at: CGPoint(x: 15, y: 15), radius: 11)
            context.interpolationQuality = .none
            context.draw(head, in: CGRect(x: 8.5, y: 9.5, width: 13, height: 11))
            TouchArt.draw([percent], in: CGRect(x: 29, y: 0, width: bounds.width - 29, height: bounds.height))
        }
    }

    // MARK: The pages

    private func build() {
        let accounts = Array(zip(claude.accounts, ClaudeStore.lastWords(claude.accounts.map(claude.name))))
        var views: [NSView] = [], shown: [NSView] = []
        switch page {
        case nil: break
        case .accounts:
            shown = accounts.map { $0.active ? scene($0, $1) : other($0, $1) }
            views = [icon("xmark", "Close") { [weak self] in self?.dismiss() }, scroll]
            if accounts.count > 1 { views.append(icon("arrow.left.arrow.right", "Auto-switch") { [weak self] in self?.go(.order) }) }
            if !accounts.isEmpty { views.append(icon("gift.fill", "Free limit resets", TouchArt.lavender) { [weak self] in self?.go(.resets) }) }
            if player.showsControls { views += music() }
        case .order:
            shown = accounts.enumerated().map { place($0, $1.0, $1.1) }
            views = [back, scroll] + controls()
        case .resets:
            shown = accounts.map(reset)
            views = [back, scroll]
        }
        if let problem = claude.problem, page != nil {
            let label = NSTextField(labelWithAttributedString: TouchArt.line(problem, 12, .orange))
            label.widthAnchor.constraint(lessThanOrEqualToConstant: 220).isActive = true
            shown.insert(label, at: 0)
        }
        // Takes the room that is left; the valley, which comes first, wants it more.
        let rest = NSView(), none = rest.widthAnchor.constraint(equalToConstant: 0)
        none.priority = .init(2)
        none.isActive = true
        tiles.setViews(page == nil ? [] : shown + [rest], in: .leading)
        row.setViews(views, in: .leading)
    }

    private var back: NSView { icon("chevron.left", "Back") { [weak self] in self?.go(.accounts) } }

    private func icon(_ symbol: String, _ label: String, _ color: NSColor = .white, width: CGFloat = 44, isOn: Bool = true, run: @escaping () -> Void) -> TouchTile {
        let tile = TouchTile(label, width: width, run: run) { bounds, _ in
            TouchArt.card.setFill()
            bounds.fill()
            TouchArt.draw(symbol: symbol, 14, color, at: CGPoint(x: bounds.midX, y: bounds.midY))
        }
        tile.isEnabled = isOn
        return tile
    }

    /// The account in use, in the valley. The cub is as far along the way as the fuller of the two limits.
    private func scene(_ account: Account, _ name: String) -> NSView {
        let worst = account.worst, left = [TouchArt.line(name, 13)] + (account.error.map { [TouchArt.line($0, 10, .orange, .medium)] } ?? [])
        let right = times(account)
        let leftWidth = TouchArt.width(left, most: 130), rightWidth = TouchArt.width(right, most: 130), cub = cub
        func trail(_ bounds: CGRect) -> ClosedRange<CGFloat> { leftWidth + 20...max(leftWidth + 60, bounds.width - rightWidth - 20) }
        func place(_ bounds: CGRect) -> CGFloat {
            let trail = trail(bounds)
            return (trail.lowerBound + (trail.upperBound - trail.lowerBound - CGFloat(PetArt.columns) - 2) * min(worst, 100) / 100).rounded()
        }
        let tile = TouchTile("\(name), in use, refresh", width: 240, run: { [claude] in claude.refresh() }) { bounds, context in
            TouchArt.valley(bounds, context, trail: trail(bounds), walked: place(bounds) + CGFloat(PetArt.columns) / 2, percent: worst)
            TouchArt.draw(left, in: CGRect(x: 10, y: 0, width: leftWidth, height: bounds.height))
            TouchArt.draw(right, in: CGRect(x: bounds.width - rightWidth - 10, y: 0, width: rightWidth, height: bounds.height))
        }
        tile.setAccessibilityValue(right.map(\.string).joined(separator: ", "))
        cub.mood = claude.changing ? .run : worst >= 90 ? .sleep : player.track?.isPlaying == true ? .dance : .calm
        tile.addSubview(cub)
        tile.arrange = { cub.frame = CGRect(x: place($0), y: 3, width: CGFloat(PetArt.columns), height: CGFloat(PetArt.rows)) }
        tile.setContentHuggingPriority(.init(1), for: .horizontal)
        let wide = tile.widthAnchor.constraint(equalToConstant: 640) // as far as the mountains go
        wide.priority = .init(3)
        NSLayoutConstraint.activate([wide, tile.widthAnchor.constraint(lessThanOrEqualToConstant: 640)])
        return tile
    }

    private func other(_ account: Account, _ name: String) -> NSView {
        let limits = account.limits.filter { Self.keys.contains($0.key) }, times = times(account)
        let left = [TouchArt.line(name, 12)] + (account.error.map { [TouchArt.line($0, 10, .orange, .medium)] } ?? [])
        let leftWidth = TouchArt.width(left, most: 104), timesWidth = TouchArt.width(times, most: 130), gap: CGFloat = times.isEmpty ? 0 : 9
        let tile = TouchTile("Switch to \(name)", width: 36 + leftWidth + gap + timesWidth + 9, run: { [claude] in claude.use(account) }) { bounds, _ in
            TouchArt.card.setFill()
            bounds.fill()
            let center = CGPoint(x: 18, y: 15)
            for (limit, radius) in zip(limits.reversed(), [10.5, 6.5]) { TouchArt.ring(limit.pct, TouchArt.color(limit), at: center, radius: radius) }
            if account.error != nil { TouchArt.draw(symbol: "exclamationmark.triangle.fill", 13, .orange, at: center) }
            TouchArt.draw(left, in: CGRect(x: 36, y: 0, width: leftWidth, height: bounds.height))
            TouchArt.draw(times, in: CGRect(x: 36 + leftWidth + gap, y: 0, width: timesWidth, height: bounds.height))
        }
        tile.setAccessibilityValue(times.map(\.string).joined(separator: ", "))
        tile.isEnabled = !claude.changing
        return tile
    }

    /// A line for each limit: how full it is and when it starts again.
    private func times(_ account: Account) -> [NSAttributedString] {
        guard account.error == nil else { return [] }
        return account.limits.filter { Self.keys.contains($0.key) }.map { limit in
            let percent = Int(limit.pct.rounded()), text = NSMutableAttributedString()
            // A figure space is as wide as a digit, so both lines stay in columns.
            text.append(TouchArt.line("\(limit.label) \(percent < 10 ? "\u{2007}" : "")\(percent)%  ", 11, TouchArt.color(limit)))
            text.append(TouchArt.line(limit.clock, 11))
            return text
        }
    }

    /// Claude Code opens in Terminal and asks before it uses a reset.
    private func reset(_ account: Account, _ name: String) -> NSView {
        let detail = account.resetDetail
        let lines = [TouchArt.line(name, 12), TouchArt.line(detail, 10, TouchArt.quiet, .medium)], width = TouchArt.width(lines, most: 220)
        let tile = TouchTile("\(name): \(detail)", width: width + 44, run: { [weak self] in
            self?.claude.openReset(account)
            self?.dismiss()
        }) { bounds, _ in
            (account.active ? TouchArt.chosen : TouchArt.card).setFill()
            bounds.fill()
            TouchArt.draw(symbol: account.holdsReset ? "gift.fill" : "gift", 14, account.holdsReset ? TouchArt.lavender : TouchArt.quiet, at: CGPoint(x: 18, y: 15))
            TouchArt.draw(lines, in: CGRect(x: 36, y: 0, width: width, height: bounds.height))
        }
        tile.isEnabled = !claude.changing && account.resets?.count != 0
        return tile
    }

    // MARK: Auto-switch

    private func place(_ index: Int, _ account: Account, _ name: String) -> NSView {
        let title = NSMutableAttributedString(attributedString: TouchArt.line("\(index + 1)  ", 13, TouchArt.quiet))
        title.append(TouchArt.line(name, 13))
        let width = TouchArt.width([title], most: 120), isChosen = account.id == chosen
        let tile = TouchTile("\(name), number \(index + 1)", width: width + 24, run: { [weak self] in
            self?.chosen = account.id
            self?.build()
        }) { bounds, _ in
            (isChosen ? TouchArt.chosen : TouchArt.card).setFill()
            bounds.fill()
            TouchArt.draw([title], in: CGRect(x: 12, y: 0, width: width, height: bounds.height))
        }
        tile.setAccessibilityValue(isChosen ? "Chosen" : nil)
        return tile
    }

    /// For the chosen account: its place in the order, and the use at which auto-switch leaves it.
    private func controls() -> [NSView] {
        pointLabels = []
        guard let index = claude.accounts.firstIndex(where: { $0.id == chosen }) else { return [] }
        let account = claude.accounts[index]
        var views: [NSView] = [("arrow.left", "Move earlier", index - 1), ("arrow.right", "Move later", index + 1)].map { symbol, label, place in
            icon(symbol, label, width: 40, isOn: claude.accounts.indices.contains(place) && !claude.changing) { [claude] in claude.move(account.id, to: place) }
        }
        for (tag, key) in Self.keys.enumerated() {
            let now = unsaved.first { $0.id == account.id && $0.key == key }?.percent ?? Int((account.at?[key] ?? 95).rounded())
            let label = NSTextField(labelWithAttributedString: pointText(tag, now))
            label.widthAnchor.constraint(equalToConstant: 84).isActive = true
            let slider = NSSlider(value: Double(now), minValue: 50, maxValue: 100, target: self, action: #selector(slide))
            (slider.tag, slider.trackFillColor) = (tag, tag == 0 ? TouchArt.ice : TouchArt.lavender)
            slider.widthAnchor.constraint(equalToConstant: 140).isActive = true
            slider.setAccessibilityLabel(tag == 0 ? "Leave at, 5 hours" : "Leave at, week")
            pointLabels.append(label)
            views += [label, slider]
        }
        return views
    }

    private func pointText(_ tag: Int, _ percent: Int) -> NSAttributedString {
        TouchArt.line("\(tag == 0 ? "5h" : "7d") until \(percent)%", 12, tag == 0 ? TouchArt.ice : TouchArt.lavender, .semibold, .right)
    }

    @objc private func slide(_ slider: NSSlider) {
        guard let chosen, pointLabels.indices.contains(slider.tag) else { return }
        let key = Self.keys[slider.tag], percent = Int((slider.doubleValue / 5).rounded()) * 5
        pointLabels[slider.tag].attributedStringValue = pointText(slider.tag, percent)
        unsaved.removeAll { $0.id == chosen && $0.key == key }
        unsaved.append((chosen, key, percent))
        save(after: 0.7)
    }

    /// Once the finger rests: every change runs ccs, which takes a second.
    private func save(after delay: Double) {
        saving?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let next = unsaved.first else { return }
            if claude.changing { return save(after: 0.5) }
            unsaved.removeFirst()
            if let account = claude.accounts.first(where: { $0.id == next.id }) { claude.setSwitchPoint(account, next.key, next.percent) }
            if !unsaved.isEmpty { save(after: 0.5) }
        }
        saving = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    // MARK: The player

    private func music() -> [NSView] {
        // The limits need the room more than the song's name does; the notch shows that.
        let song = claude.accounts.count > 2 ? [] : [TouchArt.line(player.track?.title ?? "", 12), TouchArt.line(player.track?.artist ?? "", 10, TouchArt.quiet, .medium)].filter { !$0.string.isEmpty }
        let width = song.isEmpty ? -18 : TouchArt.width(song, most: 92), picture = player.artwork ?? player.playerIcon, glow = player.artwork.flatMap(LandscapeView.blurred)
        let cover = TouchTile("Show player", width: width + 48, run: { [player] in player.openPlayer() }) { bounds, context in
            TouchArt.card.setFill()
            bounds.fill()
            if let glow {
                context.draw(glow, in: bounds)
                NSColor(white: 0, alpha: 0.5).setFill()
                bounds.fill(using: .sourceOver)
            }
            if let picture { TouchArt.draw(cover: picture, in: CGRect(x: 0, y: 0, width: 30, height: 30)) } else { TouchArt.draw(symbol: "music.note", 14, .white, at: CGPoint(x: 15, y: 15)) }
            TouchArt.draw(song, in: CGRect(x: 38, y: 0, width: width, height: bounds.height))
        }
        let buttons: [(String, String, NowPlaying.Command)] = [
            ("backward.fill", "Previous", .previous), player.track?.isPlaying == true ? ("pause.fill", "Pause", .toggle) : ("play.fill", "Play", .toggle), ("forward.fill", "Next", .next),
        ]
        let keys = NSStackView(views: buttons.map { symbol, label, command in icon(symbol, label, width: 42) { [player] in player.send(command) } })
        keys.spacing = 2
        return [cover, keys]
    }
}
