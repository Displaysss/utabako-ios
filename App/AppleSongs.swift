import Foundation

enum AppleSongs {
    private struct Found: Decodable {
        let results: [Item]
    }

    private struct Item: Decodable {
        let trackId: Int?
        let trackName: String?
        let artistName: String?
        let collectionName: String?
        let artworkUrl100: String?
        let trackTimeMillis: Int?
    }

    static func search(_ text: String, artistOnly: Bool = false, limit: Int = 20) async throws -> [PCResult] {
        var parts = URLComponents(string: "https://itunes.apple.com/search")!
        parts.queryItems = [
            URLQueryItem(name: "term", value: text),
            URLQueryItem(name: "country", value: "JP"),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: String(limit))
        ]
        if artistOnly {
            parts.queryItems?.append(URLQueryItem(name: "attribute", value: "artistTerm"))
        }
        let body = try await load(parts.url!)
        return try JSONDecoder().decode(Found.self, from: body).results.compactMap { item in
            guard let id = item.trackId, let title = item.trackName, let artist = item.artistName else { return nil }
            let length = item.trackTimeMillis.map { millis in
                let seconds = millis / 1000
                return "\(seconds / 60):" + (seconds % 60 < 10 ? "0" : "") + "\(seconds % 60)"
            }
            let detail = [item.collectionName, length].compactMap { $0 }.joined(separator: " · ")
            return PCResult(id: "itunes-\(id)", title: title, artist: artist, detail: detail,
                            cover: item.artworkUrl100?.replacingOccurrences(of: "100x100", with: "300x300"))
        }
    }

    static func top() async throws -> [PCResult] {
        let body = try await load(URL(string: "https://itunes.apple.com/jp/rss/topsongs/limit=30/json")!)
        let root = try JSONSerialization.jsonObject(with: body) as? [String: Any]
        let entries = (root?["feed"] as? [String: Any])?["entry"] as? [[String: Any]] ?? []
        return entries.compactMap { entry in
            func label(_ key: String) -> String? {
                (entry[key] as? [String: Any])?["label"] as? String
            }
            let attributes = (entry["id"] as? [String: Any])?["attributes"] as? [String: Any]
            guard let id = attributes?["im:id"] as? String,
                  let title = label("im:name"), let artist = label("im:artist") else { return nil }
            let cover = (entry["im:image"] as? [[String: Any]])?.last?["label"] as? String
            return PCResult(id: "itunes-\(id)", title: title, artist: artist, detail: "", cover: cover)
        }
    }

    static func suggestions(for artists: [String]) async -> [PCResult] {
        var groups: [[PCResult]] = []
        for artist in artists.prefix(4) {
            if let found = try? await search(artist, artistOnly: true, limit: 10) {
                groups.append(found.shuffled())
            }
        }
        var mixed: [PCResult] = []
        for turn in 0..<(groups.map(\.count).max() ?? 0) {
            for group in groups where turn < group.count {
                mixed.append(group[turn])
            }
        }
        return PCResult.unique(mixed)
    }

    private static func load(_ url: URL) async throws -> Data {
        let (body, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 15))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return body
    }
}
