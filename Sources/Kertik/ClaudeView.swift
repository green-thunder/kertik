import SwiftUI

/// Calm, close to the limit, nearly out.
func levelColors(_ percent: Double) -> [Color] {
    percent >= 90 ? [Color(red: 1, green: 0.42, blue: 0.52), Color(red: 1, green: 0.27, blue: 0.27)]
        : percent >= 70 ? [Color(red: 1, green: 0.83, blue: 0.42), Color(red: 1, green: 0.62, blue: 0.27)]
        : [.ice, .lavender]
}
func levelGradient(_ percent: Double) -> LinearGradient {
    LinearGradient(colors: levelColors(percent), startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct ClaudeView: View {
    @ObservedObject var claude: ClaudeStore
    @State private var editing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if editing {
                AutoSwitchEditor(claude: claude)
            } else {
                HStack(spacing: 10) {
                    if let account = claude.active {
                        if let error = account.error {
                            Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                                .padding(12).frame(maxWidth: .infinity, maxHeight: .infinity).card()
                        }
                        ForEach(account.limits) { LimitGauge(limit: $0) }
                    }
                    let others = claude.accounts.filter { !$0.active }
                    if !others.isEmpty {
                        ScrollView {
                            VStack(spacing: 6) { ForEach(others) { OtherAccount(claude: claude, account: $0) } }
                        }
                        .frame(width: 272)
                    }
                }
            }
        }
        .onDisappear { editing = false }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(claude.active.map(claude.name) ?? "Claude").font(.system(size: 16, weight: .bold))
            if let problem = claude.problem {
                Text(problem).font(.system(size: 11)).foregroundStyle(.orange).help(problem)
            } else if let account = claude.active {
                if let plan = account.plan, !plan.isEmpty {
                    Text(plan).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                        .padding(.horizontal, 7).padding(.vertical, 3).background(.white.opacity(0.1), in: Capsule())
                }
                if account.borrowed == true { BorrowedTag() }
                TimelineView(.everyMinute) { _ in
                    Text(account.stale.flatMap { $0.isEmpty ? nil : $0 } ?? account.updated.map { "Updated \(ago($0))" } ?? "")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if claude.accounts.count > 1 {
                Button(editing ? "Done" : "Auto-switch") { editing.toggle() }.buttonStyle(PillButton(prominent: editing))
            }
            if !claude.accounts.isEmpty { resets }
            IconButton("Refresh", icon: "arrow.clockwise") { claude.refresh() }
                .rotationEffect(.degrees(claude.busy ? 360 : 0))
                .animation(claude.busy ? .linear(duration: 0.9).repeatForever(autoreverses: false) : .default, value: claude.busy)
            Menu {
                Button("Usage and resets on claude.ai…") { open("usage") }
                Button("Devices and sessions on claude.ai…") { open("account") }
                Button("Claude Code tokens on claude.ai…") { open("claude-code") }
            } label: {
                Label("More", systemImage: "ellipsis").labelStyle(.iconOnly).foregroundStyle(.white.opacity(0.6))
                    .frame(width: IconButton.size.width, height: IconButton.size.height).contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        }
        .lineLimit(1)
        .frame(height: 26)
    }

    /// Every account's free limit resets. Claude's server gives them to Claude Code only, so that is where one is used.
    private var resets: some View {
        Menu {
            Section("Claude Code opens in Terminal, lists the resets and asks before it uses one") {
                ForEach(claude.accounts) { account in
                    Button { claude.openReset(account) } label: {
                        Text(account.active ? claude.name(account) : "Switch to \(claude.name(account))")
                        Text(account.resetDetail)
                    }
                    .disabled(account.resets?.count == 0)
                }
            }
            if claude.accounts.contains(where: { $0.resets != nil }) {
                Button("Check \(claude.active.map(claude.name) ?? "") again") { claude.checkResets() }
            }
        } label: {
            let count = claude.accounts.compactMap { $0.resets?.count }.reduce(0, +)
            Label(count > 1 ? "\(count) resets" : count == 1 ? "1 reset" : "Resets", systemImage: "gift.fill")
        }
        .menuStyle(.button).buttonStyle(PillButton()).menuIndicator(.hidden).fixedSize()
        .disabled(claude.changing)
        .help("Free limit resets of every account")
    }

    private func open(_ page: String) { NSWorkspace.shared.open(URL(string: "https://claude.ai/settings/\(page)")!) }

    private func ago(_ time: Double) -> String {
        let s = Int(Date().timeIntervalSince1970 - time)
        return s < 60 ? "just now" : s < 3600 ? "\(s / 60) min ago" : "\(s / 3600) h ago"
    }
}

/// The filled part of a gauge, glowing. It fills up from nothing when the tab opens.
/// Core Animation does that by itself; the same animation in SwiftUI held the app to half its frames.
private struct Ring: NSViewRepresentable {
    let percent: Double, animates: Bool
    func makeNSView(context: Context) -> RingView { RingView() }
    func updateNSView(_ view: RingView, context: Context) { view.show(percent, animated: animates) }
}

private final class RingView: NSView {
    private let gradient = CAGradientLayer(), arc = CAShapeLayer()
    private var percent = 0.0, animates = false

    init() {
        super.init(frame: .zero)
        let glowing = CALayer()
        (glowing.shadowOpacity, glowing.shadowRadius, glowing.shadowOffset) = (0.55, 5, .zero)
        layer = glowing
        wantsLayer = true
        (arc.fillColor, arc.strokeColor, arc.lineWidth, arc.lineCap, arc.strokeEnd) = (nil, .white, 8, .round, 0)
        gradient.mask = arc
        (gradient.startPoint, gradient.endPoint) = (CGPoint(x: 0, y: 1), CGPoint(x: 1, y: 0))
        glowing.addSublayer(gradient)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // Round caps and the outer half of the line lie outside the circle.
        gradient.frame = bounds.insetBy(dx: -4, dy: -4)
        arc.frame = gradient.bounds
        // Clockwise from the top.
        let path = CGMutablePath()
        path.addArc(center: CGPoint(x: arc.bounds.midX, y: arc.bounds.midY), radius: bounds.width / 2, startAngle: .pi / 2, endAngle: -1.5 * .pi, clockwise: true)
        arc.path = path
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        if window != nil, animates { fill(from: 0) }
    }

    func show(_ percent: Double, animated: Bool) {
        animates = animated
        guard percent != self.percent else { return }
        self.percent = percent
        let colors = levelColors(percent).map { NSColor($0).cgColor }
        gradient.colors = colors
        layer?.shadowColor = colors.last
        let from = arc.presentation()?.strokeEnd ?? arc.strokeEnd
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        arc.strokeEnd = min(percent, 100) / 100
        CATransaction.commit()
        if animated, window != nil { fill(from: from) }
    }

    private func fill(from: CGFloat) {
        let fill = CABasicAnimation(keyPath: "strokeEnd")
        (fill.fromValue, fill.toValue, fill.duration) = (from, arc.strokeEnd, 0.8)
        fill.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
        arc.add(fill, forKey: "fill")
    }
}

private struct LimitGauge: View {
    let limit: Limit
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 7) {
            ZStack {
                Circle().stroke(.white.opacity(0.1), lineWidth: 8)
                Ring(percent: limit.pct, animates: !reduceMotion)
                if let pace = limit.pace() {
                    // Where an even pace would be by now: use beyond this mark runs out early.
                    Capsule().fill(.white).frame(width: 2.5, height: 13).offset(y: -36).rotationEffect(.degrees(pace * 360))
                        .shadow(color: .black, radius: 2)
                }
                Text("\(Int(limit.pct.rounded()))%").font(.system(size: 19, weight: .bold).monospacedDigit())
            }
            .frame(width: 72, height: 72)
            .padding(4)
            VStack(spacing: 1) {
                Text(limit.title).font(.system(size: 13, weight: .semibold))
                TimelineView(.everyMinute) { Text(limit.resets == nil ? " " : "resets in \(limit.timeLeft(at: $0.date))").foregroundStyle(.secondary) }
                Text(limit.clock).fontWeight(.semibold).monospacedDigit()
            }
            .font(.system(size: 11)).lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .help([resetTime, limit.note ?? ""].filter { !$0.isEmpty }.joined(separator: "\n"))
        .accessibilityElement(children: .combine)
    }

    private var resetTime: String {
        limit.resets.map { "Resets " + Date(timeIntervalSince1970: $0).formatted(.dateTime.weekday().day().month().hour().minute()) } ?? ""
    }
}

private struct BorrowedTag: View {
    var body: some View {
        Image(systemName: "person.2.fill").font(.system(size: 9)).foregroundStyle(Color.lavender).accessibilityLabel("Borrowed")
            .help("Borrowed: someone else's account. Auto-switch uses yours first, whatever the order, and this one only in the last day before its weekly reset while it is under 80%.")
    }
}

private struct OtherAccount: View {
    @ObservedObject var claude: ClaudeStore
    let account: Account

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Text(claude.name(account)).font(.system(size: 12, weight: .semibold)).truncationMode(.middle)
                    if account.borrowed == true { BorrowedTag() }
                    if account.holdsReset {
                        HStack(spacing: 2) {
                            Image(systemName: "gift.fill").font(.system(size: 9))
                            if let count = account.resets?.count { Text("\(count)").font(.system(size: 10, weight: .bold)) }
                        }
                        .foregroundStyle(Color.lavender).help(account.resetDetail)
                        .accessibilityElement(children: .ignore).accessibilityLabel(account.resetDetail)
                    }
                }
                if let error = account.error {
                    Text(error).font(.system(size: 10)).foregroundStyle(.orange).help(error)
                } else {
                    TimelineView(.everyMinute) { now in
                        Grid(alignment: .leading, horizontalSpacing: 6, verticalSpacing: 2) { ForEach(account.limits.prefix(2)) { meter($0, now.date) } }
                            .font(.system(size: 10.5, weight: .medium).monospacedDigit()).fixedSize()
                    }
                }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            Button("Switch") { claude.use(account) }
                .buttonStyle(PillButton()).fixedSize()
                .disabled(claude.changing)
                .accessibilityLabel("Switch to \(claude.name(account))")
        }
        .padding(.leading, 11).padding(.trailing, 8).padding(.vertical, 7)
        .card(radius: 12)
        .contextMenu { Button("Switch and open limit resets…") { claude.openReset(account) } }
    }

    /// How full it is, the time left, and the time it starts again.
    private func meter(_ limit: Limit, _ now: Date) -> some View {
        GridRow {
            Text(limit.label).foregroundStyle(.secondary)
            Capsule().fill(.white.opacity(0.14)).frame(width: 20, height: 4)
                .overlay(alignment: .leading) {
                    Capsule().fill(levelGradient(limit.pct)).frame(width: max(4, 20 * min(limit.pct, 100) / 100))
                }
            Text("\(Int(limit.pct.rounded()))%").gridColumnAlignment(.trailing)
            Text(limit.timeLeft(at: now)).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
            Text(limit.clock).fontWeight(.semibold)
        }
        .help("\(limit.title): resets in \(limit.timeLeft(at: now)), \(limit.clock)")
    }
}

/// The order auto-switch follows, and the use at which it leaves each account.
struct AutoSwitchEditor: View {
    @ObservedObject var claude: ClaudeStore
    static let row: CGFloat = 34, gap: CGFloat = 6

    /// The place a row dragged this far would take.
    static func place(from index: Int, distance: CGFloat, count: Int) -> Int {
        min(max(index + Int((distance / (row + gap)).rounded()), 0), count - 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Moves on when an account reaches its limit below, to the first one in this order that has room. Drag to reorder.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
            ScrollView {
                SwitchRows(claude: claude).frame(height: (Self.row + Self.gap) * CGFloat(claude.accounts.count) - Self.gap)
            }
        }
    }
}

private struct SwitchRows: NSViewRepresentable {
    @ObservedObject var claude: ClaudeStore
    func makeNSView(context: Context) -> SwitchRowsView { SwitchRowsView(claude) }
    func updateNSView(_ view: SwitchRowsView, context: Context) { view.show() }
}

/// Moves whole rows as pictures. In SwiftUI every step of a drag laid out the panel again, which took longer than a frame.
private final class SwitchRowsView: NSView {
    private let claude: ClaudeStore
    private var rows: [Account.ID: NSHostingView<SwitchRow>] = [:]
    private var drag: (id: Account.ID, from: Int, start: CGFloat, distance: CGFloat)?

    init(_ claude: ClaudeStore) {
        self.claude = claude
        super.init(frame: .zero)
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    // The names are the handle; the menus and arrows to their right get their clicks.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit != nil && convert(point, from: superview).x < bounds.width - SwitchRow.controls ? self : hit
    }

    func show() {
        for (id, row) in rows where !claude.accounts.contains(where: { $0.id == id }) {
            row.removeFromSuperview()
            rows[id] = nil
        }
        for (index, account) in claude.accounts.enumerated() {
            let content = SwitchRow(index: index, count: claude.accounts.count, account: account, name: claude.name(account), isOn: !claude.changing, claude: claude)
            if let row = rows[account.id] {
                if row.rootView != content { row.rootView = content }
            } else {
                let row = FirstClickHostingView(rootView: content)
                row.sizingOptions = []
                row.wantsLayer = true
                row.layer?.cornerRadius = 12
                addSubview(row)
                rows[account.id] = row
            }
        }
        arrange()
    }

    override func layout() {
        super.layout()
        arrange()
    }

    /// The dragged row follows the pointer within the list; the ones it passes make room.
    private func arrange() {
        let step = AutoSwitchEditor.row + AutoSwitchEditor.gap, last = claude.accounts.count - 1
        let to = drag.map { AutoSwitchEditor.place(from: $0.from, distance: $0.distance, count: last + 1) }
        for (index, account) in claude.accounts.enumerated() {
            guard let row = rows[account.id] else { continue }
            var y = step * CGFloat(index)
            if let drag, let to {
                if index == drag.from { y += min(max(drag.distance, -y), step * CGFloat(last) - y) }
                else if drag.from < index, index <= to { y -= step }
                else if to <= index, index < drag.from { y += step }
            }
            let new = CGRect(x: 0, y: y, width: bounds.width, height: AutoSwitchEditor.row), old = row.frame
            guard new != old else { continue }
            row.frame = new
            guard old.width == new.width, account.id != drag?.id, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { continue }
            // From where it was to where it is now; several of these add up when it is moved again on the way.
            let slide = CASpringAnimation(perceptualDuration: 0.25, bounce: 0.1)
            (slide.keyPath, slide.fromValue, slide.toValue, slide.isAdditive) = ("position.y", old.minY - new.minY, 0, true)
            row.layer?.add(slide, forKey: nil)
        }
    }

    private func lift(_ row: NSView?, _ isUp: Bool) {
        guard let row else { return }
        row.layer?.zPosition = isUp ? 1 : 0
        row.layer?.backgroundColor = isUp ? CGColor(gray: 0.2, alpha: 1) : nil
        let shadow = NSShadow()
        (shadow.shadowColor, shadow.shadowBlurRadius, shadow.shadowOffset) = (.black.withAlphaComponent(0.5), 8, CGSize(width: 0, height: -3))
        row.shadow = isUp ? shadow : nil
    }

    override func mouseDown(with event: NSEvent) {
        let y = convert(event.locationInWindow, from: nil).y, step = AutoSwitchEditor.row + AutoSwitchEditor.gap, index = Int(y / step)
        guard !claude.changing, claude.accounts.indices.contains(index), y - step * CGFloat(index) < AutoSwitchEditor.row else { return }
        drag = (claude.accounts[index].id, index, y, 0)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let drag else { return }
        let distance = convert(event.locationInWindow, from: nil).y - drag.start
        if drag.distance == 0 {
            guard abs(distance) >= 4 else { return }
            lift(rows[drag.id], true)
        }
        self.drag?.distance = distance
        arrange()
    }

    override func mouseUp(with event: NSEvent) {
        guard let ended = drag else { return }
        drag = nil
        lift(rows[ended.id], false)
        claude.move(ended.id, to: AutoSwitchEditor.place(from: ended.from, distance: ended.distance, count: claude.accounts.count))
        arrange() // If it goes back to its place, nothing else says so.
    }
}

private struct SwitchRow: View, Equatable {
    /// The width of the menus and arrows on the right.
    static let controls: CGFloat = 292
    let index: Int, count: Int, account: Account, name: String, isOn: Bool
    let claude: ClaudeStore

    nonisolated static func == (a: Self, b: Self) -> Bool { (a.index, a.count, a.name, a.isOn) == (b.index, b.count, b.name, b.isOn) && a.account == b.account }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
            Text("\(index + 1)").foregroundStyle(.secondary).monospacedDigit()
            Text(name).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
            if account.active { Text("in use").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.ice) }
            if account.borrowed == true { BorrowedTag() }
            Spacer()
            point(account, "five_hour", "5 hours")
            point(account, "seven_day", "Week")
            IconButton("Move \(name) up", icon: "chevron.up") { move(account, to: index - 1) }
                .disabled(index == 0).opacity(index == 0 ? 0.3 : 1)
            IconButton("Move \(name) down", icon: "chevron.down") { move(account, to: index + 1) }
                .disabled(index == count - 1).opacity(index == count - 1 ? 0.3 : 1)
        }
        .padding(.leading, 12).padding(.trailing, 6)
        .frame(height: AutoSwitchEditor.row)
        .card(radius: 12)
        .disabled(!isOn)
        // It is in a view of its own, which knows nothing of the panel around it.
        .modifier(PanelText())
    }

    private func move(_ account: Account, to place: Int) { claude.move(account.id, to: place) }

    private func point(_ account: Account, _ key: String, _ title: String) -> some View {
        let now = Int((account.at?[key] ?? 95).rounded())
        return HStack(spacing: 4) {
            Text(title).font(.system(size: 11)).foregroundStyle(.secondary)
            Menu {
                ForEach(Set(stride(from: 50, through: 100, by: 5)).union([now]).sorted(), id: \.self) { percent in
                    Button { claude.setSwitchPoint(account, key, percent) } label: {
                        if percent == now { Label("\(percent)%", systemImage: "checkmark") } else { Text("\(percent)%") }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text("\(now)%").monospacedDigit()
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(.secondary)
                }
                .frame(width: 52, height: 24, alignment: .leading) // "100%", so that the columns line up
                .contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("\(name), leave at, \(title)")
        }
        .padding(.trailing, 6)
    }
}
