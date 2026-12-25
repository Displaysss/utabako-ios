import ActivityKit
import AppIntents

struct PlaybackAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title = ""
        var line = ""
        var romaji = ""
        var next = ""
        var isPlaying = false
        var cover: Data?
        var upNextCover: Data?
    }
}

@MainActor
enum PlaybackRemote {
    static var handler: (@MainActor (String) async -> Void)?
}

struct PlaybackIntent: LiveActivityIntent, AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Control playback"

    @Parameter(title: "Action") var action: String

    init() {}

    init(_ action: String) {
        self.action = action
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await PlaybackRemote.handler?(action)
        return .result()
    }
}
