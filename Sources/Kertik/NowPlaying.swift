import AppKit

struct Track: Decodable, Equatable {
    var title: String?
    var artist: String?
    var album: String?
    var duration: Double?
    var elapsed: Double?
    var timestamp: Double?
    var rate: Double?
    var app: String?
    var art: Data?
    /// Only from players that let others change these.
    var shuffle: Shuffle?, loop: Loop?, liked: Bool?

    /// As MediaRemote counts them.
    enum Shuffle: Int, Decodable { case off = 1, albums, songs }
    enum Loop: Int, Decodable { case off = 1, one, all }

    mutating func take(_ options: (shuffle: Shuffle?, loop: Loop?, liked: Bool?)) { (shuffle, loop, liked) = options }

    var isPlaying: Bool { (rate ?? 0) > 0 }

    /// The system reports a position only when something changes; in between it has to be worked out.
    func position(at date: Date) -> Double {
        let since = isPlaying ? timestamp.map { max(0, date.timeIntervalSince1970 - $0) * (rate ?? 0) } ?? 0 : 0
        return min((elapsed ?? 0) + since, duration ?? .infinity)
    }
}

/// What the Mac is playing, in any app or browser tab, and the controls for it.
@MainActor final class NowPlaying: ObservableObject {
    enum Command: Int { case pause = 1, toggle = 2, next = 4, previous = 5 }
    enum Option: Int { case like = 21, loop = 25, shuffle = 26 }

    @Published private(set) var track: Track?
    @Published private(set) var artwork: NSImage?
    /// Stands in for the artwork while there is none.
    @Published private(set) var playerIcon: NSImage?
    /// True while something plays and for five minutes after a pause: a browser tab can stay paused for days.
    @Published private(set) var showsControls = false { didSet { updateShortcuts() } }
    /// Spotify's page is loading to go on with the last song.
    @Published private(set) var isStarting = false
    /// The keys work only while the controls are shown; the user can switch them off for good.
    @Published var usesShortcuts = !UserDefaults.standard.bool(forKey: "shortcutsOff") {
        didSet {
            UserDefaults.standard.set(!usesShortcuts, forKey: "shortcutsOff")
            updateShortcuts()
        }
    }
    private lazy var shortcuts = PlayerShortcuts { [weak self] in self?.send($0) }
    private var hideControls: DispatchWorkItem?
    private var search: Task<Void, Never>?
    private var input: FileHandle?
    private var buffer = Data()

    private static func helper() -> Process? {
        guard let library = Bundle.main.path(forResource: "nowplaying", ofType: "dylib") else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = ["-e", """
            require DynaLoader;
            my $lib = DynaLoader::dl_load_file($ARGV[0], 0) or die DynaLoader::dl_error();
            DynaLoader::dl_install_xsub('main::run', DynaLoader::dl_find_symbol($lib, 'kertik_now_playing'));
            run();
            """, library]
        return process
    }

    /// For Tool: what is playing at this moment. The helper says so first thing.
    static func readOnce() -> Track? {
        guard let process = helper() else { return nil }
        let output = Pipe(), stdin = Pipe()
        (process.standardOutput, process.standardInput) = (output, stdin)
        guard (try? process.run()) != nil else { return nil }
        DispatchQueue.global().asyncAfter(deadline: .now() + 3) { process.terminate() }
        var line = Data()
        while !line.contains(UInt8(ascii: "\n")) {
            let chunk = output.fileHandleForReading.availableData
            if chunk.isEmpty { break }
            line.append(chunk)
        }
        process.terminate()
        return try? JSONDecoder().decode(Track.self, from: line.prefix { $0 != UInt8(ascii: "\n") })
    }

    static func sendOnce(_ command: Command) -> Bool {
        guard let process = helper() else { return false }
        let stdin = Pipe()
        (process.standardOutput, process.standardInput) = (FileHandle.nullDevice, stdin)
        guard (try? process.run()) != nil, (try? stdin.fileHandleForWriting.write(contentsOf: Data("command \(command.rawValue)\n".utf8))) != nil else { return false }
        usleep(700_000) // The helper ends with its input, and the command takes a moment to leave it.
        try? stdin.fileHandleForWriting.close()
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    // shortcut: private API through a system perl, Apple can close it in any update;
    // then fall back to AppleScript for the Music and Spotify apps.
    func start() {
        guard let process = Self.helper() else { return }
        signal(SIGPIPE, SIG_IGN) // Writing to a helper that has died must not end the app.
        let output = Pipe(), stdin = Pipe(), started = Date()
        process.standardInput = stdin
        process.standardOutput = output
        buffer = Data()
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            if chunk.isEmpty { handle.readabilityHandler = nil }
            DispatchQueue.main.async { self?.receive(chunk) }
        }
        process.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                self?.update(nil)
                // Start again after a crash, but not in a loop when the helper cannot run at all.
                if Date().timeIntervalSince(started) > 10 { self?.start() }
            }
        }
        try? process.run()
        input = stdin.fileHandleForWriting
    }

    func send(_ command: Command) { write("command \(command.rawValue)") }
    /// Turns shuffle on or off, goes on to the next way of repeating, or says that the user likes the song.
    func change(_ option: Option) {
        guard var track else { return }
        // Spotify's page tells macOS nothing about these.
        if track.app == Bundle.main.bundleIdentifier {
            Task {
                await SpotifyWindow.shared.press(option)
                await readOptions()
            }
            return
        }
        switch option {
        case .shuffle: track.shuffle = track.shuffle == .off ? .songs : .off
        case .loop: track.loop = track.loop == .off ? .all : track.loop == .all ? .one : .off
        case .like: track.liked = true
        }
        write("command \(option.rawValue) \(option == .shuffle ? track.shuffle!.rawValue : option == .loop ? track.loop!.rawValue : 0)")
        self.track = track
    }

    /// What Spotify's page says about its song, when it is the player.
    func readOptions() async {
        guard let song = track, song.app == Bundle.main.bundleIdentifier, let new = await SpotifyWindow.shared.options(), track?.title == song.title else { return }
        track?.take(new)
    }

    func seek(to seconds: Double) {
        write("seek \(seconds)")
        // Move the slider at once; the player confirms a moment later.
        track?.elapsed = seconds
        track?.timestamp = Date().timeIntervalSince1970
    }

    static let hasSpotifyApp = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "spotify:")!) != nil

    /// Another player has the notch, perhaps only a video paused an hour ago.
    var isElsewhere: Bool { track.map { ![Bundle.main.bundleIdentifier, "com.spotify.client"].contains($0.app) } ?? false }

    /// Plays the last song without a window, which opens only if the user has to sign in or pick something.
    func startSpotify() {
        guard !isStarting else { return }
        isStarting = true
        Task {
            if isElsewhere, track?.isPlaying == true {
                send(.pause)
                // The command goes to whatever plays when it arrives, which must not be Spotify yet.
                for _ in 0..<10 where track?.isPlaying == true { try? await Task.sleep(for: .seconds(0.1)) }
            }
            if await !SpotifyWindow.shared.play(until: { self.track?.isPlaying == true && !self.isElsewhere }) { SpotifyWindow.shared.show() }
            isStarting = false
        }
    }

    func openSpotify() {
        if Self.hasSpotifyApp { NSWorkspace.shared.open(URL(string: "spotify:")!) } else { SpotifyWindow.shared.show() }
    }

    /// Brings the player to the front, or opens Spotify when nothing is playing.
    func openPlayer() {
        if let app = track?.app, app != Bundle.main.bundleIdentifier, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        } else {
            openSpotify()
        }
    }

    /// In the background: the first look for an app's icon takes a tenth of a second.
    private func loadPlayerIcon() {
        playerIcon = nil
        guard let app = track?.app else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let icon = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app).map { NSWorkspace.shared.icon(forFile: $0.path) }
            DispatchQueue.main.async { [weak self] in
                if self?.track?.app == app { self?.playerIcon = icon }
            }
        }
    }

    private func findCover() {
        search?.cancel()
        guard artwork == nil, let song = track, let title = song.title else { return }
        search = Task {
            // Players often send the cover a moment after the title.
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, artwork == nil else { return }
            let cover = await Cover.find(title: title, artist: song.artist ?? "")
            if !Task.isCancelled, artwork == nil { artwork = cover.flatMap(NSImage.init(data:)) }
        }
    }

    private func updateShortcuts() { shortcuts.isOn = showsControls && usesShortcuts }

    private func write(_ line: String) { try? input?.write(contentsOf: Data((line + "\n").utf8)) }

    private func receive(_ chunk: Data) {
        buffer.append(chunk)
        while let end = buffer.firstIndex(of: UInt8(ascii: "\n")) {
            update(try? JSONDecoder().decode(Track.self, from: buffer[..<end]))
            buffer = Data(buffer[(end + 1)...])
        }
    }

    private func update(_ new: Track?) {
        let new = new?.title == nil ? nil : new
        let otherSong = new?.title != track?.title || new?.artist != track?.artist
        // The same song reported again without its cover keeps the one it has.
        if otherSong || new?.art != nil && new?.art != track?.art { artwork = new?.art.flatMap(NSImage.init(data:)) }
        let wasPlaying = track?.isPlaying == true
        let otherApp = new?.app != track?.app, before = track
        track = new
        if new?.app == Bundle.main.bundleIdentifier, let before, !otherApp { track?.take((before.shuffle, before.loop, otherSong ? nil : before.liked)) }
        if otherApp { loadPlayerIcon() }
        if otherSong { findCover() }
        guard let new else { return showsControls = false }
        if new.isPlaying {
            hideControls?.cancel()
            showsControls = true
        } else if wasPlaying {
            let hide = DispatchWorkItem { [weak self] in self?.showsControls = false }
            hideControls = hide
            DispatchQueue.main.asyncAfter(deadline: .now() + 300, execute: hide)
        }
    }
}
