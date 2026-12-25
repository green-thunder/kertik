import AppKit

/// `Kertik --self-check`: build.sh runs it on every build, because XCTest needs the full Xcode.
@MainActor func selfCheck() {
    // Uses its own pasteboard and defaults, never the user's.
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    let clipboard = ClipboardStore(pasteboard: pasteboard)
    func copy(_ text: String, type: String? = nil) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        if let type { pasteboard.setString("", forType: .init(type)) }
        clipboard.poll()
    }
    copy("one"); copy("two"); copy("one")
    precondition(clipboard.items.map(\.text) == ["one", "two"], "a repeated copy moves to the top")
    copy("secret", type: "org.nspasteboard.ConcealedType"); copy("  \n")
    precondition(clipboard.items.count == 2, "passwords and blanks are not kept")
    for i in 0..<60 { copy("item \(i)") }
    precondition(clipboard.items.count == ClipboardStore.limit && clipboard.items[0].text == "item 59", "old copies drop off")

    let timer = TimerStore(), start = Date()
    var rang = 0
    timer.onFinish = { rang += 1 }
    timer.minutes = 5
    timer.start(now: start)
    timer.pause(now: start + 60)
    precondition(timer.remaining == 240 && !timer.isRunning, "pause keeps the time left")
    timer.resume(now: start + 1000)
    timer.tick(now: start + 1239)
    precondition(timer.remaining == 1 && rang == 0, "paused time does not count")
    timer.tick(now: start + 5000)
    timer.tick(now: start + 5001)
    precondition(timer.remaining == 0 && rang == 1, "rings once, even after sleeping past the end")
    precondition(clockText(1500) == "25:00" && clockText(0.2) == "0:01" && clockText(3661) == "1:01:01")
    precondition(clockText(1e300) == "99:59:59" && clockText(.infinity) == "99:59:59" && clockText(-5) == "0:00", "no length a page claims can end the app")
    let here = ["https://open.spotify.com/x", "https://accounts.google.com/o"], away = ["https://spotify.com.evil.example/", "http://open.spotify.com/", "https://notspotify.com/", "https://l.facebook.com/l.php", "file:///etc/hosts"]
    precondition(here.allSatisfy { SpotifyWindow.staysHere(URL(string: $0)) } && !away.contains { SpotifyWindow.staysHere(URL(string: $0)) }, "only Spotify and its sign-ins open in its window")

    let suite = "app.kertik.self-check", defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let todos = TodoStore(defaults: defaults)
    todos.add("  Buy milk "); todos.add("   ")
    todos.items[0].done = true
    precondition(TodoStore(defaults: defaults).items == todos.items && todos.items.map(\.text) == ["Buy milk"], "tasks survive a restart")

    let shelf = ShelfStore(defaults: defaults), real = URL(fileURLWithPath: "/etc/hosts"), gone = URL(fileURLWithPath: "/nope.txt")
    shelf.add([real, gone, real])
    precondition(ShelfStore(defaults: defaults).files == [real, gone], "no duplicates, survives a restart")
    shelf.removeMissing()
    precondition(shelf.files == [real], "deleted files leave the shelf")

    var track = try! JSONDecoder().decode(Track.self, from: Data(#"{"title":"A","elapsed":65,"timestamp":1000,"rate":1,"duration":200,"art":"AAE="}"#.utf8))
    precondition(track.position(at: Date(timeIntervalSince1970: 1010)) == 75 && track.art == Data([0, 1]), "position moves on while playing")
    precondition(track.position(at: Date(timeIntervalSince1970: 9999)) == 200, "never past the end")
    track.rate = 0
    precondition(track.position(at: Date(timeIntervalSince1970: 1010)) == 65, "stands still when paused")

    func cover(_ title: String, _ artist: String) -> String? {
        Cover.pick([.init(trackName: "Bad Guy", artistName: "The Interrupters", artworkUrl100: "cover band"),
                    .init(trackName: "bad guy", artistName: "Billie Eilish", artworkUrl100: "right")], title: title, artist: artist)?.artworkUrl100
    }
    precondition(cover("Bad Guy", "Billie Eilish") == "right" && cover("Billie Eilish - bad guy (Official Music Video)", "BillieEilishVEVO") == "right")
    precondition(cover("Bad Guy", "Someone Else") == nil && cover("Good Guy", "Billie Eilish") == nil, "rather no cover than a wrong one")

    let accounts = try! JSONDecoder().decode([Account].self, from: Data(#"""
        [{"n":1,"active":true,"email":"dev5.team@example.com","limits":[{"key":"five_hour","label":"5h","pct":8,"resets":9000},
          {"key":"seven_day","label":"7d","pct":43.6,"resets":604800},{"key":"seven_day_fable","label":"7d Fable","pct":99}]}]
        """#.utf8))
    let limits = accounts[0].limits, epoch = Date(timeIntervalSince1970: 0)
    precondition(limits.map(\.title) == ["5 hours", "Week", "Fable"] && accounts[0].worst == 43.6, "a model's own limit does not count as the worst")
    precondition(limits[0].pace(at: epoch) == 0.5 && limits[1].pace(at: epoch) == 0 && limits[2].pace(at: epoch) == nil)
    precondition(limits[0].timeLeft(at: epoch) == "2h 30m" && limits[1].timeLeft(at: epoch) == "7d 0h")
    precondition(ClaudeStore.shortName("dev5.team", among: ["dev5.team", "agent14.team"]) == "dev5")
    precondition(ClaudeStore.shortName("anna", among: ["anna", "bob"]) == "anna")
    precondition(ClaudeStore.lastWords(["n.kamol", "dev-agent14", "dev5"]) == ["n.kamol", "agent14", "dev5"])
    let song = Track(title: "Song \"1\"", artist: nil, rate: 1)
    precondition(Tool.status(.init(cpu: 14, memory: 78, disk: 40, diskFree: 263), song)
        == #"{"cpu":14,"diskFree":263,"memory":78,"track":{"artist":"","isPlaying":true,"title":"Song \"1\""}}"#, "the ccs bot reads this")
    precondition(Tool.status(.init(), nil).contains(#""track":null"#))
    precondition(Tool.run(["--player", "stop"]) == 2 && Tool.run(["--other"]) == 2 && Tool.run(["-shortcutsOff", "YES"]) == nil && Tool.run([]) == nil)
    precondition(ClaudeStore.lastWords(["a-dev", "b-dev"]) == ["a-dev", "b-dev"], "two accounts never look the same")

    func clock(_ key: String) -> String { try! JSONDecoder().decode(Limit.self, from: Data(#"{"key":"\#(key)","label":"","pct":0,"resets":1798423200}"#.utf8)).clock }
    precondition(clock("seven_day").count > clock("five_hour").count && clock("seven_day").contains(clock("five_hour")), "the week's reset has its day too")
    func reset(_ json: String) -> String { try! JSONDecoder().decode(Account.FreeReset.self, from: Data(json.utf8)).detail }
    precondition(reset(#"{"seen":0,"until":90000,"sure":true}"#).contains("use it by") && reset(#"{"seen":0,"sure":true}"#).hasPrefix("Free reset, seen")
        && reset(#"{"seen":0,"until":null,"sure":false}"#).hasPrefix("May still"), "says how certain a reset is")
    func resets(_ json: String) -> Account { try! JSONDecoder().decode(Account.self, from: Data(#"{"n":1,"active":true,"email":"a@example.com","limits":[]\#(json)}"#.utf8)) }
    let none = resets(#","resets":{"count":0,"text":null,"checked":0}"#), two = resets(#","resets":{"count":2,"checked":0}"#), some = resets(#","resets":{"count":null,"checked":0}"#)
    precondition(!none.holdsReset && none.resetDetail.hasPrefix("No resets, checked") && two.holdsReset && two.resetDetail == "2 resets")
    precondition(some.holdsReset && some.resetDetail == "Holds a reset" && !resets("").holdsReset && resets("").resetDetail == "Not checked yet")

    let stats = SystemStats()
    stats.update(); usleep(50_000); stats.update()
    precondition((1...100).contains(stats.reading.memory) && (0...100).contains(stats.reading.cpu) && stats.reading.diskFree > 0, "\(stats.reading)")
    let places = [(0, 95), (3, -61), (1, 19), (0, -500), (2, 500)].map { AutoSwitchEditor.place(from: $0.0, distance: $0.1, count: 4) }
    precondition(places == [2, 1, 1, 0, 3], "a dragged row lands on the nearest place, inside the list: \(places)")

    let keys = PlayerShortcuts { _ in }
    keys.isOn = true
    precondition(keys.isOn, "macOS gave none of the keys")
    keys.isOn = false
    precondition(!keys.isOn)
    let model = NotchModel(), widths = ItemView.squeezes.map { ItemView.width(model, squeeze: $0) }
    precondition(ItemView.command(at: 45, model) == nil, "no music, no buttons: a click opens the notch")
    precondition(widths == widths.sorted(by: >) && widths.last! < widths[0], "each step makes the item shorter: \(widths)")
    precondition(widths.allSatisfy { $0.truncatingRemainder(dividingBy: 2) == 0 }, "exactly in the middle: \(widths)")
    // On a 1680 point screen, with the icons from 1129 on.
    let fits = { NotchController.fits(300, middle: 840, right: $0, limit: $1) }
    precondition(fits(1129, -.infinity) && fits(1129, 600) && !fits(1129, 700) && !fits(980, -.infinity), "in the middle, unless menus or icons are there")
    precondition(NotchController.fits(300, middle: nil, right: 1129, limit: 800) && !NotchController.fits(300, middle: nil, right: 1129, limit: 830))

    precondition(Quack.gain(0) == 0.5 && abs(Quack.gain(-20) - 0.05) < 0.001 && Quack.gain(30) == 1, "quieter when the Mac is louder, never beyond full")

    var idle = RunGame(width: 320), runner = idle
    for _ in 0..<60 * 60 {
        idle.step(1 / 60)
        // Jumps a moment before each pine, as a player would.
        if runner.height == 0, runner.pines.contains(where: { (0...0.3).contains(($0.x - RunGame.cubX) / runner.speed) }) { runner.press() }
        runner.step(1 / 60)
    }
    precondition(idle.isOver && !runner.isOver && runner.score > idle.score, "a minute of running can be won, and not by doing nothing: \(idle.score) \(runner.score)")
    var fisher = FishGame(width: 320), lazy = fisher
    for _ in 0..<60 * 20 where !fisher.isOver {
        if let fish = fisher.falling.first(where: \.isFish) { fisher.aim(at: fish.x) }
        fisher.step(1 / 60)
        lazy.aim(at: -99)
        lazy.step(1 / 60)
    }
    precondition(fisher.score > 0 && lazy.cub.x >= 14 && fisher.falling.count < 20, "fish can be caught, the cub stays inside, and nothing piles up")

    let calm = BreathPattern.all[0], sleep = BreathPattern.all[2]
    precondition(calm.at(0).step.title == "Breathe in" && calm.at(5).step.title == "Breathe out" && calm.at(9).left == 1 && calm.at(10).breaths == 1)
    precondition(sleep.at(4).step.title == "Hold" && sleep.at(4).left == 7 && sleep.at(11).left == 8 && sleep.at(18).left == 1 && sleep.at(19).step.isWide)

    checkPetArt()
    print("self-check passed")
}
