import SwiftUI
import WidgetKit

struct NowEntry: TimelineEntry {
    let date: Date
    var reachable = true
    var now: NowSnapshot?

    var playing: Bool {
        guard let now else { return false }
        return now.isPlaying && date < now.end.addingTimeInterval(2)
    }

    var progress: Double {
        guard let now, now.duration > 0 else { return 0 }
        return min(max(now.position(at: date) / now.duration, 0), 1)
    }

    func line(_ step: Int = 0) -> NowSnapshot.Line? {
        guard let now, !now.lines.isEmpty else { return nil }
        let index = (now.lineIndex(at: date) ?? -1) + step
        return now.lines.indices.contains(index) ? now.lines[index] : nil
    }

    var accent: Color {
        let rgb = now?.accent ?? NowSnapshot().accent
        return rgb.count == 3 ? Color(red: rgb[0], green: rgb[1], blue: rgb[2]) : .teal
    }
}

struct NowProvider: TimelineProvider {
    func placeholder(in context: Context) -> NowEntry {
        var sample = NowSnapshot(title: "Song title", artist: "Artist")
        sample.lines = [.init(time: 0, line: "月の音が聞こえる", romaji: "tsuki no oto ga kikoeru")]
        sample.upNext = [.init(title: "Another song"), .init(title: "Third song"), .init(title: "Fourth song")]
        sample.mixes = [.init(name: "On repeat", colors: [0x34D9C8, 0x0A0F1E]), .init(name: "Night mix", colors: [0x4F8CFF, 0x1A1440])]
        return NowEntry(date: .now, now: sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (NowEntry) -> Void) {
        let entry = read()
        completion(context.isPreview && entry.now == nil ? placeholder(in: context) : entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NowEntry>) -> Void) {
        let first = read()
        guard let now = first.now, first.playing, now.duration > 0 else {
            completion(Timeline(entries: [first], policy: .never))
            return
        }
        let start = now.savedAt.addingTimeInterval(-now.position)
        let lines = now.lines.map { start.addingTimeInterval($0.time - 0.3 - now.offset + 0.05) }
        let step = max(now.duration / 30, 3)
        let ring = stride(from: 0, to: now.duration, by: step).map { start.addingTimeInterval($0) }
        let steps = ring.filter { step in lines.allSatisfy { abs($0.timeIntervalSince(step)) >= 0.8 } }
        let dates = [first.date] + (lines + steps).filter { $0 > first.date && $0 < now.end }.sorted()
        let short = dates.count > 120
        var entries = dates.prefix(120).map { NowEntry(date: $0, now: now) }
        if !short {
            entries.append(NowEntry(date: now.end.addingTimeInterval(3), now: now))
        }
        completion(Timeline(entries: entries, policy: short ? .atEnd : .never))
    }

    private func read() -> NowEntry {
        guard let file = NowSnapshot.file else { return NowEntry(date: .now, reachable: false) }
        let now = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(NowSnapshot.self, from: $0) }
        return NowEntry(date: .now, now: now)
    }
}

let widgetInk = Color(red: 8 / 255, green: 21 / 255, blue: 28 / 255)
let widgetSoft = Color(red: 169 / 255, green: 188 / 255, blue: 192 / 255)

func widgetHex(_ value: Int) -> Color {
    Color(red: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
}

struct BoxBackground: View {
    var body: some View {
        LinearGradient(colors: [widgetHex(0x144441), widgetHex(0x0C1A21), widgetHex(0x2A1B40)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct Art: View {
    let data: Data?

    var body: some View {
        if let data, let image = UIImage(data: data) {
            Image(uiImage: image).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill()
        } else {
            LinearGradient(colors: [widgetHex(0x8F7BFF), widgetHex(0xFF78AA), widgetHex(0xFFC266)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

struct CoverFill: View {
    let data: Data?
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        Color.clear
            .overlay {
                if mode == .fullColor {
                    Art(data: data)
                } else {
                    Image(uiImage: shaded()).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill()
                }
            }
            .clipped()
    }

    private func shaded() -> UIImage {
        let size = CGSize(width: 330, height: 330)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let space = CGColorSpaceCreateDeviceRGB()
            if let data, let cover = UIImage(data: data) {
                cover.draw(in: CGRect(origin: .zero, size: size))
            } else {
                let colors = [0x8F7BFF, 0xFF78AA, 0xFFC266].map { UIColor(widgetHex($0)).cgColor }
                if let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil) {
                    context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 330, y: 330), options: [])
                }
            }
            let shade = [UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.8).cgColor]
            if let gradient = CGGradient(colorsSpace: space, colors: shade as CFArray, locations: nil) {
                context.cgContext.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 80), end: CGPoint(x: 0, y: 330),
                                                     options: [.drawsAfterEndLocation])
            }
        }
    }
}

struct CoverPanel: ViewModifier {
    var radius: CGFloat
    @Environment(\.widgetRenderingMode) private var mode

    func body(content: Content) -> some View {
        content.background(mode == .fullColor ? widgetInk.opacity(0.75) : .white.opacity(0.1),
                           in: .rect(cornerRadius: radius))
    }
}

struct Cover: View {
    let data: Data?
    let size: CGFloat

    var body: some View {
        Color.clear
            .overlay { Art(data: data) }
            .frame(width: size, height: size)
            .clipShape(.rect(cornerRadius: size * 0.3))
    }
}

struct RingCover: View {
    let entry: NowEntry
    let size: CGFloat

    var body: some View {
        let ring = AngularGradient(
            stops: [.init(color: entry.accent, location: 0), .init(color: entry.accent, location: entry.progress),
                    .init(color: .white.opacity(0.18), location: entry.progress), .init(color: .white.opacity(0.18), location: 1)],
            center: .center, angle: .degrees(-90))
        RoundedRectangle(cornerRadius: size * 0.29)
            .fill(ring)
            .overlay { Cover(data: entry.now?.cover, size: size - 9) }
            .frame(width: size, height: size)
    }
}

struct ControlButton: View {
    let entry: NowEntry
    let symbol: String
    let action: String
    let label: String
    var width: CGFloat = 44
    var height: CGFloat = 44
    var filled = false
    var wide = false
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        Button(intent: PlaybackIntent(action)) {
            Image(systemName: symbol)
                .font(.system(size: height * 0.36, weight: .semibold))
                .foregroundStyle(filled && mode == .fullColor ? widgetInk : .white)
                .frame(width: wide ? nil : width, height: height)
                .frame(maxWidth: wide ? .infinity : nil)
                .background(filled ? entry.accent.opacity(mode == .fullColor ? 1 : 0.35) : .white.opacity(0.09),
                            in: .rect(cornerRadius: height * 0.34))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct PlayButton: View {
    let entry: NowEntry
    var width: CGFloat = 52
    var height: CGFloat = 44
    var wide = false

    var body: some View {
        ControlButton(entry: entry, symbol: entry.playing ? "pause.fill" : "play.fill", action: "toggle",
                      label: entry.playing ? "Pause" : "Play", width: width, height: height, filled: true, wide: wide)
    }
}

struct Transport: View {
    let entry: NowEntry
    var side: CGFloat = 44
    var spacing: CGFloat = 6
    var wide = false

    var body: some View {
        HStack(spacing: spacing) {
            ControlButton(entry: entry, symbol: "backward.fill", action: "previous", label: "Previous", width: side, height: side, wide: wide)
            PlayButton(entry: entry, width: side + 12, height: side, wide: wide)
            ControlButton(entry: entry, symbol: "forward.fill", action: "next", label: "Next", width: side, height: side, wide: wide)
        }
    }
}

struct SongBar: View {
    let entry: NowEntry

    var body: some View {
        if let now = entry.now, entry.playing, now.duration > 0 {
            ProgressView(timerInterval: now.savedAt.addingTimeInterval(-now.position)...now.end, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
        } else {
            ProgressView(value: entry.progress)
        }
    }
}

struct Names: View {
    let now: NowSnapshot
    var size: CGFloat = 17

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(now.title).font(.system(size: size, weight: .bold, design: .rounded)).foregroundStyle(.white)
            Text(now.artist).font(.system(size: size * 0.75, design: .rounded)).foregroundStyle(widgetSoft)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

struct SungLine: View {
    let entry: NowEntry
    var size: CGFloat = 17
    var rows = 1
    var alignment: HorizontalAlignment = .center

    var body: some View {
        let line = entry.line()
        let shows = entry.now?.shows ?? "both"
        let japanese = line?.line ?? ""
        let romaji = line?.romaji ?? ""
        let main = shows == "romaji" || japanese.isEmpty ? romaji : japanese
        let under = shows == "both" && main != romaji ? romaji : ""
        VStack(alignment: alignment, spacing: 1) {
            Text(main.isEmpty ? "♪" : main)
                .font(.system(size: size, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(rows)
            if !under.isEmpty {
                Text(under)
                    .font(.system(size: max(size * 0.62, 11)))
                    .foregroundStyle(entry.accent)
                    .lineLimit(rows)
            }
        }
        .multilineTextAlignment(alignment == .leading ? .leading : .center)
        .minimumScaleFactor(0.55)
    }
}

struct GlassPanel: ViewModifier {
    var radius: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .background(
                LinearGradient(colors: [.white.opacity(0.14), .white.opacity(0.05)], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: .rect(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).stroke(.white.opacity(0.18), lineWidth: 1) }
    }
}

struct WithSong<Content: View>: View {
    let entry: NowEntry
    @ViewBuilder let content: (NowSnapshot) -> Content

    var body: some View {
        if let now = entry.now {
            content(now)
        } else {
            Text(entry.reachable ? "Play a song in Utabako" : "This widget can't reach the app's data")
                .font(.footnote)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(8)
        }
    }
}
