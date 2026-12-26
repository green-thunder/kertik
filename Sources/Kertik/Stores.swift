import AppKit
import Combine

enum Tab: String, CaseIterable {
    case home = "Home", claude = "Claude", music = "Music", shelf = "Shelf", clipboard = "Clipboard", timer = "Timer", tools = "Tools", rest = "Break"
    var icon: String {
        switch self {
        case .home: "square.grid.2x2"
        case .claude: "gauge.with.needle"
        case .music: "music.note"
        case .shelf: "tray"
        case .clipboard: "doc.on.clipboard"
        case .timer: "timer"
        case .tools: "wrench.and.screwdriver"
        case .rest: "gamecontroller"
        }
    }
}

/// What the Break tab offers.
enum Activity: String, CaseIterable {
    case run = "Snow run", fish = "Fish catch", merge = "2048", blocks = "Blocks", mines = "Minesweeper", typing = "Typing", darts = "Darts", breathe = "Breathe"
    /// Of the panel, where the usual one is too low.
    var height: CGFloat? { self == .blocks ? 330 : self == .merge || self == .mines ? 278 : nil }
}

/// Where the open notch has its row of tabs.
enum TabPlace: String, CaseIterable { case top = "Top", bottom = "Bottom", left = "Left" }

@MainActor final class NotchModel: ObservableObject {
    static let allTabs = Tab.allCases.filter { $0 != .claude || ClaudeStore.isInstalled }
    private static let defaults = UserDefaults.standard

    /// Every tab there is, in the user's order. One that a new version brings goes to the end.
    @Published var tabOrder = kept("tabOrder").reduce(into: [Tab]()) { if allTabs.contains($1), !$0.contains($1) { $0.append($1) } } {
        didSet { Self.defaults.set(tabOrder.map(\.rawValue), forKey: "tabOrder") }
    }
    @Published var hiddenTabs = Set((defaults.stringArray(forKey: "hiddenTabs") ?? []).compactMap(Tab.init)) {
        didSet {
            Self.defaults.set(hiddenTabs.map(\.rawValue), forKey: "hiddenTabs")
            if !tabs.contains(tab) { tab = tabs[0] }
        }
    }
    /// The ones shown. Never none: the settings are reached from there.
    var tabs: [Tab] {
        let shown = tabOrder.filter { !hiddenTabs.contains($0) }
        return shown.isEmpty ? [.home] : shown
    }
    private static func kept(_ key: String) -> [Tab] { (defaults.stringArray(forKey: key) ?? []).compactMap(Tab.init) + allTabs }

    @Published var tabPlace = TabPlace(rawValue: defaults.string(forKey: "tabPlace") ?? "") ?? .top { didSet { Self.defaults.set(tabPlace.rawValue, forKey: "tabPlace") } }
    let tools = OpenTool()
    /// What the cub calls the user; the Mac's own name for them until they give another.
    @Published var name = defaults.string(forKey: "name") ?? NSFullUserName().split(separator: " ").first.map(String.init) ?? "" { didSet { Self.defaults.set(name, forKey: "name") } }

    @Published var isOpen = false
    @Published var pinned = false
    /// During a game or breathing the pointer may leave; a click in another app ends it.
    var holdsOpen = false
    @Published var activity: Activity?
    /// How loud the quack for every key is, in percent of the Mac's full volume; 0 is off.
    @Published var quack = UserDefaults.standard.object(forKey: "quackVolume") == nil ? 20 : UserDefaults.standard.integer(forKey: "quackVolume") {
        didSet {
            UserDefaults.standard.set(quack, forKey: "quackVolume")
            Quack.set(volume: Float(quack) / 100, preview: true)
        }
    }
    @Published var tab = Tab.home
    @Published var hasNotch = false
    @Published var squeeze = 0 // how much the closed notch leaves out, see ItemView
    /// What the panel grows out of: the real notch, or the drawn one in the menu bar.
    @Published var closedSize = CGSize(width: 240, height: 24)
    /// How far that is from the panel's middle, when the edge of the screen keeps the panel from centering on it.
    @Published var closedOffset: CGFloat = 0

    let todos = TodoStore()
    let shelf = ShelfStore()
    let clipboard = ClipboardStore()
    let timer = TimerStore()
    let weather = WeatherStore()
    private(set) lazy var prayers = PrayerStore(weather)
    let currency = CurrencyStore()
    let world = WorldStore()
    let countdown = CountdownStore()
    let volume = VolumeStore()
    let screenTime = ScreenTimeStore()
    let cub = CubStore()
    let nowPlaying = NowPlaying()
    let claude = ClaudeStore()
    let stats = SystemStats()

    /// Whether the user is looking at that tab. The pages are kept, so a hidden one has to know to rest.
    func shows(_ tab: Tab) -> Bool { isOpen && self.tab == tab }

    var openSize: CGSize {
        let height: CGFloat? = switch tab {
        // Every account in sight without scrolling, up to eight.
        case .claude: max(264, 42 + 64 * CGFloat(min(claude.accounts.count, 7)))
        case .tools: tools.open == nil ? 244 : 304
        case .rest: activity?.height
        default: nil
        }
        // Beside a real notch the tabs have less room. Below everything they leave it a row of its own.
        return CGSize(width: hasNotch ? 770 : 640, height: (height ?? 224) + (hasNotch && tabPlace == .bottom ? closedSize.height : 0))
    }
}

struct Todo: Codable, Identifiable, Equatable {
    var id = UUID()
    var text: String
    var done = false
    /// Nil is the first list, which was the only one once.
    var list: String?
}

@MainActor final class TodoStore: ObservableObject {
    static let lists = ["Personal", "Work", "Focus"]
    private let defaults: UserDefaults
    @Published var items: [Todo] {
        didSet { defaults.set(try? JSONEncoder().encode(items), forKey: "todos") }
    }
    @Published var list: String { didSet { defaults.set(list, forKey: "todoList") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        items = defaults.data(forKey: "todos").flatMap { try? JSONDecoder().decode([Todo].self, from: $0) } ?? []
        list = defaults.string(forKey: "todoList").flatMap { Self.lists.contains($0) ? $0 : nil } ?? Self.lists[0]
    }

    func isShown(_ todo: Todo) -> Bool { (todo.list ?? Self.lists[0]) == list }
    func add(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { items.append(Todo(text: text, list: list)) }
    }
    func clearDone() { items.removeAll { $0.done && isShown($0) } }
}

/// Holds links to files, not copies: the files stay where they are.
@MainActor final class ShelfStore: ObservableObject {
    private let defaults: UserDefaults
    @Published private(set) var files: [URL] {
        didSet { defaults.set(files.map(\.path), forKey: "shelf") }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        files = (defaults.stringArray(forKey: "shelf") ?? []).map { URL(fileURLWithPath: $0) }
    }

    func add(_ urls: [URL]) {
        for url in urls.map(\.standardizedFileURL) where !files.contains(url) { files.append(url) }
    }
    func remove(_ url: URL) { files.removeAll { $0 == url } }
    func clear() { files = [] }
    func removeMissing() { files.removeAll { !FileManager.default.fileExists(atPath: $0.path) } }
}

/// Text copied since launch. Kept in memory only, so nothing private is written to disk, except what the user pins.
@MainActor final class ClipboardStore: ObservableObject {
    struct Item: Identifiable, Equatable {
        let id = UUID()
        let text: String
        /// The bundle identifier of the app in front at the time.
        let app: String?
        var isPinned = false
    }
    static let limit = 50
    // Password managers mark what they copy with these types (nspasteboard.org).
    private static let privateTypes: Set<String> = [
        "org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "org.nspasteboard.AutoGeneratedType",
    ]

    /// The pinned ones come first.
    @Published private(set) var items: [Item]
    private let pasteboard: NSPasteboard, defaults: UserDefaults
    private var changeCount: Int
    private var poller: Timer?

    init(pasteboard: NSPasteboard = .general, defaults: UserDefaults = .standard) {
        (self.pasteboard, self.defaults) = (pasteboard, defaults)
        items = (defaults.stringArray(forKey: "pinnedCopies") ?? []).map { Item(text: $0, app: nil, isPinned: true) }
        changeCount = pasteboard.changeCount
        // macOS has no notification for a copy, so every clipboard app polls the counter.
        poller = .common(every: 0.5) { [weak self] in self?.poll() }
    }

    func poll() {
        guard pasteboard.changeCount != changeCount else { return }
        changeCount = pasteboard.changeCount
        guard Self.privateTypes.isDisjoint(with: (pasteboard.types ?? []).map(\.rawValue)),
              let text = pasteboard.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard !items.contains(where: { $0.text == text && $0.isPinned }) else { return }
        let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier, pinned = items.filter(\.isPinned)
        items = pinned + ([Item(text: text, app: app)] + items.filter { !$0.isPinned && $0.text != text }).prefix(Self.limit)
    }

    func togglePin(_ item: Item) {
        guard let place = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[place].isPinned.toggle()
        items = items.filter(\.isPinned) + items.filter { !$0.isPinned }
        defaults.set(items.filter(\.isPinned).map(\.text), forKey: "pinnedCopies")
    }

    func copy(_ item: Item) {
        pasteboard.clearContents()
        pasteboard.setString(item.text, forType: .string)
    }
    func clear() { items.removeAll { !$0.isPinned } }
}

/// One clock for all three: a timer, a pomodoro and a stopwatch.
@MainActor final class TimerStore: ObservableObject {
    enum Mode: String, CaseIterable { case timer = "Timer", pomodoro = "Pomodoro", stopwatch = "Stopwatch" }
    /// A break follows every focus, a long one after the last.
    static let rounds = 4

    @Published var mode = Mode.timer { didSet { (round, isBreak) = (1, false) } }
    @Published var minutes = 25
    /// The pomodoro's, in minutes.
    @Published var focus: Int { didSet { defaults.set(focus, forKey: "focusMinutes") } }
    @Published var rest: Int { didSet { defaults.set(rest, forKey: "breakMinutes") } }
    @Published var longRest: Int { didSet { defaults.set(longRest, forKey: "longBreakMinutes") } }
    /// Seconds left, or passed for the stopwatch.
    @Published private(set) var seconds: TimeInterval = 0
    /// Running or paused.
    @Published private(set) var isActive = false
    @Published private(set) var isRunning = false
    @Published private(set) var round = 1
    @Published private(set) var isBreak = false
    /// While running: when the time is up, or when the stopwatch was at zero.
    private(set) var zero = Date.distantFuture
    var onFinish: () -> Void = {}
    var onFocus: () -> Void = {}

    private var ticker: Timer?
    private var activity: NSObjectProtocol?
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let kept = { (key: String, usual: Int) in min(max(defaults.object(forKey: key) as? Int ?? usual, 1), 120) }
        (focus, rest, longRest) = (kept("focusMinutes", 25), kept("breakMinutes", 5), kept("longBreakMinutes", 15))
    }

    /// All of the time there is, in seconds.
    var total: TimeInterval { 60 * Double(mode == .timer ? minutes : !isBreak ? focus : round == Self.rounds ? longRest : rest) }
    var text: String { clockText(mode == .stopwatch ? seconds.rounded(.down) : isActive ? seconds : total) }

    func start(now: Date = Date()) {
        seconds = mode == .stopwatch ? 0 : total
        isActive = true
        resume(now: now)
    }

    func resume(now: Date = Date()) {
        guard isActive, !isRunning else { return }
        zero = now.addingTimeInterval(mode == .stopwatch ? -seconds : seconds)
        isRunning = true
        ticker = .common(every: 0.25) { [weak self] in self?.tick() }
        // Without this, App Nap can make the timer ring late behind a full-screen app.
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Timer running")
    }

    func pause(now: Date = Date()) {
        guard isRunning else { return }
        seconds = time(at: now)
        halt()
    }

    func cancel() {
        end()
        (round, isBreak) = (1, false)
    }

    /// The next focus waits for its Start, so that it never begins without the user.
    func endBreak() {
        end()
        (round, isBreak) = (round % Self.rounds + 1, false)
    }

    func tick(now: Date = Date()) {
        guard isRunning else { return }
        let time = time(at: now)
        // Once a second is enough for the display, and every change redraws the menu bar item.
        if mode == .stopwatch {
            if time.rounded(.down) != seconds.rounded(.down) { seconds = time }
        } else if time == 0 {
            if mode != .pomodoro { end() } else if isBreak { endBreak() } else {
                end()
                onFocus()
                isBreak = true
                start(now: now)
            }
            onFinish()
        } else if time.rounded(.up) != seconds.rounded(.up) { seconds = time }
    }

    private func time(at now: Date) -> TimeInterval { max(0, mode == .stopwatch ? now.timeIntervalSince(zero) : zero.timeIntervalSince(now)) }

    private func end() {
        halt()
        (isActive, seconds) = (false, 0)
    }

    private func halt() {
        ticker?.invalidate()
        isRunning = false
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }
}

func clockText(_ seconds: TimeInterval) -> String {
    // A web page can claim any length for its song, and Int() of a number too large for it ends the app.
    let s = Int(min(max(seconds, 0), 359_999).rounded(.up))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}

/// Nil when there is no internet, or no such answer.
func fetch<Answer: Decodable>(_: Answer.Type, _ address: String, _ query: [String: String] = [:]) async -> Answer? {
    var parts = URLComponents(string: address)!
    if !query.isEmpty { parts.queryItems = query.map { .init(name: $0, value: $1) } }
    let session = URLSession(configuration: .ephemeral) // no cookies
    defer { session.finishTasksAndInvalidate() }
    guard let url = parts.url, let (data, response) = try? await session.data(for: URLRequest(url: url, timeoutInterval: 15)),
          (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
    return try? JSONDecoder().decode(Answer.self, from: data)
}

extension Timer {
    /// A repeating main-thread timer that keeps firing while a menu or a drag is open.
    @MainActor static func common(every interval: TimeInterval, _ block: @escaping @MainActor () -> Void) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: true) { _ in MainActor.assumeIsolated(block) }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}
