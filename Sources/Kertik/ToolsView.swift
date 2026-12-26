import SwiftUI

/// What the Tools tab offers.
enum Utility: String, CaseIterable {
    case prayer = "Prayer times", currency = "Currency", world = "World clock", calculator = "Calculator", color = "Color", countdown = "Countdown"
    case prompter = "Teleprompter", stats = "Stats", screenTime = "Screen time"
}

/// Which tool is open, nil for the tiles. Apart from the model, so that a change of it leaves the tabs and all else in the notch alone.
@MainActor final class OpenTool: ObservableObject {
    @Published var open = Utility(rawValue: UserDefaults.standard.string(forKey: "tool") ?? "") { didSet { UserDefaults.standard.set(open?.rawValue, forKey: "tool") } }
    /// While the teleprompter runs nothing else is in the way of the words.
    @Published var isPrompting = false
}

struct ToolsView: View {
    let model: NotchModel
    @ObservedObject var tools: OpenTool

    var body: some View {
        if let open = tools.open {
            VStack(spacing: 8) {
                if !tools.isPrompting { ToolStrip(tools: tools, open: open) }
                Pages(model: model, page: .tool(open))
            }
        } else {
            // The first is as wide as two.
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach([Utility.allCases.prefix(4), Utility.allCases.dropFirst(4)], id: \.first) { row in
                    GridRow { ForEach(row, id: \.self) { tool in ToolTile(model: model, tool: tool).gridCellColumns(tool == .prayer ? 2 : 1) } }
                }
            }
        }
    }
}

struct ToolView: View {
    /// Not observed: with every tool kept, each change of it would go through all of them.
    let model: NotchModel, tool: Utility

    var body: some View {
        switch tool {
        case .prayer: PrayerView(model: model, prayers: model.prayers)
        case .currency: CurrencyView(currency: model.currency)
        case .world: WorldView(world: model.world)
        case .calculator: CalculatorView(model: model)
        case .color: ColorsView(model: model)
        case .countdown: CountdownView(countdown: model.countdown)
        case .prompter: PrompterView(model: model, tools: model.tools)
        case .stats: WhileSeen(model: model, tools: model.tools, tool: tool) { StatsView(stats: model.stats) }
        case .screenTime: ScreenTimeView(screenTime: model.screenTime)
        }
    }
}

/// For what costs power or takes the keyboard: nothing of it goes on unseen.
struct WhileSeen<Content: View>: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var tools: OpenTool
    let tool: Utility
    @ViewBuilder let content: () -> Content
    var body: some View { if model.shows(.tools), tools.open == tool { content() } }
}

/// All the tools in one line, the open one with its name.
private struct ToolStrip: View {
    let tools: OpenTool, open: Utility
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Utility.allCases, id: \.self) { tool in
                StripButton(tool: tool, isOpen: tool == open) { tools.open = tool }
            }
            Spacer(minLength: 8)
            IconButton("All tools", icon: "square.grid.2x2") { tools.open = nil }
        }
        .frame(height: 28)
        .padding(.horizontal, -8)
        .animation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.15), value: open)
    }
}

private struct StripButton: View {
    let tool: Utility, isOpen: Bool, action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                PixelIcon(picture: tool.picture, pixel: 1).opacity(isOpen || hovering ? 1 : 0.65)
                if isOpen { Text(tool.rawValue).font(.system(size: 12, weight: .semibold)).fixedSize().transition(.opacity) }
            }
            .padding(.horizontal, isOpen ? 12 : 9).frame(height: 28)
            .card(isOpen ? 0.18 : hovering ? 0.08 : 0, radius: 14)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(tool.rawValue)
        .accessibilityLabel(tool.rawValue).accessibilityAddTraits(isOpen ? .isSelected : [])
    }
}

/// A tool, with what it has to say right now.
private struct ToolTile: View {
    let model: NotchModel, tool: Utility
    @AppStorage("colors") private var colors = ""
    @AppStorage("promptText") private var speech = ""

    var body: some View {
        Tile(title: tool.rawValue, picture: tool.picture, height: 86) { model.tools.open = tool } detail: { detail }
            .overlay(alignment: .trailing) { if tool == .prayer { PrayerVignette(prayers: model.prayers) } }
    }

    @ViewBuilder private var detail: some View {
        switch tool {
        case .prayer: TimelineView(.everyMinute) { context in
            Live(model.prayers) { prayers in
                prayers.next(after: context.date).map { "\($0.prayer.name(in: prayers.city?.country_code)) in \(PrayerStore.left($0.time, from: context.date))" } ?? "In your city"
            }
        }
        case .currency: Live(model.currency) { rates in
            let (from, to) = (rates.shown[0], rates.shown[1])
            return rates.convert(1, from, to).map { "\(from) \(CurrencyStore.format($0))" } ?? "Today's rates"
        }
        case .world: TimelineView(.everyMinute) { context in
            Live(model.world) { world in
                world.zones.first.flatMap { TimeZone(identifier: $0) }.map { "\(WeatherStore.cityOfTimeZone($0.identifier)) \(context.date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: $0)))" } ?? "Any city"
            }
        }
        case .calculator: Text("Quick sums")
        case .color: Text(colors.split(separator: " ").first.map { "#\($0)" } ?? "Off the screen")
        case .countdown: TimelineView(.everyMinute) { context in
            Live(model.countdown) { countdown in
                countdown.next(after: context.date).map { event, days in days == 0 ? "\(event.name) today" : "\(days) \(days == 1 ? "day" : "days") to go" } ?? "To any day"
            }
        }
        case .prompter: Text(speech.isEmpty ? "For your speech" : "\(speech.split(whereSeparator: \.isWhitespace).count) words")
        case .stats: Live(model.stats) { "Processor \($0.reading.cpu)%" }
        case .screenTime: Live(model.screenTime) { "\(clockText(Double($0.total(Date()) / 60))) today" }
        }
    }
}

/// A line that follows one store, so that nothing else is drawn again with it.
private struct Live<Store: ObservableObject>: View {
    @ObservedObject var store: Store
    let words: (Store) -> String
    init(_ store: Store, words: @escaping (Store) -> String) { (self.store, self.words) = (store, words) }
    var body: some View { Text(words(store)) }
}

/// The last line of every tool: what there is to know on the left, what there is to do on the right.
struct ToolFooter<Note: View, Actions: View>: View {
    @ViewBuilder let note: Note
    @ViewBuilder let actions: Actions

    var body: some View {
        HStack(spacing: 8) {
            note.font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
            Spacer(minLength: 0)
            actions
        }
        .frame(height: 28)
    }
}

struct Tile<Detail: View>: View {
    let title: String, picture: CGImage, height: CGFloat
    let action: () -> Void
    @ViewBuilder let detail: Detail
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 1) {
                PixelIcon(picture: picture, pixel: 2).offset(y: hovering ? -2 : 0).padding(.bottom, height > 80 ? 7 : 4)
                Text(title).font(.system(size: height > 80 ? 12.5 : 12, weight: .semibold)).minimumScaleFactor(0.75)
                detail.font(.system(size: 10.5, weight: .medium).monospacedDigit()).foregroundStyle(.white.opacity(0.7))
            }
            .lineLimit(1)
            .padding(.horizontal, height > 80 ? 12 : 8).frame(maxWidth: .infinity, alignment: .leading).frame(height: height)
            .card(hovering ? 0.16 : 0.08)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.spring(duration: 0.25, bounce: 0.4), value: hovering)
    }
}

/// Small words to choose one of, the chosen one lit.
struct Choices<Value: Hashable>: View {
    let values: [Value]
    @Binding var chosen: Value
    let name: (Value) -> String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(values, id: \.self) { value in
                let active = value == chosen
                Button { chosen = value } label: {
                    Text(name(value)).font(.system(size: 12, weight: .semibold)).lineLimit(1).fixedSize()
                        .padding(.horizontal, 10).frame(height: 24)
                        .card(active ? 0.18 : 0, radius: 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(active ? 1 : 0.6))
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
    }
}

/// Every key and click, also right ones, for games and the like. Whoever starts one wants its keys;
/// closing the notch gives the keyboard back.
struct InputArea: NSViewRepresentable {
    /// False for a key that means nothing here.
    var onKey: (NSEvent) -> Bool = { _ in false }
    var onClick: (CGPoint, _ isRight: Bool) -> Void = { _, _ in }

    func makeNSView(context: Context) -> Area { Area() }
    func updateNSView(_ view: Area, context: Context) { (view.onKey, view.onClick) = (onKey, onClick) }

    final class Area: NSView {
        var onKey: (NSEvent) -> Bool = { _ in false }, onClick: (CGPoint, Bool) -> Void = { _, _ in }
        override var isFlipped: Bool { true }
        override var acceptsFirstResponder: Bool { true }
        override var needsPanelToBecomeKey: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func viewDidMoveToWindow() {
            window?.makeKey()
            window?.makeFirstResponder(self)
        }
        override func keyDown(with event: NSEvent) { if !onKey(event) { super.keyDown(with: event) } }
        // The Edit menu would take ⌘C and ⌘V.
        override func performKeyEquivalent(with event: NSEvent) -> Bool { window?.firstResponder === self && onKey(event) }
        override func mouseDown(with event: NSEvent) {
            window?.makeFirstResponder(self)
            onClick(convert(event.locationInWindow, from: nil), event.modifierFlags.contains(.control))
        }
        override func rightMouseDown(with event: NSEvent) { onClick(convert(event.locationInWindow, from: nil), true) }
    }
}

func copyText(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}

// MARK: - Calculator

/// Works out "2 + 3 × (4 − 1)". A percent counts from what is before it: "200 + 10%" is 220.
struct Calculation {
    private let text: [Character]
    private var place = 0, isPercent = false

    static func value(_ text: String) -> Double? {
        // Brackets in brackets go as deep as the text is long.
        guard text.count <= 200 else { return nil }
        var work = Calculation(text: text.map { ["×": "*", "÷": "/", "−": "-"][$0] ?? $0 }.filter { !$0.isWhitespace })
        guard let value = work.sum(), work.place == work.text.count, value.isFinite else { return nil }
        return value
    }
    private init(text: [Character]) { self.text = text }

    private mutating func take(_ marks: String) -> Character? {
        guard place < text.count, marks.contains(text[place]) else { return nil }
        place += 1
        return text[place - 1]
    }
    private mutating func sum() -> Double? {
        guard var value = product() else { return nil }
        while let sign = take("+-") {
            isPercent = false
            guard var next = product() else { return nil }
            if isPercent { next *= value }
            value += sign == "+" ? next : -next
        }
        isPercent = false
        return value
    }
    private mutating func product() -> Double? {
        guard var value = power() else { return nil }
        while let sign = take("*/") {
            guard let next = power() else { return nil }
            isPercent = false
            value = sign == "*" ? value * next : value / next
        }
        return value
    }
    private mutating func power() -> Double? {
        if let sign = take("+-") { return power().map { sign == "-" ? -$0 : $0 } }
        guard var value = atom() else { return nil }
        isPercent = take("%") != nil
        if isPercent { value /= 100 }
        guard take("^") != nil else { return value }
        return power().map { pow(value, $0) }
    }
    private mutating func atom() -> Double? {
        if take("(") != nil {
            guard let value = sum(), take(")") != nil else { return nil }
            return value
        }
        let start = place
        while take("0123456789.,") != nil {}
        return CurrencyStore.number(String(text[start..<place]))
    }

    /// The calculator's key for what was typed.
    static func key(_ typed: String) -> String? {
        ["*": "×", "/": "÷", "-": "−", "\r": "=", "\u{3}": "=", "\u{1B}": "C", "\u{7F}": "⌫"][typed] ?? (typed.count == 1 && "0123456789.,+%^()= ".contains(typed) ? typed : nil)
    }

    static func format(_ value: Double, grouped: Bool = true) -> String {
        value.formatted(.number.locale(Locale(identifier: "en_US")).precision(.significantDigits(1...12)).grouping(grouped ? .automatic : .never))
    }
}

private struct CalculatorView: View {
    let model: NotchModel
    private static let keys = [["7", "8", "9", "÷", "C"], ["4", "5", "6", "×", "("], ["1", "2", "3", "−", ")"], ["0", ".", "%", "+", "="]]
    @State private var text = ""
    @State private var past: [(sum: String, value: Double)] = []
    @State private var answer: String?
    @State private var copied = false

    var body: some View {
        let value = Calculation.value(text)
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .trailing, spacing: 4) {
                    TextField("2 + 3 × 4", text: $text).textFieldStyle(.plain).font(.system(size: 17, weight: .medium)).multilineTextAlignment(.trailing).onSubmit(finish)
                    Button { _ = copy() } label: {
                        HStack(alignment: .firstTextBaseline) {
                            Text(value == nil ? "" : copied ? "Copied" : "Copy").font(.system(size: 11, weight: .medium)).foregroundStyle(copied ? Color.ice : .white.opacity(0.6))
                            Spacer(minLength: 0)
                            Text(value.map { Calculation.format($0) } ?? "0").font(.system(size: 34, weight: .bold).monospacedDigit()).foregroundStyle(.white.opacity(value == nil ? 0.3 : 1)).minimumScaleFactor(0.4)
                        }
                        .frame(height: 42).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16).frame(height: 92).card(0.14)
                // The paper that comes out of it.
                VStack(spacing: 0) {
                    ForEach(past.suffix(4).reversed(), id: \.sum) { line in
                        Button { text = Calculation.format(line.value, grouped: false) } label: {
                            HStack {
                                Text(line.sum).foregroundStyle(.white.opacity(0.7))
                                Spacer(minLength: 12)
                                Text(Calculation.format(line.value)).fontWeight(.semibold)
                            }
                            .font(.system(size: 12).monospacedDigit()).frame(height: 26).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).help("Go on with this")
                    }
                    if past.isEmpty { Text("Type it or click it. 200 + 10% makes 220.").font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).frame(maxWidth: .infinity, alignment: .leading).frame(height: 26) }
                }
                .padding(.horizontal, 16).padding(.top, 5)
            }
            .lineLimit(1)
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(Self.keys, id: \.self) { row in
                    GridRow { ForEach(row, id: \.self) { key in CalculatorKey(key: key) { press(key) } } }
                }
            }
            .fixedSize()
        }
        .background { WhileSeen(model: model, tools: model.tools, tool: .calculator) { InputArea(onKey: type) } }
        .onChange(of: text) { copied = false }
    }

    private func type(_ event: NSEvent) -> Bool {
        let typed = event.characters ?? ""
        if event.modifierFlags.contains(.command) {
            if typed == "c" { return copy() }
            guard typed == "v", let sum = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), Calculation.value(sum) != nil else { return false }
            press(sum)
            return true
        }
        guard let key = Calculation.key(typed) else { return false }
        press(key)
        return true
    }
    private func copy() -> Bool {
        guard let value = Calculation.value(text) else { return false }
        copyText(Calculation.format(value, grouped: false))
        copied = true
        return true
    }
    private func press(_ key: String) {
        // A number right after an answer begins a new sum.
        if text == answer, "0123456789.(".contains(key.prefix(1)) { text = "" }
        answer = nil
        switch key {
        case "C": text = ""
        case "⌫": text = String(text.dropLast())
        case "=": finish()
        default: text += key
        }
    }
    private func finish() {
        guard let value = Calculation.value(text), Double(text) == nil else { return }
        past.removeAll { $0.sum == text }
        past.append((text, value))
        text = Calculation.format(value, grouped: false)
        answer = text
    }
}

private struct CalculatorKey: View {
    let key: String, action: () -> Void
    @State private var hovering = false
    var body: some View {
        let isDigit = "0123456789.".contains(key)
        Button(action: action) {
            Text(key).font(.system(size: 18, weight: .semibold)).foregroundStyle(key == "=" ? .black : isDigit ? .white : Color.ice)
                .frame(width: 50, height: 47)
                .background(key == "=" ? AnyShapeStyle(iceGradient) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .card(hovering ? 0.24 : isDigit ? 0.13 : 0.06, radius: 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .onHover { hovering = $0 }
    }
}

/// Gives way under the pointer.
struct Pressed: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.93 : 1).animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

// MARK: - Color

enum ColorFormat: String, CaseIterable {
    case hex = "HEX", rgb = "RGB", hsl = "HSL"

    /// `hex` is six digits.
    func text(_ hex: String) -> String {
        let number = Int(hex, radix: 16) ?? 0, parts = [16, 8, 0].map { number >> $0 & 255 }
        let (r, g, b) = (Double(parts[0]) / 255, Double(parts[1]) / 255, Double(parts[2]) / 255)
        switch self {
        case .hex: return "#" + hex
        case .rgb: return "rgb(\(parts.map(String.init).joined(separator: ", ")))"
        case .hsl:
            let high = max(r, g, b), low = min(r, g, b), span = high - low, light = (high + low) / 2
            let hue = span == 0 ? 0 : high == r ? (g - b) / span : high == g ? (b - r) / span + 2 : (r - g) / span + 4
            let strength = span == 0 ? 0 : span / (1 - abs(2 * light - 1))
            return "hsl(\(Int((hue < 0 ? hue + 6 : hue) * 60 + 0.5) % 360), \(Int((strength * 100).rounded()))%, \(Int((light * 100).rounded()))%)"
        }
    }
}

private struct ColorsView: View {
    let model: NotchModel
    /// The one to copy as when a color is picked: the last one the user took.
    @AppStorage("colorFormat") private var format = ColorFormat.hex
    /// The last ones, six digits each, with spaces between.
    @AppStorage("colors") private var kept = ""
    @State private var chosen: String?
    @State private var copied: String?
    @State private var sampler: NSColorSampler?

    var body: some View {
        let colors = kept.split(separator: " ").map(String.init)
        VStack(spacing: 8) {
            if let hex = chosen.flatMap({ colors.contains($0) ? $0 : nil }) ?? colors.first {
                HStack(alignment: .top, spacing: 14) {
                    // Like a chip from a paint shop.
                    VStack(alignment: .leading, spacing: 0) {
                        Color(hex: hex)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("#" + hex).font(.system(size: 14, weight: .bold))
                            Text(copied.map { "Copied as \($0)" } ?? "Click a line to copy").font(.system(size: 10.5, weight: .medium)).opacity(0.65)
                        }
                        .foregroundStyle(.black).padding(.horizontal, 11).frame(maxWidth: .infinity, alignment: .leading).frame(height: 42).background(Color(hex: "F4F7FC"))
                    }
                    .frame(width: 164).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(ColorFormat.allCases, id: \.self) { one in
                            Button {
                                format = one
                                copy(hex)
                            } label: {
                                HStack {
                                    Text(one.rawValue).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.6)).frame(width: 34, alignment: .leading)
                                    Text(one.text(hex)).font(.system(size: 13, weight: .semibold).monospacedDigit())
                                    Spacer(minLength: 0)
                                    Image(systemName: copied == one.rawValue ? "checkmark" : "doc.on.doc").font(.system(size: 11, weight: .medium)).foregroundStyle(copied == one.rawValue ? Color.ice : .white.opacity(0.6))
                                }
                                .padding(.horizontal, 12).frame(height: 32).card(one == format ? 0.14 : 0.08, radius: 10).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).accessibilityLabel("Copy \(one.text(hex))")
                        }
                        Spacer(minLength: 0)
                        HStack(spacing: 6) {
                            ForEach(colors, id: \.self) { one in
                                Button { (chosen, copied) = (one, nil) } label: {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(hex: one)).frame(maxWidth: 30).frame(height: 30)
                                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.white.opacity(one == hex ? 1 : 0.2), lineWidth: one == hex ? 2 : 1))
                                }
                                .buttonStyle(Pressed()).help(format.text(one)).accessibilityLabel("#" + one).accessibilityAddTraits(one == hex ? .isSelected : [])
                            }
                        }
                    }
                }
            } else {
                VStack(spacing: 12) {
                    PixelIcon(picture: Utility.color.picture, pixel: 4)
                    Text("Take any color off the screen. It is copied at once.").foregroundStyle(.white.opacity(0.7))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            ToolFooter { Text("The last twelve stay here") } actions: {
                if !colors.isEmpty { Button("Clear") { kept = "" }.buttonStyle(PillButton()) }
                Button(action: pick) { Label("Pick a color", systemImage: "eyedropper") }.buttonStyle(PillButton(prominent: true))
            }
        }
    }

    private func pick() {
        let sampler = NSColorSampler()
        self.sampler = sampler // It works only as long as someone holds on to it.
        model.holdsOpen = true
        sampler.show { color in
            MainActor.assumeIsolated {
                self.sampler = nil
                model.holdsOpen = false
                guard let color = color?.usingColorSpace(.sRGB) else { return }
                let hex = [color.redComponent, color.greenComponent, color.blueComponent].map { String(format: "%02X", Int((min(max($0, 0), 1) * 255).rounded())) }.joined()
                kept = ([hex] + kept.split(separator: " ").map(String.init).filter { $0 != hex }).prefix(12).joined(separator: " ")
                chosen = hex
                copy(hex)
            }
        }
    }
    private func copy(_ hex: String) {
        copyText(format.text(hex))
        copied = format.rawValue
    }
}

extension Color {
    init(hex: String) {
        let number = Int(hex, radix: 16) ?? 0
        self.init(.sRGB, red: Double(number >> 16 & 255) / 255, green: Double(number >> 8 & 255) / 255, blue: Double(number & 255) / 255)
    }
}

// MARK: - Countdown

@MainActor final class CountdownStore: ObservableObject {
    struct Event: Codable, Identifiable, Equatable { var id = UUID(); let name: String, date: Date }
    @Published private(set) var events: [Event] { didSet { defaults.set(try? JSONEncoder().encode(events), forKey: "events") } }
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        events = defaults.data(forKey: "events").flatMap { try? JSONDecoder().decode([Event].self, from: $0) }
            ?? [Event(name: "New Year", date: Calendar.current.nextDate(after: Date(), matching: DateComponents(month: 1, day: 1), matchingPolicy: .nextTime)!)]
    }

    func add(_ name: String, _ date: Date) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { events = (events + [Event(name: name, date: date)]).sorted { $0.date < $1.date } }
    }
    func remove(_ event: Event) { events.removeAll { $0.id == event.id } }

    func next(after now: Date) -> (event: Event, days: Int)? {
        events.lazy.map { ($0, Self.days(to: $0.date, from: now)) }.first { $0.1 >= 0 }
    }

    /// Midnights in between, below zero for what is over.
    nonisolated static func days(to date: Date, from now: Date) -> Int {
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
    }
}

private struct CountdownView: View {
    @ObservedObject var countdown: CountdownStore
    @State private var name = ""
    @State private var date = Self.usual
    @State private var isPicking = false
    private static var usual: Date { Date().addingTimeInterval(7 * 86400) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                DayPicker(isShown: isPicking, chosen: date, events: Dictionary(countdown.events.map { (Calendar.current.startOfDay(for: $0.date), $0.name) }) { first, _ in first }) { (date, isPicking) = ($0, false) }
                    .opacity(isPicking ? 1 : 0).allowsHitTesting(isPicking).accessibilityHidden(!isPicking)
                cards.opacity(isPicking ? 0 : 1).allowsHitTesting(!isPicking).accessibilityHidden(isPicking)
            }
            .frame(maxHeight: .infinity)
            .animation(.easeOut(duration: 0.15), value: isPicking)
            HStack(spacing: 8) {
                TextField("What are you waiting for?", text: $name).textFieldStyle(.plain).onSubmit(add)
                Button { isPicking.toggle() } label: {
                    HStack(spacing: 7) {
                        PixelIcon(picture: Utility.countdown.picture, pixel: 1)
                        Text(date.formatted(.dateTime.weekday().month().day().year())).monospacedDigit()
                        Image(systemName: "chevron.up").font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.6)).rotationEffect(.degrees(isPicking ? 180 : 0))
                    }
                }
                .buttonStyle(PillButton()).fixedSize().help("Choose the day")
                Button("Add", action: add).buttonStyle(PillButton(prominent: true)).disabled(name.isEmpty)
            }
            .padding(.leading, 14).padding(.trailing, 6).frame(height: 40).card(0.14)
        }
        // This view is kept for as long as Kertik runs.
        .onAppear { if CountdownStore.days(to: date, from: Date()) < 0 { date = Self.usual } }
        .onDisappear { isPicking = false }
    }

    private var cards: some View {
        TimelineView(.everyMinute) { context in
            let next = countdown.next(after: context.date)
            HStack(spacing: 8) {
                if let next { NextEvent(event: next.event, days: next.days) { countdown.remove(next.event) } }
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(countdown.events.filter { $0.id != next?.event.id }) { event in EventCard(event: event, now: context.date) { countdown.remove(event) } }
                    }
                }
                .scrollIndicators(.never)
                .overlay { if countdown.events.isEmpty { EmptyHint(text: "Add a day you are waiting for") } }
            }
        }
    }

    private func add() {
        countdown.add(name, date)
        (name, isPicking) = ("", false)
    }
}

/// The nearest day, and the cub on its way there.
private struct NextEvent: View {
    /// How far off the cub starts walking, in days.
    private static let way = 30.0
    let event: CountdownStore.Event, days: Int, remove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                if days == 0 { Text("Today").font(.system(size: 34, weight: .bold)).foregroundStyle(Color.ice) } else {
                    PixelTime(text: "\(days)", pixel: 6)
                    Text(days == 1 ? "day" : "days").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                }
            }
            .frame(height: 42)
            Text(event.name).font(.system(size: 14, weight: .semibold)).padding(.top, 8)
            Text(event.date.formatted(date: .complete, time: .omitted)).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7))
            Spacer(minLength: 0)
            GeometryReader { area in way(area.size.width) }
            .frame(height: 20)
            .accessibilityHidden(true)
        }
        .lineLimit(1)
        .padding(14).frame(width: 250).frame(maxHeight: .infinity).card(0.14)
        .modifier(Removable(name: event.name, remove: remove))
    }

    /// The cub's steps up to the flag, lit as far as it has come.
    private func way(_ width: CGFloat) -> some View {
        let share: Double = 1 - min(Double(days), Self.way) / Self.way
        let walked: CGFloat = ((width - 42) * share).rounded()
        return ZStack(alignment: .topLeading) {
            Canvas { context, size in
                for x in stride(from: CGFloat(1), to: width - 16, by: 8) {
                    context.fill(Path(CGRect(x: x, y: size.height - 2, width: 4, height: 2)), with: .color(x < walked + 13 ? .ice : .white.opacity(0.25)))
                }
            }
            Image(decorative: Self.flag, scale: 1).resizable().interpolation(.none).frame(width: 14, height: 18).offset(x: width - 14, y: 2)
            PetView(mood: days == 0 ? .dance : .calm).offset(x: walked, y: 1)
        }
    }

    private static let flag = PetArt.picture(of: ["k......", "sff....", "sffff..", "sffffff", "sffff..", "sff....", "s......", "s......", "s......"])
}

private struct EventCard: View {
    let event: CountdownStore.Event, now: Date, remove: () -> Void

    var body: some View {
        let days = CountdownStore.days(to: event.date, from: now)
        VStack(alignment: .leading, spacing: 2) {
            if days == 0 { Text("Today").font(.system(size: 22, weight: .bold)).foregroundStyle(Color.ice).frame(height: 28) } else { PixelTime(text: "\(abs(days))", pixel: 4) }
            Text(days < 0 ? "days ago" : days == 1 ? "day" : "days").font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).opacity(days == 0 ? 0 : 1)
            Spacer(minLength: 0)
            Text(event.name).font(.system(size: 13, weight: .semibold)).lineLimit(2)
            Text(event.date.formatted(date: .abbreviated, time: .omitted)).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
        }
        .padding(14).frame(width: 122, alignment: .leading).frame(maxHeight: .infinity).card()
        .modifier(Removable(name: event.name, remove: remove))
    }
}

/// A cross in the corner under the pointer.
struct Removable: ViewModifier {
    let name: String, remove: () -> Void
    @State private var hovering = false

    func body(content: Content) -> some View {
        content.overlay(alignment: .topTrailing) {
            Button(action: remove) { Label("Remove \(name)", systemImage: "xmark.circle.fill").labelStyle(.iconOnly) }
                .buttonStyle(.plain).foregroundStyle(.white.opacity(0.7)).padding(7).opacity(hovering ? 1 : 0)
        }
        .onHover { hovering = $0 }
    }
}
