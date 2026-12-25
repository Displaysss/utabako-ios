import SwiftUI

struct MusicBoxView: View {
    let player: SongPlayer
    let addSongs: () -> Void
    @State private var side: CGFloat = 264
    @State private var styling = false
    @AppStorage("mvLoop") private var showClip = true
    @Environment(\.scenePhase) private var scene
    @AppStorage("lyrics") private var shown = "both"

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Text("Music box").font(.system(size: 32, weight: .bold, design: .rounded))
                Spacer()
                SquareButton(symbol: "gearshape", label: "Settings") { styling = true }
            }
            if let video = player.video, showClip {
                MVLoop(url: video, playing: player.isPlaying && scene == .active)
                    .id(video)
                    .frame(height: side)
                    .clipShape(.rect(cornerRadius: 28))
            } else {
                Sleeve(data: player.song.cover, progress: player.duration > 0 ? player.position / player.duration : 0, size: side)
                    .gesture(DragGesture(minimumDistance: 10).onChanged { seek(to: $0.location) })
            }
            HStack {
                VStack(alignment: .leading) {
                    Text(player.song.title).font(.system(size: 24, weight: .bold, design: .rounded)).lineLimit(1)
                    Text(player.song.artist.isEmpty ? player.message : player.song.artist).foregroundStyle(Theme.soft).lineLimit(1)
                }
                Spacer()
                SquareButton(symbol: player.isFavorite ? "heart.fill" : "heart", label: "Favourite", size: 48) {
                    player.toggleFavorite()
                }
            }
            if player.video != nil && showClip {
                seekBar
            }
            karaoke
            HStack(spacing: 28) {
                SquareButton(symbol: "backward.fill", label: "Previous", size: 56) { Task { await player.skip(-1) } }
                SquareButton(symbol: player.isPlaying ? "pause.fill" : "play.fill", label: "Play or pause", size: 76, filled: true) {
                    player.toggle()
                }
                SquareButton(symbol: "forward.fill", label: "Next", size: 56) { Task { await player.skip(1) } }
            }
            Spacer(minLength: 0)
        }
        .sheet(isPresented: $styling) { SettingsView(player: player) }
        // The design is 350 points wide inside its margins, with a 264 point cover.
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { side = $0 * 264 / 350 }
    }

    /// Dragging around the ring seeks, clockwise from the top.
    private func seek(to point: CGPoint) {
        let turn = atan2(point.x - side / 2, side / 2 - point.y) / (2 * .pi)
        player.seek(to: (turn < 0 ? turn + 1 : turn) * player.duration)
    }

    /// The clip hides the cover ring, so it gets a bar to seek with.
    private var seekBar: some View {
        let done = player.duration > 0 ? player.position / player.duration : 0
        return GeometryReader { area in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.14))
                Capsule().fill(Theme.accent).frame(width: area.size.width * done)
            }
            .frame(height: 6)
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                player.seek(to: drag.location.x / area.size.width * player.duration)
            })
        }
        .frame(height: 28)
        .accessibilityElement()
        .accessibilityLabel("Position")
        .accessibilityValue("\(Int(done * 100)) percent")
        .accessibilityAdjustableAction { direction in
            player.seek(to: player.position + (direction == .increment ? 10 : -10))
        }
    }

    private var karaoke: some View {
        let lines = player.song.lines
        let index = lines.lastIndex { $0.time == player.current.time }
        let before = index.flatMap { $0 > 0 ? lines[$0 - 1] : nil }
        let after = index.flatMap { $0 + 1 < lines.count ? lines[$0 + 1] : nil } ?? (index == nil ? lines.first : nil)
        return VStack(spacing: 6) {
            row(before, active: false)
            row(player.current, active: true)
            row(after, active: false)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassEffect(in: .rect(cornerRadius: 18))
    }

    private func row(_ lyric: LyricLine?, active: Bool) -> some View {
        VStack(spacing: 0) {
            if shown != "romaji" {
                Text(lyric?.line ?? " ")
                    .font(.system(size: active ? 19 : 15, weight: active ? .bold : .regular, design: .rounded))
                    .foregroundStyle(active ? Theme.accent : Theme.dim)
            }
            if shown != "jp" {
                Text(lyric?.romaji ?? " ")
                    .font(.system(size: shown == "romaji" && active ? 19 : 12, weight: active ? .bold : .regular))
                    .foregroundStyle(active ? (shown == "romaji" ? Theme.accent : .white) : Theme.dim)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}
