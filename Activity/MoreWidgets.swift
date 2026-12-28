import SwiftUI
import WidgetKit

@MainActor
private func homeWidget<Content: View>(
    _ kind: String, _ name: String, _ about: String, _ family: WidgetFamily,
    @ViewBuilder content: @escaping @MainActor (NowEntry, NowSnapshot) -> Content
) -> some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: NowProvider()) { entry in
        WithSong(entry: entry) { content(entry, $0) }
            .containerBackground(for: .widget) { BoxBackground() }
    }
    .configurationDisplayName(name)
    .description(about)
    .supportedFamilies([family])
    .contentMarginsDisabled()
}

struct LyricsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Lyrics", provider: NowProvider()) { entry in
            LyricsWidgetView(entry: entry)
                .containerBackground(for: .widget) { BoxBackground() }
        }
        .configurationDisplayName("Lyrics")
        .description("Sing along from the Home Screen.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

private struct LyricsWidgetView: View {
    let entry: NowEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        WithSong(entry: entry) { now in
            if family == .systemMedium {
                medium(now)
            } else {
                large(now)
            }
        }
    }

    private func medium(_ now: NowSnapshot) -> some View {
        HStack(spacing: 12) {
            VStack(spacing: 8) {
                Cover(data: now.cover, size: 78)
                PlayButton(entry: entry, width: 78)
            }
            VStack(alignment: .leading, spacing: 7) {
                Text("\(Text(now.title).bold()) \(Text("· " + now.artist).foregroundStyle(widgetSoft))")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                SungLine(entry: entry, size: 17)
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .modifier(GlassPanel())
                HStack(spacing: 6) {
                    ControlButton(entry: entry, symbol: "backward.fill", action: "previous", label: "Previous", width: 36, height: 36)
                    if let next = now.upNext.first {
                        Button(intent: PlaybackIntent("jump:1")) {
                            HStack(spacing: 8) {
                                Cover(data: next.cover, size: 24)
                                Text(next.title).lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .frame(height: 36)
                            .background(.white.opacity(0.07), in: .rect(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Spacer(minLength: 0)
                    }
                    ControlButton(entry: entry, symbol: "forward.fill", action: "next", label: "Next", width: 36, height: 36)
                }
            }
        }
        .padding(13)
    }

    private func large(_ now: NowSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Cover(data: now.cover, size: 36)
                Names(now: now, size: 14)
            }
            Spacer(minLength: 8)
            around(-1)
            Spacer(minLength: 8)
            SungLine(entry: entry, size: 30, rows: 2, alignment: .leading)
            Spacer(minLength: 8)
            around(1)
            Spacer(minLength: 8)
            Transport(entry: entry, side: 48, spacing: 10, wide: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(20)
    }

    private func around(_ step: Int) -> some View {
        let line = entry.line(step)
        let japanese = line?.line ?? ""
        let text = entry.now?.shows == "romaji" || japanese.isEmpty ? line?.romaji ?? "" : japanese
        return Text(text.isEmpty ? " " : text)
            .font(.system(size: 19, design: .rounded))
            .foregroundStyle(widgetSoft.opacity(0.75))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

struct BigCoverWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BigCover", provider: NowProvider()) { entry in
            WithSong(entry: entry) { now in
                VStack {
                    Spacer(minLength: 0)
                    VStack(alignment: .leading, spacing: 9) {
                        Names(now: now, size: 19)
                        SongBar(entry: entry).tint(entry.accent)
                        Transport(entry: entry, side: 46, spacing: 16)
                            .frame(maxWidth: .infinity)
                    }
                    .padding(14)
                    .modifier(CoverPanel(radius: 20))
                }
                .padding(13)
                .background { CoverFill(data: now.cover) }
            }
            .containerBackground(for: .widget) { BoxBackground() }
        }
        .configurationDisplayName("Big cover")
        .description("The cover, with controls over it.")
        .supportedFamilies([.systemLarge])
        .contentMarginsDisabled()
    }
}

struct QueueWidget: Widget {
    var body: some WidgetConfiguration {
        homeWidget("Queue", "Up next", "This song and the next three.", .systemLarge) { entry, now in
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 14) {
                    Cover(data: now.cover, size: 64)
                    Names(now: now, size: 18)
                    Spacer(minLength: 0)
                }
                Transport(entry: entry, side: 42, spacing: 10, wide: true)
                Text("Up next")
                    .font(.system(size: 13, design: .rounded))
                    .foregroundStyle(widgetSoft)
                    .padding(.top, 4)
                ForEach(Array(now.upNext.enumerated()), id: \.offset) { place, song in
                    Button(intent: PlaybackIntent("jump:\(place + 1)")) {
                        HStack(spacing: 12) {
                            Cover(data: song.cover, size: 36)
                            Text(song.title).font(.system(size: 14, design: .rounded)).foregroundStyle(.white).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 8)
                        .frame(maxHeight: .infinity)
                        .background(.white.opacity(0.07), in: .rect(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                    .frame(maxHeight: 64)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
        }
    }
}

struct MixesWidget: Widget {
    var body: some WidgetConfiguration {
        homeWidget("Mixes", "Mixes", "Start a Discover mix.", .systemLarge) { entry, now in
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    Cover(data: now.cover, size: 60)
                    Names(now: now)
                    Spacer(minLength: 0)
                }
                Transport(entry: entry, side: 42, spacing: 10, wide: true)
                VStack(spacing: 10) {
                    ForEach([0, 2], id: \.self) { start in
                        HStack(spacing: 10) {
                            tile(now.mixes, start)
                            tile(now.mixes, start + 1)
                        }
                    }
                }
            }
            .padding(16)
        }
    }
}

@MainActor @ViewBuilder
private func tile(_ mixes: [NowSnapshot.Mix], _ index: Int) -> some View {
    if mixes.indices.contains(index) {
        let mix = mixes[index]
        Button(intent: PlaybackIntent("mix:" + mix.name)) {
            Text(mix.name)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .background(
                    LinearGradient(colors: mix.colors.map(widgetHex), startPoint: .topLeading, endPoint: .bottomTrailing)
                        .opacity(0.85),
                    in: .rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
    } else {
        Color.clear
    }
}
