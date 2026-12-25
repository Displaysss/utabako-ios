import SwiftUI
import WidgetKit

struct NowEntry: TimelineEntry {
    let date: Date
    var reachable = true
    var now: NowSnapshot?
}

struct NowProvider: TimelineProvider {
    func placeholder(in context: Context) -> NowEntry {
        NowEntry(date: .now, now: NowSnapshot(title: "Song title", artist: "Artist"))
    }

    func getSnapshot(in context: Context, completion: @escaping (NowEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : read())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NowEntry>) -> Void) {
        completion(Timeline(entries: [read()], policy: .never))
    }

    private func read() -> NowEntry {
        guard let file = NowSnapshot.file else { return NowEntry(date: .now, reachable: false) }
        let now = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(NowSnapshot.self, from: $0) }
        return NowEntry(date: .now, now: now)
    }
}

struct NowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NowPlaying", provider: NowProvider()) { entry in
            NowView(entry: entry)
                .containerBackground(Color(red: 0.05, green: 0.1, blue: 0.18), for: .widget)
        }
        .configurationDisplayName("Now playing")
        .description("The song in your music box.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private struct NowView: View {
    let entry: NowEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let now = entry.now {
            if family == .systemSmall {
                VStack(alignment: .leading, spacing: 6) {
                    cover(now.cover, size: 70)
                    words(now)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                HStack(spacing: 14) {
                    cover(now.cover, size: 110)
                    words(now)
                    Spacer(minLength: 0)
                }
            }
        } else {
            Text(entry.reachable ? "Play a song in Utabako" : "This widget can't reach the app's data")
                .font(.footnote)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
        }
    }

    private func words(_ now: NowSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(now.title).font(.headline).foregroundStyle(.white).lineLimit(2)
            Text(now.artist).font(.caption).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
            Label(now.isPlaying ? "Playing" : "Paused", systemImage: now.isPlaying ? "play.fill" : "pause.fill")
                .font(.caption2)
                .foregroundStyle(Color(red: 0.2, green: 0.85, blue: 0.78))
        }
    }

    private func cover(_ data: Data?, size: CGFloat) -> some View {
        Group {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Rectangle().fill(Color(red: 0.2, green: 0.85, blue: 0.78).gradient)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 0.25))
    }
}
