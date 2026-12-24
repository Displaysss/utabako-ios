import ActivityKit
import SwiftUI
import WidgetKit

private let teal = Color(red: 0.2, green: 0.85, blue: 0.78)

@main
struct UtabakoActivityBundle: WidgetBundle {
    var body: some Widget {
        PlaybackActivity()
    }
}

struct PlaybackActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PlaybackAttributes.self) { context in
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 16).fill(teal.gradient).frame(width: 64, height: 64)
                Lines(title: context.attributes.title, state: context.state)
                Spacer()
            }
            .padding(16)
            .activityBackgroundTint(Color(red: 0.05, green: 0.1, blue: 0.18))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Circle().fill(teal.gradient).frame(width: 36, height: 36)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Circle().fill(.pink.gradient).frame(width: 36, height: 36)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Lines(title: nil, state: context.state)
                }
            } compactLeading: {
                Circle().fill(teal.gradient).frame(width: 24, height: 24)
            } compactTrailing: {
                Circle().fill(.pink.gradient).frame(width: 24, height: 24)
            } minimal: {
                Circle().fill(teal.gradient).frame(width: 24, height: 24)
            }
        }
    }
}

private struct Lines: View {
    let title: String?
    let state: PlaybackAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let title {
                Text(title).font(.caption).foregroundStyle(.secondary)
            }
            Text(state.line).font(.headline)
            Text(state.romaji).font(.subheadline).foregroundStyle(teal)
            Text(state.next).font(.subheadline).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}
