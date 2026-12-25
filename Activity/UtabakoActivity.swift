import ActivityKit
import SwiftUI
import WidgetKit

private let teal = Color(red: 0.2, green: 0.85, blue: 0.78)

@main
struct UtabakoActivityBundle: WidgetBundle {
    var body: some Widget {
        PlaybackActivity()
        NowWidget()
        LyricsWidget()
        BigCoverWidget()
        QueueWidget()
        MixesWidget()
        LockSongWidget()
        LockPlayWidget()
        LockLyricWidget()
    }
}

struct PlaybackActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PlaybackAttributes.self) { context in
            VStack(spacing: 8) {
                HStack(spacing: 12) {
                    IslandCover(data: context.state.cover, size: 56, radius: 14)
                    Lines(state: context.state)
                    Spacer(minLength: 0)
                }
                Controls(isPlaying: context.state.isPlaying)
            }
            .padding(14)
            .activityBackgroundTint(Color(red: 0.05, green: 0.1, blue: 0.18))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    IslandCover(data: context.state.cover, size: 40, radius: 20)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    IslandCover(data: context.state.upNextCover, size: 32, radius: 16)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        Lines(state: context.state)
                        Controls(isPlaying: context.state.isPlaying)
                    }
                }
            } compactLeading: {
                IslandCover(data: context.state.cover, size: 24, radius: 12)
            } compactTrailing: {
                IslandCover(data: context.state.upNextCover, size: 24, radius: 12)
            } minimal: {
                IslandCover(data: context.state.cover, size: 24, radius: 12)
            }
        }
    }
}

private struct IslandCover: View {
    let data: Data?
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        Group {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Rectangle().fill(teal.gradient)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: radius))
    }
}

private struct Lines: View {
    let state: PlaybackAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(state.line.isEmpty ? state.title : state.line).font(.headline)
            Text(state.romaji).font(.caption).foregroundStyle(teal)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

private struct Controls: View {
    let isPlaying: Bool

    var body: some View {
        HStack(spacing: 36) {
            button("backward.fill", "previous")
            button(isPlaying ? "pause.fill" : "play.fill", "toggle")
            button("forward.fill", "next")
        }
    }

    private func button(_ symbol: String, _ action: String) -> some View {
        Button(intent: PlaybackIntent(action)) {
            Image(systemName: symbol).font(.title3).foregroundStyle(.white).frame(width: 44, height: 30)
        }
        .buttonStyle(.plain)
    }
}
