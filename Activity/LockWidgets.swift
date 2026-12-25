import SwiftUI
import WidgetKit

@MainActor
private func lockWidget<Content: View>(
    _ kind: String, _ name: String, _ family: WidgetFamily,
    @ViewBuilder content: @escaping @MainActor (NowEntry) -> Content
) -> some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: NowProvider()) { entry in
        content(entry)
            .containerBackground(.clear, for: .widget)
    }
    .configurationDisplayName(name)
    .description("Utabako on your Lock Screen.")
    .supportedFamilies([family])
}

struct LockSongWidget: Widget {
    var body: some WidgetConfiguration {
        lockWidget("LockSong", "Song", .accessoryRectangular) { entry in
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.now?.title ?? "Utabako").font(.headline).widgetAccentable()
                Text(entry.now?.artist ?? "Play a song").font(.caption)
                SongBar(entry: entry)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct LockPlayWidget: Widget {
    var body: some WidgetConfiguration {
        lockWidget("LockPlay", "Play", .accessoryCircular) { entry in
            ZStack {
                SongBar(entry: entry).progressViewStyle(.circular)
                Button(intent: PlaybackIntent("toggle")) {
                    Image(systemName: entry.playing ? "pause.fill" : "play.fill")
                        .font(.title3)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(entry.playing ? "Pause" : "Play")
            }
        }
    }
}

struct LockLyricWidget: Widget {
    var body: some WidgetConfiguration {
        lockWidget("LockLyric", "Lyric line", .accessoryRectangular) { entry in
            let line = entry.line()
            let japanese = line?.line ?? ""
            let romaji = line?.romaji ?? ""
            let shows = entry.now?.shows ?? "both"
            let main = shows == "romaji" || japanese.isEmpty ? romaji : japanese
            VStack(alignment: .leading, spacing: 2) {
                Text(main.isEmpty ? entry.now?.title ?? "Utabako" : main)
                    .font(.headline)
                    .widgetAccentable()
                if shows == "both" && main != romaji && !romaji.isEmpty {
                    Text(romaji).font(.caption)
                }
            }
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
