import ActivityKit

enum DemoActivity {
    static func content(_ line: String, _ romaji: String, _ next: String) -> ActivityContent<PlaybackAttributes.ContentState> {
        ActivityContent(state: .init(line: line, romaji: romaji, next: next), staleDate: nil)
    }

    static func start(title: String, line: String, romaji: String, next: String) async throws {
        await stop()
        _ = try Activity.request(attributes: PlaybackAttributes(title: title), content: content(line, romaji, next))
    }

    static func show(line: String, romaji: String, next: String) async {
        for activity in Activity<PlaybackAttributes>.activities {
            await activity.update(content(line, romaji, next))
        }
    }

    static func stop() async {
        for activity in Activity<PlaybackAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
