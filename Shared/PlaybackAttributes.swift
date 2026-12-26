import ActivityKit
import AppIntents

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
