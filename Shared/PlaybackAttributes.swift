import ActivityKit

struct PlaybackAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var line: String
        var romaji: String
        var next: String
    }

    var title: String
}
