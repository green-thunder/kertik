import Foundation

/// Finds a cover for a song whose player gives none, as Firefox does. Asks Apple's public iTunes search, which gets
/// the names of the song and the artist and nothing else.
enum Cover {
    struct Found: Decodable {
        let trackName: String?, artistName: String?, artworkUrl100: String?
    }
    private struct Answer: Decodable { let results: [Found] }

    static func find(title: String, artist: String) async -> Data? {
        var search = URLComponents(string: "https://itunes.apple.com/search")!
        // A video's title says who sings; its artist is only the channel.
        let song = plain(title).joined(separator: " "), singer = title.contains(" - ") ? "" : plain(artist).prefix(4).joined(separator: " ")
        search.queryItems = [.init(name: "term", value: "\(song) \(singer)"), .init(name: "entity", value: "song"), .init(name: "limit", value: "10")]
        let session = URLSession(configuration: .ephemeral) // no cookies
        defer { session.finishTasksAndInvalidate() }
        guard let url = search.url, let (data, _) = try? await session.data(from: url),
              let answer = try? JSONDecoder().decode(Answer.self, from: data),
              let small = pick(answer.results, title: title, artist: artist)?.artworkUrl100,
              let large = URL(string: small.replacingOccurrences(of: "100x100", with: "400x400")), large.scheme == "https",
              let (picture, _) = try? await session.data(from: large)
        else { return nil }
        return picture
    }

    /// Rather no cover than a wrong one: the name of the song and a word of the artist have to match.
    static func pick(_ found: [Found], title: String, artist: String) -> Found? {
        let words = Set(plain(title)), all = words.union(plain(artist))
        return found.first {
            let name = Set(plain($0.trackName ?? ""))
            return !name.isEmpty && name.isSubset(of: words) && !all.subtracting(name).isDisjoint(with: plain($0.artistName ?? ""))
        }
    }

    /// Lowercase words without accents, or what is in brackets: "(Official Video)", "[feat. …]".
    private static func plain(_ text: String) -> [String] {
        text.replacingOccurrences(of: #"\(.*?\)|\[.*?\]"#, with: " ", options: .regularExpression)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
    }
}
