import Foundation

struct NowSnapshot: Codable, Sendable {
    struct Line: Codable, Sendable {
        var time = 0.0
        var line = ""
        var romaji = ""
    }

    struct Song: Codable, Sendable {
        var title = ""
        var artist = ""
        var cover: Data?
    }

    struct Mix: Codable, Sendable {
        var name = ""
        var colors: [Int] = []
    }

    var title = ""
    var artist = ""
    var isPlaying = false
    var cover: Data?
    var position = 0.0
    var duration = 0.0
    var savedAt = Date()
    var offset = 0.0
    var shows = "both"
    var accent = [0.204, 0.851, 0.784]
    var lines: [Line] = []
    var upNext: [Song] = []
    var mixes: [Mix] = []

    var end: Date { savedAt.addingTimeInterval(max(duration - position, 0)) }

    func position(at date: Date) -> Double {
        guard isPlaying else { return position }
        return min(max(position + date.timeIntervalSince(savedAt), 0), duration)
    }

    func lineIndex(at date: Date) -> Int? {
        let now = position(at: date) + 0.3 + offset
        return lines.lastIndex { $0.time <= now }
    }

    static var file: URL? {
        let manager = FileManager.default
        return groups
            .lazy
            .compactMap { manager.containerURL(forSecurityApplicationGroupIdentifier: $0) }
            .first?
            .appending(path: "now.json")
    }

    private static var groups: [String] {
        let base = "group.com.displaysss.utabako"
        var bundles = [Bundle.main]
        if Bundle.main.bundleURL.pathExtension == "appex",
           let app = Bundle(url: Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()) {
            bundles.append(app)
        }
        var found: [String] = []
        for bundle in bundles {
            found += bundle.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
            found += provisioned(in: bundle)
        }
        return found.filter { $0.hasPrefix(base) } + [base]
    }

    private static func provisioned(in bundle: Bundle) -> [String] {
        guard let url = bundle.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8)),
              start.lowerBound < end.upperBound,
              let plist = try? PropertyListSerialization.propertyList(
                  from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any]
        else { return [] }
        return entitlements["com.apple.security.application-groups"] as? [String] ?? []
    }
}
