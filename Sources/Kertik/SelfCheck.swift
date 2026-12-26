import AppKit

/// `Kertik --self-check`: build.sh runs it on every build, because XCTest needs the full Xcode.
@MainActor func selfCheck() {
    // Uses its own pasteboard and defaults, never the user's.
    let pasteboard = NSPasteboard.withUniqueName()
    defer { pasteboard.releaseGlobally() }
    let suite = "app.kertik.self-check", defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite) // A check that failed has left its own.
    defer { defaults.removePersistentDomain(forName: suite) }
    let clipboard = ClipboardStore(pasteboard: pasteboard, defaults: defaults)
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
    clipboard.togglePin(clipboard.items[3])
    copy("new"); copy("item 56")
    precondition(clipboard.items[0].text == "item 56" && clipboard.items[1].text == "new" && clipboard.items.count == ClipboardStore.limit + 1, "a pinned copy stays first, once")
    clipboard.clear()
    precondition(clipboard.items.map(\.text) == ["item 56"] && ClipboardStore(pasteboard: pasteboard, defaults: defaults).items.map(\.text) == ["item 56"], "and outlives the rest")

    let timer = TimerStore(defaults: defaults), start = Date()
    var rang = 0
    timer.onFinish = { rang += 1 }
    timer.minutes = 5
    timer.start(now: start)
    timer.pause(now: start + 60)
    precondition(timer.seconds == 240 && !timer.isRunning, "pause keeps the time left")
    timer.resume(now: start + 1000)
    timer.tick(now: start + 1239)
    precondition(timer.seconds == 1 && rang == 0, "paused time does not count")
    timer.tick(now: start + 5000)
    timer.tick(now: start + 5001)
    precondition(!timer.isActive && rang == 1, "rings once, even after sleeping past the end")
    timer.mode = .stopwatch
    timer.start(now: start)
    timer.tick(now: start + 61.9)
    precondition(timer.text == "1:01", "a second counts once it is over")
    timer.pause(now: start + 61.9)
    timer.resume(now: start + 100)
    timer.tick(now: start + 101)
    precondition(timer.text == "1:02" && rang == 1, "a stopwatch goes on from where it was, and never rings")
    timer.cancel()
    timer.mode = .pomodoro
    var now = start, lengths: [TimeInterval] = []
    for _ in 0..<TimerStore.rounds {
        timer.start(now: now)
        for _ in 0..<2 {
            lengths.append(timer.total / 60)
            now += timer.total
            timer.tick(now: now)
        }
        precondition(!timer.isActive, "the next focus waits for the user")
    }
    (timer.focus, timer.rest, timer.longRest) = (50, 10, 30)
    let kept = TimerStore(defaults: defaults)
    kept.mode = .pomodoro
    precondition(timer.total == 3000 && kept.total == 3000 && kept.rest == 10 && kept.longRest == 30, "the user's own lengths, also after a restart")
    precondition(lengths == [25, 5, 25, 5, 25, 5, 25, 15] && rang == 9 && timer.round == 1, "\(lengths) \(rang)")
    precondition(clockText(1500) == "25:00" && clockText(0.2) == "0:01" && clockText(3661) == "1:01:01")
    precondition(clockText(1e300) == "99:59:59" && clockText(.infinity) == "99:59:59" && clockText(-5) == "0:00", "no length a page claims can end the app")
    let here = ["https://open.spotify.com/x", "https://accounts.google.com/o"], away = ["https://spotify.com.evil.example/", "http://open.spotify.com/", "https://notspotify.com/", "https://l.facebook.com/l.php", "file:///etc/hosts"]
    precondition(here.allSatisfy { SpotifyWindow.staysHere(URL(string: $0)) } && !away.contains { SpotifyWindow.staysHere(URL(string: $0)) }, "only Spotify and its sign-ins open in its window")

    let todos = TodoStore(defaults: defaults)
    todos.add("  Buy milk "); todos.add("   ")
    todos.items[0].done = true
    precondition(TodoStore(defaults: defaults).items == todos.items && todos.items.map(\.text) == ["Buy milk"], "tasks survive a restart")

    todos.list = "Work"
    todos.add("Report")
    todos.items[1].done = true
    todos.clearDone()
    precondition(todos.items.map(\.text) == ["Buy milk"] && !todos.isShown(todos.items[0]) && TodoStore(defaults: defaults).list == "Work", "each list keeps to itself")
    let old = try! JSONDecoder().decode([Todo].self, from: Data(#"[{"id":"7E1B2D9C-1111-4222-8333-444455556666","text":"From before","done":false}]"#.utf8))
    todos.list = "Personal"
    precondition(todos.isShown(old[0]), "tasks from before there were lists are still there")

    let shelf = ShelfStore(defaults: defaults), real = URL(fileURLWithPath: "/etc/hosts"), gone = URL(fileURLWithPath: "/nope.txt")
    shelf.add([real, gone, real])
    precondition(ShelfStore(defaults: defaults).files == [real, gone], "no duplicates, survives a restart")
    shelf.removeMissing()
    precondition(shelf.files == [real], "deleted files leave the shelf")

    let numbers = ["250", "1 500", "1,500", "1,500.5", "1500,5", "1.5", "0,125", "1,000,000", "1.234,5", ".5", "", "12a", "nan"].map(CurrencyStore.number)
    precondition(numbers == [250, 1500, 1500, 1500.5, 1500.5, 1.5, 0.125, 1_000_000, 1234.5, 0.5, nil, nil, nil], "\(numbers)")
    let currency = CurrencyStore(defaults: defaults)
    currency.take([.init(Ccy: "USD", Nominal: "1", Rate: "12000", Date: "26.12.2026"), .init(Ccy: "JPY", Nominal: "10", Rate: "800", Date: ""), .init(Ccy: "BAD", Nominal: "0", Rate: "5", Date: "")])
    precondition(currency.convert(2, "USD", "UZS") == 24000 && currency.convert(3, "USD", "JPY") == 450 && currency.convert(1, "BAD", "USD") == nil)
    currency.pick("UZS"); currency.pick("JPY")
    precondition(currency.shown == ["JPY", "USD", "EUR", "RUB", "GBP", "KZT", "UZS"] && CurrencyStore(defaults: defaults).shown == currency.shown, "\(currency.shown)")
    precondition(CurrencyStore(defaults: defaults).convert(1, "USD", "UZS") == 12000, "the last rates are there without internet")
    currency.add("KZT"); currency.add("BAD")
    for code in currency.shown { currency.remove(code) }
    precondition(currency.shown == ["KZT", "UZS"] && CurrencyStore(defaults: defaults).shown == currency.shown, "one card always stays, and few are kept as well as many")
    currency.add("CNY")
    precondition(currency.shown == ["KZT", "UZS", "CNY"])
    precondition(CurrencyStore.flag("UZS") == "🇺🇿" && WeatherStore.cityOfTimeZone("America/New_York") == "New York")
    let boston = WeatherStore.City(name: "Boston", latitude: 0, longitude: 0, timezone: nil, country_code: "US")
    precondition(WeatherStore.degrees(-5.3, in: nil) == "-5°" && WeatherStore.degrees(-0.2, in: nil) == "0°" && WeatherStore.degrees(-5.3, in: boston) == "22°" && WeatherStore.look(3, isDay: true).words == "Cloudy")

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

    let sums = ["2+3×4", "(2 + 3) * 4", "200+10%", "200-10%", "50%", "200*10%", "-2^2", "2^-1", "1,500 / 3", "7 ÷ 0", "2+", "", "(1", "1)", "2 3", "0.1+0.2"].map(Calculation.value)
    precondition(sums[0...8].elementsEqual([14, 20, 220, 180, 0.5, 20, -4, 0.5, 500]) && sums[9...13].allSatisfy { $0 == nil }, "\(sums)")
    precondition(["7", "*", "/", "-", "\r", "\u{3}", "\u{1B}", "a", "", "12"].map(Calculation.key) == ["7", "×", "÷", "−", "=", "=", "C", nil, nil, nil])
    precondition(Calculation.format(sums[15]!) == "0.3" && Calculation.format(1234567.5) == "1,234,567.5" && Calculation.value(String(repeating: "(", count: 5000)) == nil)

    // From the tables of islom.uz for Tashkent.
    let official: [(Double, String)] = [(1_769_904_000, "6:13 7:35 12:37 15:57 17:42 19:00"), (1_780_272_000, "3:10 4:52 12:21 17:33 19:53 21:32"), (1_790_812_800, "5:01 6:20 12:13 16:19 18:08 19:23")]
    for (day, times) in official {
        let midnight = Date(timeIntervalSince1970: day), ours = PrayerMethod.all[0].times(midnight, latitude: 41.2995, longitude: 69.2401, isHanafi: true)!
        for (our, their) in zip(ours, times.split(separator: " ")) {
            let parts: [Double] = their.split(separator: ":").compactMap { Double($0) }
            let seconds: Double = (parts[0] - 5) * 3600 + parts[1] * 60
            precondition(abs(our.timeIntervalSince(midnight) - seconds) <= 60, "\(times), but \(ours)")
        }
    }
    let june = Date(timeIntervalSince1970: 1_781_913_600), league = PrayerMethod.all[1], london = league.times(june, latitude: 51.5, longitude: -0.13, isHanafi: false)!
    precondition(zip(london, london.dropFirst()).allSatisfy { $0 < $1 } && league.times(june, latitude: 69.6, longitude: 18.9, isHanafi: false) == nil, "light nights have a Fajr and an Isha too, the midnight sun has neither")
    precondition(PrayerStore.left(june + 5041, from: june) == "1:25" && PrayerStore.left(june, from: june) == "0:00")

    let zone = { TimeZone(secondsFromGMT: $0 * 3600)! }, evening = Date(timeIntervalSince1970: 20 * 3600)
    precondition(WorldStore.distance(from: zone(0), to: zone(5), at: evening) == "+5h, Fri" && WorldStore.distance(from: zone(5), to: zone(-3), at: evening) == "−8h, Thu")
    precondition(WorldStore.distance(from: zone(0), to: TimeZone(secondsFromGMT: 19800)!, at: epoch) == "+5h 30m" && WorldStore.distance(from: zone(3), to: zone(3), at: epoch) == "Same time")
    precondition([0, 5, -3].map { WorldStore.quarter(zone($0), at: evening + 1800) } == [82, 6, 70] && WorldStore.quarter(zone(-5), at: epoch) == 76, "also before 1970 there")
    precondition([31, 32, 87, 88].map(WorldStore.isAwake) == [false, true, true, false] && SkyColors.quarters.count == 96 && SkyColors.quarters[0] == .night)
    let drawn: [[String]] = Utility.allCases.map(\.art) + Activity.allCases.map(\.art)
    precondition(drawn.allSatisfy { art in art.count == 14 && art.allSatisfy { $0.count == 14 } }, "ragged pictures")
    precondition(ColorFormat.allCases.map { $0.text("FF8000") } == ["#FF8000", "rgb(255, 128, 0)", "hsl(30, 100%, 50%)"] && ColorFormat.hsl.text("808080") == "hsl(0, 0%, 50%)" && ColorFormat.hsl.text("FF0001") == "hsl(0, 100%, 50%)")
    let countdown = CountdownStore(defaults: defaults), noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
    precondition(CountdownStore.days(to: noon.addingTimeInterval(86400), from: noon.addingTimeInterval(11 * 3600)) == 1 && CountdownStore.days(to: noon.addingTimeInterval(-3 * 86400), from: noon) == -3)
    countdown.add("Trip", noon); countdown.add(" ", noon)
    precondition(countdown.events.map(\.name) == ["Trip", "New Year"] && CountdownStore(defaults: defaults).events == countdown.events, "the soonest first, the nameless not at all")
    precondition(countdown.next(after: noon)!.days == 0 && countdown.next(after: noon.addingTimeInterval(86400))!.event.name == "New Year", "what is over is not next")

    var weeks = Calendar(identifier: .gregorian)
    let newYear = weeks.date(from: DateComponents(year: 2027, month: 1, day: 20))!, leap = weeks.date(from: DateComponents(year: 2028, month: 2, day: 29))!
    weeks.firstWeekday = 1
    precondition(MonthGrid(newYear, weeks).blanks == 5 && MonthGrid(newYear, weeks).count == 31 && MonthGrid(leap, weeks).count == 29)
    weeks.firstWeekday = 2
    precondition(MonthGrid(newYear, weeks).blanks == 4 && MonthGrid(leap, weeks).blanks == 1, "weeks that start on Monday")
    let found = [(0, 3), (0, 4), (4, 6), (5, 0), (1, 7)].map { MonthGrid(newYear, weeks).day(row: $0.0, column: $0.1, weeks).map { weeks.component(.day, from: $0) } }
    precondition(found == [nil, 1, 31, nil, nil], "\(found)")

    let screenTime = ScreenTimeStore(defaults: defaults)
    screenTime.count("a", at: noon.addingTimeInterval(-9 * 86400))
    for _ in 0..<6 { screenTime.count("a", at: noon) }
    screenTime.count("com.apple.loginwindow", at: noon)
    screenTime.save()
    precondition(screenTime.days.count == 1 && screenTime.total(noon) == 60 && ScreenTimeStore(defaults: defaults).total(noon) == 60, "a week is kept, and the lock screen does not count")
    let paired = Data(#"{"SPBluetoothDataType":[{"device_connected":[{"Buds":{"device_batteryLevelLeft":"64%","device_batteryLevelRight":"81%"}},{"Mouse":{"device_batteryLevelMain":"20 %"}},{"TV":{}}]}]}"#.utf8)
    precondition(MachineDetails.devices(in: paired).map(\.percent) == [64, 20] && MachineDetails.devices(in: Data()).isEmpty)
    precondition(MachineDetails.read().swap != nil)

    var life = CubStore.Life()
    life = CubStore.later(life, at: life.seen.addingTimeInterval(5 * 3600))
    precondition(life.food == 60 && life.mood == 57.5 && life.energy == 100 && CubStore.later(life, at: life.seen.addingTimeInterval(9e6)).food == 5, "hungry in a day, and never worse than that")
    let cub = CubStore(defaults: defaults)
    for _ in 0..<9 { cub.feed() }
    precondition(cub.life.food == 100 && cub.life.treats == 6 && CubStore(defaults: defaults).life == cub.life, "a full cub eats no treats")

    var tiles = MergeGame([2, 2, 2, 2, 4, 0, 4, 8, 2, 4, 8, 16])
    tiles.move(.left)
    precondition([0, 1, 4, 5].map { tiles.tiles[$0]?.value } == [4, 4, 8, 8], "a tile joins once a move")
    precondition(tiles.score == 16 && tiles.tiles.compactMap { $0 }.count == 9, "and one more comes")
    let stuck = MergeGame([2, 4, 2, 4, 4, 2, 4, 2, 2, 4, 2, 4, 4, 2, 4, 2])
    var same = stuck
    same.move(.up)
    precondition(stuck.isOver && same.tiles == stuck.tiles)

    var blocks = BlocksGame()
    for _ in 0..<1000 where !blocks.isOver {
        blocks.move([-9, -1, 0, 1, 2].randomElement()!); blocks.turn(); blocks.drop()
        precondition(blocks.isOver || BlocksGame.cells(of: blocks.piece).allSatisfy { 0..<BlocksGame.columns ~= $0.x && 0..<BlocksGame.rows ~= $0.y } && blocks.cells.count == 200)
    }
    precondition(blocks.isOver && blocks.score > 0, "thoughtless stacking reaches the top")
    // The lowest row lacks only what the long piece, which comes in lying flat, will fill.
    var row = [Int](repeating: 0, count: 200)
    for x in [0, 1, 2, 7, 8, 9] { row[190 + x] = 1 }
    row[180] = 2
    var tidy = BlocksGame(cells: row, kind: 0)
    tidy.drop()
    precondition(tidy.lines == 1 && tidy.score == 118 && tidy.cells.firstIndex { $0 > 0 } == 190 && tidy.cells[190] == 2 && tidy.cells.reduce(0, +) == 2, "a full row goes, and what was above comes down: \(tidy.score)")

    var field = MinesGame()
    field.dig(0)
    precondition(field.mines.count == MinesGame.count && field.open.contains(0) && field.number(0) == 0 && !field.isOver, "the first is always safe")
    var small = MinesGame(mines: [0])
    small.flag(0); small.dig(0)
    precondition(!small.isOver && small.flags == [0], "a flag protects")
    small.dig(1)
    precondition(small.open == [1] && small.number(1) == 1)
    small.dig(1)
    precondition(small.isWon, "a number with its flags opens the rest")
    var lost = MinesGame(mines: [0])
    lost.dig(0)
    precondition(lost.hit == 0 && lost.isOver && !lost.isWon && MinesGame.around(0).sorted() == [1, 20, 21])

    var typing = TypingTest(words: ["one", "two"] + Array(repeating: "abcdefgh", count: 12))
    for letter in "one twx" { typing.type(letter, at: start) }
    precondition(typing.pace(at: start + 12) == 6 && typing.place.line == 0, "six right letters in 12 seconds: \(typing.pace(at: start + 12))")
    typing.erase(at: start + 1); typing.type("o", at: start + 1); typing.type("x", at: start + 31)
    precondition(typing.typed.count == 7 && typing.pace(at: start + 99) == 3 && typing.left(at: start + 31) == 0, "nothing counts once the time is up")
    precondition(typing.lines.count > 1 && typing.lines.allSatisfy { $0.count <= TypingTest.width + 1 })

    var darts = DartsGame(now: start)
    precondition(darts.swing(at: start) == -1)
    darts.stop(at: start + 0.25 / 0.55); darts.stop(at: darts.since + 0.25 / 0.55); darts.stop(at: darts.since + 0.35 / 0.825)
    precondition(darts.score == 50 && darts.thrown.count == 1, "stopped in the middle and in the green: \(darts.thrown)")
    for _ in 0..<12 { darts.stop(at: darts.since) }
    precondition(darts.isOver && darts.score == 50, "the corners are off the board")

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
    var lazy = FishGame(width: 320), most = 0
    // Luck may drop an icicle on whoever only looks at the fish, but not twenty times.
    for _ in 0..<20 where most == 0 {
        var fisher = FishGame(width: 320)
        for _ in 0..<60 * 20 where !fisher.isOver {
            if let fish = fisher.falling.first(where: \.isFish) { fisher.aim(at: fish.x) }
            fisher.step(1 / 60)
            precondition(fisher.falling.count < 20, "nothing piles up")
        }
        most = fisher.score
    }
    for _ in 0..<60 * 5 {
        lazy.aim(at: -99)
        lazy.step(1 / 60)
    }
    precondition(most > 0 && lazy.cub.x >= 14, "fish can be caught, and the cub stays inside")

    let calm = BreathPattern.all[0], sleep = BreathPattern.all[2]
    precondition(calm.at(0).step.title == "Breathe in" && calm.at(5).step.title == "Breathe out" && calm.at(9).left == 1 && calm.at(10).breaths == 1)
    precondition(sleep.at(4).step.title == "Hold" && sleep.at(4).left == 7 && sleep.at(11).left == 8 && sleep.at(18).left == 1 && sleep.at(19).step.isWide)

    checkPetArt()
    print("self-check passed")
}
