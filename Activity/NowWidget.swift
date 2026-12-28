import SwiftUI
import WidgetKit

struct NowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NowPlaying", provider: NowProvider()) { entry in
            PlayerWidgetView(entry: entry)
        }
        .configurationDisplayName("Player")
        .description("The song in your music box.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

private struct PlayerWidgetView: View {
    let entry: NowEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        WithSong(entry: entry) { now in
            switch family {
            case .systemSmall: small(now)
            case .systemMedium: medium(now)
            default: large(now)
            }
        }
        .containerBackground(for: .widget) { BoxBackground() }
    }

    private func small(_ now: NowSnapshot) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                RingCover(entry: entry, size: 58)
                Names(now: now, size: 13)
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            Transport(entry: entry, side: 36, spacing: 5, wide: true)
        }
        .padding(12)
    }

    private func medium(_ now: NowSnapshot) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 14) {
                RingCover(entry: entry, size: 74)
                Names(now: now, size: 18)
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            Transport(entry: entry, side: 42, spacing: 10, wide: true)
        }
        .padding(13)
    }

    private func large(_ now: NowSnapshot) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                RingCover(entry: entry, size: 92)
                Names(now: now, size: 20)
                Spacer(minLength: 0)
            }
            VStack(spacing: 8) {
                around(-1)
                SungLine(entry: entry, size: 21)
                around(1)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .modifier(GlassPanel(radius: 20))
            Transport(entry: entry, side: 50, spacing: 10, wide: true)
        }
        .padding(18)
    }

    private func around(_ step: Int) -> some View {
        let line = entry.line(step)
        let japanese = line?.line ?? ""
        let text = entry.now?.shows == "romaji" || japanese.isEmpty ? line?.romaji ?? "" : japanese
        return Text(text.isEmpty ? " " : text)
            .font(.system(size: 15, design: .rounded))
            .foregroundStyle(widgetSoft.opacity(0.75))
            .lineLimit(1)
    }
}
