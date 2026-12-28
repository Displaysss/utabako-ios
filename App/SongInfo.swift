import AVFoundation

struct LyricLine: Sendable {
    var time: Double
    var line = ""
    var romaji = ""
}

/// Tags changed in the app. They are kept beside the song, which stays untouched.
struct TagEdit: Codable {
    var title = ""
    var artist = ""
    var album = ""
}

struct SongInfo: Sendable {
    var title = "Test song"
    var artist = ""
    var album = ""
    var cover: Data?
    var lines: [LyricLine] = []

    static func read(_ url: URL) async throws -> SongInfo {
        let asset = AVURLAsset(url: url)
        var info = SongInfo()
        for item in try await asset.load(.commonMetadata) {
            switch item.commonKey {
            case .commonKeyTitle: info.title = try await item.load(.stringValue) ?? info.title
            case .commonKeyArtist: info.artist = try await item.load(.stringValue) ?? ""
            case .commonKeyAlbumName: info.album = try await item.load(.stringValue) ?? ""
            case .commonKeyArtwork: info.cover = try await item.load(.dataValue)
            default: break
            }
        }
        var timed = try? String(contentsOf: timingFile(for: url.lastPathComponent), encoding: .utf8)
        if timed == nil {
            timed = try await asset.load(.lyrics)
        }
        info.lines = parse(timed ?? "")
        if let data = try? Data(contentsOf: tagsFile(for: url.lastPathComponent)),
           let edit = try? JSONDecoder().decode(TagEdit.self, from: data) {
            (info.title, info.artist, info.album) = (edit.title, edit.artist, edit.album)
        }
        info.artist = Credit.clean(info.artist)
        if let picked = try? Data(contentsOf: coverFile(for: url.lastPathComponent)) {
            info.cover = picked
        }
        return info
    }

    /// Timing made by tapping is kept beside the song and wins over the file's own.
    static func timingFile(for song: String) -> URL {
        URL.documentsDirectory.appending(path: song + ".lrc")
    }

    static func tagsFile(for song: String) -> URL {
        URL.documentsDirectory.appending(path: song + ".tags.json")
    }

    static func coverFile(for song: String) -> URL {
        URL.documentsDirectory.appending(path: song + ".cover.jpg")
    }

    static func parse(_ text: String) -> [LyricLine] {
        var found: [Double: LyricLine] = [:]
        for row in text.split(whereSeparator: \.isNewline) {
            var rest = row
            var times: [Double] = []
            while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
                let parts = rest[rest.index(after: rest.startIndex)..<close].split(separator: ":")
                guard parts.count == 2, let minutes = Double(parts[0]), let seconds = Double(parts[1]) else { break }
                times.append(minutes * 60 + seconds)
                rest = rest[rest.index(after: close)...]
            }
            let words = rest.trimmingCharacters(in: .whitespaces)
            for time in times {
                var entry = found[time] ?? LyricLine(time: time)
                if words.unicodeScalars.contains(where: { $0.value > 0x2E7F }) {
                    entry.line = words
                } else {
                    entry.romaji = words
                }
                found[time] = entry
            }
        }
        return found.values.sorted { $0.time < $1.time }
    }
}

enum Credit {
    private static let joins = "(?i)\\s*(?:[\\(\\[（【]\\s*)?(?:feat\\.|(?<![a-z])ft\\.|featuring\\b|\\bfeat(?=\\s)|,|、|;|×|\\sx\\s)\\s*"

    static func clean(_ name: String) -> String {
        name.replacingOccurrences(of: "\\s*[-–—]\\s*Topic(?=\\s*(?:$|[,、;]))", with: "",
                                  options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func names(_ credit: String) -> [String] {
        var seen: Set<String> = []
        return clean(credit)
            .replacingOccurrences(of: joins, with: "\n", options: .regularExpression)
            .components(separatedBy: "\n")
            .compactMap { part in
                var name = part.trimmingCharacters(in: .whitespaces)
                for (open, close) in [("(", ")"), ("[", "]"), ("（", "）"), ("【", "】")]
                where name.hasSuffix(close) && !name.contains(open) {
                    name = String(name.dropLast()).trimmingCharacters(in: .whitespaces)
                }
                return !name.isEmpty && seen.insert(SongSearch.fold(name)).inserted ? name : nil
            }
    }
}
