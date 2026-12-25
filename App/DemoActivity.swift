import ActivityKit

enum DemoActivity {
    static func start(_ state: PlaybackAttributes.ContentState) async throws {
        await stop()
        _ = try Activity.request(attributes: PlaybackAttributes(), content: ActivityContent(state: state, staleDate: nil))
    }

    static func show(_ state: PlaybackAttributes.ContentState) async {
        for activity in Activity<PlaybackAttributes>.activities {
            await activity.update(ActivityContent(state: state, staleDate: nil))
        }
    }

    static func stop() async {
        for activity in Activity<PlaybackAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
