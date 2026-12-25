import AppKit

// Claude Code usage and account switching, taken over from the CCS Usage menu bar app.
// The idea of the gauges is from Claude-Usage-Tracker by Hamed Elfayome (MIT).
// Everything goes through the `ccs` command, which stays the only program that touches the Claude Code login.

struct Limit: Decodable, Identifiable, Equatable {
    let key: String, label: String, pct: Double
    let resets: Double? // epoch seconds
    let group: String? // "session" (the 5-hour window) or "weekly"
    let note: String?

    var id: String { key }
    var isWeekly: Bool { (group ?? (key == "five_hour" ? "session" : "weekly")) != "session" }
    /// "5h", "7d", or what a scoped limit is scoped to: "7d Fable" gives "Fable".
    var short: String {
        let parts = label.split(separator: " ", maxSplits: 1)
        return parts.count == 2 ? String(parts[1]) : label
    }
    var title: String { key == "five_hour" ? "5 hours" : key == "seven_day" ? "Week" : short }

    /// The share of the window's time already gone, 0 to 1.
    func pace(at now: Date = Date()) -> Double? {
        let window: Double = isWeekly ? 7 * 86400 : 5 * 3600
        return resets.map { min(1, max(0, 1 - ($0 - now.timeIntervalSince1970) / window)) }
    }
    func timeLeft(at now: Date = Date()) -> String {
        guard let resets else { return "" }
        let s = Int(max(0, resets - now.timeIntervalSince1970))
        return s >= 86400 ? "\(s / 86400)d \(s % 86400 / 3600)h" : s >= 3600 ? "\(s / 3600)h \(s % 3600 / 60)m" : "\(s / 60)m"
    }
    /// The time it starts again: "22:10", and with the day for the week, "Mon 09:00".
    var clock: String {
        resets.map { Date(timeIntervalSince1970: $0).formatted(isWeekly ? .dateTime.weekday().hour().minute() : .dateTime.hour().minute()) } ?? ""
    }
}

struct Account: Decodable, Identifiable, Equatable {
    struct FreeReset: Decodable, Equatable {
        let seen: Double
        let until: Double?
        let sure: Bool // false once Claude Code's own note ran out without a newer one

        var detail: String {
            func date(_ time: Double, _ style: Date.FormatStyle) -> String { Date(timeIntervalSince1970: time).formatted(style) }
            if let until { return "Free reset, use it by \(date(until, .dateTime.weekday(.wide).hour().minute()))" }
            let day = date(seen, .dateTime.day().month())
            return sure ? "Free reset, seen on \(day)" : "May still have a free reset, last seen on \(day)"
        }
    }
    /// What Claude Code itself showed when ccs last looked there.
    struct Resets: Decodable, Equatable {
        let count: Int? // nil when it holds some, but how many could not be read
        let text: String?, checked: Double
    }
    let n: Int, active: Bool, email: String, plan: String?
    let error: String?
    let limits: [Limit]
    let reset: FreeReset?
    let resets: Resets? // nil when ccs never looked
    var at: [String: Double]? // where auto-switch leaves it: a percent for "five_hour" and one for "seven_day"
    let updated: Double?
    let stale: String? // "numbers from 15:37" when they are old
    let borrowed: Bool? // someone else's account

    /// Not n, which is the place in the order: a row has to stay itself while it moves.
    var id: String { email + " " + (plan ?? "") } // One email can be in two organizations.
    var name: String { String(email.prefix { $0 != "@" }) }
    var holdsReset: Bool { resets.map { $0.count != 0 } ?? (reset != nil) }
    var resetDetail: String {
        guard let resets else { return reset?.detail ?? "Not checked yet" }
        let time = Date(timeIntervalSince1970: resets.checked).formatted(.dateTime.day().month().hour().minute())
        return resets.count == 0 ? "No resets, checked \(time)" : resets.text ?? resets.count.map { $0 == 1 ? "1 reset" : "\($0) resets" } ?? "Holds a reset"
    }
    /// The higher of the two limits that stop all work.
    var worst: Double { limits.filter { $0.key == "five_hour" || $0.key == "seven_day" }.map(\.pct).max() ?? 0 }
}

@MainActor final class ClaudeStore: ObservableObject {
    nonisolated static let python = "/usr/local/bin/python3"
    nonisolated static let script = NSHomeDirectory() + "/.local/bin/ccs"
    /// Without ccs there is no Claude tab.
    static let isInstalled = FileManager.default.fileExists(atPath: script)

    @Published private(set) var accounts: [Account] = []
    @Published private(set) var busy = false
    /// While ccs carries out something the user asked for, not while it only reads.
    @Published private(set) var changing = false
    @Published private(set) var problem: String?
    private var latest = 0
    private var poller: Timer?

    var active: Account? { accounts.first(where: \.active) }

    func start() {
        guard Self.isInstalled else { return }
        run()
        // Also while closed: this keeps the other accounts' numbers and the phone alerts of ccs fresh.
        // Not 60: ccs's other callers tick every minute, and two at once would ask the usage API twice.
        poller = .common(every: 75) { [weak self] in self?.refresh() }
        poller?.tolerance = 10
    }

    func refresh() { if !busy { run() } }
    func use(_ account: Account) { run(["use", "\(account.n)"]) }
    /// Opens Claude Code's own /limit-reset in Terminal, which asks before it uses one.
    func openReset(_ account: Account) { run(["reset", "\(account.n)"]) }
    /// Has ccs look at Claude Code's own list for the account in use, which takes some seconds and uses nothing.
    func checkResets() { run(["resets"], waits: false) }
    func setSwitchPoint(_ account: Account, _ key: String, _ percent: Int) {
        let before = accounts
        if let i = accounts.firstIndex(where: { $0.id == account.id }) { accounts[i].at = (account.at ?? [:]).merging([key: Double(percent)]) { $1 } }
        run(["at", "\(account.n)", key == "five_hour" ? "--5h" : "--7d", "\(percent)"], undo: before)
    }
    /// Puts an account at another place in the order auto-switch follows.
    func move(_ id: Account.ID, to place: Int) {
        guard let from = accounts.firstIndex(where: { $0.id == id }), accounts.indices.contains(place), place != from else { return }
        var order = accounts
        order.insert(order.remove(at: from), at: place)
        let before = accounts
        accounts = order // At once: ccs takes a moment.
        run(["order"] + order.map { "\($0.n)" }, undo: before)
    }

    /// Names without the ending they all share, so that "dev5.team" and "agent14.team" show as "dev5" and "agent14".
    func name(_ account: Account) -> String { Self.shortName(account.name, among: accounts.map(\.name)) }

    nonisolated static func shortName(_ name: String, among names: [String]) -> String {
        guard names.count > 1, var shared = names.first.map({ Substring($0) }) else { return name }
        for n in names { while !n.hasSuffix(shared) { shared = shared.dropFirst() } }
        guard let cut = shared.firstIndex(where: { ".-_".contains($0) }) else { return name }
        let ending = shared[cut...]
        return names.contains { $0.count <= ending.count } ? name : String(name.dropLast(ending.count))
    }

    /// Where even that is too long: the last word, "agent14" of "product-dev-agent14", if it still tells them apart.
    nonisolated static func lastWords(_ names: [String]) -> [String] {
        let words = names.map { $0.split(separator: "-").last.map(String.init) ?? $0 }
        return Set(words).count == names.count ? words : names
    }

    private func run(_ action: [String]? = nil, undo: [Account]? = nil, waits: Bool = true) {
        latest += 1
        let turn = latest
        busy = true
        changing = action != nil && waits
        Task {
            let result = await Task.detached {
                Result {
                    if let action { _ = try Self.ccs(action) }
                    return try JSONDecoder().decode([Account].self, from: Self.ccs(["json"]))
                }
            }.value
            // A read that began before a change would bring back the old order and its numbers.
            guard turn == latest else { return }
            (busy, changing) = (false, false)
            switch result {
            case .success(let list): (accounts, problem) = (list, nil)
            case .failure(let error):
                problem = error.localizedDescription
                if let undo { accounts = undo }
            }
        }
    }

    nonisolated private static func ccs(_ arguments: [String]) throws -> Data {
        let process = Process(), output = Pipe(), errors = Pipe()
        process.executableURL = URL(fileURLWithPath: python)
        process.arguments = [script] + arguments
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        // shortcut: read after stdout, fine while ccs's errors stay under a pipe's 64 KB; read both at once if not
        let said = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let why = said.split(separator: "\n").last.map(String.init) ?? "ccs \(arguments[0]) failed (\(process.terminationStatus))"
            throw NSError(domain: "ccs", code: Int(process.terminationStatus), userInfo: [NSLocalizedDescriptionKey: why])
        }
        return data
    }
}
