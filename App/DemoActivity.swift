import ActivityKit

enum DemoActivity {
    static func content(_ line: String, _ romaji: String) -> ActivityContent<PlaybackAttributes.ContentState> {
        ActivityContent(state: .init(line: line, romaji: romaji), staleDate: nil)
    }

    static func start(title: String, line: String, romaji: String) throws {
        _ = try Activity.request(attributes: PlaybackAttributes(title: title), content: content(line, romaji))
    }

    static func show(line: String, romaji: String) async {
        for activity in Activity<PlaybackAttributes>.activities {
            await activity.update(content(line, romaji))
        }
    }

    static func stop() async {
        for activity in Activity<PlaybackAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
