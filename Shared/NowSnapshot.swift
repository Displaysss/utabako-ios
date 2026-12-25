import Foundation

/// What the app tells the widget, kept in the folder the two share.
struct NowSnapshot: Codable, Equatable, Sendable {
    var title = ""
    var artist = ""
    var isPlaying = false
    var cover: Data?

    /// Nil when sideloading left the app and the widget without a shared folder.
    static var file: URL? {
        let manager = FileManager.default
        return groups
            .lazy
            .compactMap { manager.containerURL(forSecurityApplicationGroupIdentifier: $0) }
            .first?
            .appending(path: "now.json")
    }

    /// SideStore renames the group when it signs, so the new name has to be looked up.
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
