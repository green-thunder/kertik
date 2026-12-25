import Foundation

/// `Kertik --status` and `Kertik --player previous|toggle|next`, for other programs such as the ccs Telegram bot.
@MainActor enum Tool {
    /// The exit code, or nil if this is not such a call.
    static func run(_ arguments: [String]) -> Int32? {
        if arguments.first == "--status" {
            let stats = SystemStats()
            stats.update()
            let track = NowPlaying.readOnce()
            usleep(300_000) // Processor use is the difference between two readings.
            stats.update()
            print(status(stats.reading, track))
            return 0
        }
        guard let first = arguments.first, first.hasPrefix("--") else { return nil }
        let commands: [String: NowPlaying.Command] = ["previous": .previous, "toggle": .toggle, "next": .next]
        // An option it does not know must not start a second Kertik.
        guard first == "--player", arguments.count == 2, let command = commands[arguments[1]] else {
            FileHandle.standardError.write(Data("Usage: Kertik --status | --player previous|toggle|next\n".utf8))
            return 2
        }
        return NowPlaying.sendOnce(command) ? 0 : 1
    }

    static func status(_ now: SystemStats.Reading, _ track: Track?) -> String {
        let song: Any = track.flatMap { track in track.title.map { ["title": $0, "artist": track.artist ?? "", "isPlaying": track.isPlaying] } } ?? NSNull()
        let all: [String: Any] = ["cpu": now.cpu, "memory": now.memory, "diskFree": now.diskFree, "track": song]
        return String(decoding: (try? JSONSerialization.data(withJSONObject: all, options: .sortedKeys)) ?? Data(), as: UTF8.self)
    }
}
