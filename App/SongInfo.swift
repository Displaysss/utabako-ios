import AVFoundation

struct LyricLine: Sendable {
    var time: Double
    var line = ""
    var romaji = ""
}

struct SongInfo: Sendable {
    var title = "Test song"
    var artist = ""
    var cover: Data?
    var lines: [LyricLine] = []

    static func read(_ url: URL) async throws -> SongInfo {
        let asset = AVURLAsset(url: url)
        var info = SongInfo()
        for item in try await asset.load(.commonMetadata) {
            switch item.commonKey {
            case .commonKeyTitle: info.title = try await item.load(.stringValue) ?? info.title
            case .commonKeyArtist: info.artist = try await item.load(.stringValue) ?? ""
            case .commonKeyArtwork: info.cover = try await item.load(.dataValue)
            default: break
            }
        }
        info.lines = parse(try await asset.load(.lyrics) ?? "")
        return info
    }

    private static func parse(_ text: String) -> [LyricLine] {
        var found: [Double: LyricLine] = [:]
        for row in text.split(whereSeparator: \.isNewline) {
            guard row.hasPrefix("["), let close = row.firstIndex(of: "]") else { continue }
            let parts = row[row.index(after: row.startIndex)..<close].split(separator: ":")
            guard parts.count == 2, let minutes = Double(parts[0]), let seconds = Double(parts[1]) else { continue }
            let time = minutes * 60 + seconds
            let words = row[row.index(after: close)...].trimmingCharacters(in: .whitespaces)
            var entry = found[time] ?? LyricLine(time: time)
            if words.unicodeScalars.contains(where: { $0.value > 0x2E7F }) {
                entry.line = words
            } else {
                entry.romaji = words
            }
            found[time] = entry
        }
        return found.values.sorted { $0.time < $1.time }
    }
}
