import SwiftUI

struct LyricsView: View {
    let player: SongPlayer
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lyrics") private var shown = "both"
    @AppStorage("lyricsSize") private var scale = 1.0

    private var active: Int? {
        player.song.lines.lastIndex { $0.time == player.current.time }
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 22) {
                        if player.song.lines.isEmpty {
                            Text("No lyrics for this song.").foregroundStyle(Theme.soft)
                        }
                        ForEach(Array(player.song.lines.enumerated()), id: \.offset) { i, lyric in
                            Button {
                                player.seek(to: lyric.time - player.lyricsOffset)
                            } label: {
                                row(lyric, on: i == active)
                            }
                            .buttonStyle(.plain)
                            .id(i)
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity)
                }
                .onAppear {
                    if let active { scroll.scrollTo(active, anchor: .center) }
                }
                .onChange(of: active) { _, now in
                    withAnimation { scroll.scrollTo(now ?? 0, anchor: .center) }
                }
            }
            .background { MusicBoxBackground() }
            .navigationTitle(player.song.title)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    if !player.song.lines.isEmpty {
                        Stepper(value: Binding(get: { player.songOffset }, set: { player.setSongOffset($0) }),
                                in: -10...10, step: 0.1) {
                            Text("This song: " + (player.songOffset == 0 ? "no offset" :
                                String(format: "%.1f s %@", abs(player.songOffset), player.songOffset > 0 ? "earlier" : "later")))
                                .font(.footnote)
                        }
                        .padding(.horizontal, 24)
                    }
                    HStack(spacing: 28) {
                    SquareButton(symbol: "gobackward.10", label: "Back 10 seconds", size: 52) {
                        player.seek(to: player.position - 10)
                    }
                    SquareButton(symbol: player.isPlaying ? "pause.fill" : "play.fill", label: "Play or pause", size: 68, filled: true) {
                        player.toggle()
                    }
                    SquareButton(symbol: "goforward.10", label: "Forward 10 seconds", size: 52) {
                        player.seek(to: min(player.position + 10, max(player.duration - 0.5, 0)))
                    }
                }
                }
                .padding(.vertical, 12)
            }
            .toolbar {
                Button("Done") { dismiss() }
            }
        }
        .fontDesign(.rounded)
    }

    private func row(_ lyric: LyricLine, on: Bool) -> some View {
        VStack(spacing: 4) {
            if shown != "romaji" {
                Text(lyric.line)
                    .font(.system(size: (on ? 28 : 22) * scale, weight: on ? .bold : .medium, design: .rounded))
                    .foregroundStyle(on ? Theme.accent : Theme.dim)
            }
            if shown != "jp" {
                Text(lyric.romaji)
                    .font(.system(size: (shown == "romaji" ? (on ? 26 : 20) : 15) * scale, weight: on ? .semibold : .regular))
                    .foregroundStyle(on ? .white : Theme.dim)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }
}
