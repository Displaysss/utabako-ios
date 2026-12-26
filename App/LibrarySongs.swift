import SwiftUI

struct LibrarySongs: View {
    let player: SongPlayer
    @State private var songs: [Track] = []
    @State private var top: [Track] = []
    @State private var loaded = false

    var body: some View {
        LazyVStack(spacing: 12) {
            heading("Top 10")
            if top.isEmpty {
                note("Play some songs and your favourites show up here.")
            } else {
                slider
            }
            heading("All songs")
            if songs.isEmpty {
                if loaded {
                    note("No songs yet.")
                } else {
                    ProgressView()
                }
            }
            ForEach(songs) { track in
                Button {
                    play(track, in: songs)
                } label: {
                    TrackRow(track: track)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(.white.opacity(track.id.lastPathComponent == player.fileName ? 0.2 : 0.08),
                                    in: .rect(cornerRadius: 18))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .task {
            await player.tracks()
            arrange()
            loaded = true
        }
        .onChange(of: player.library.map(\.id)) { arrange() }
        .onChange(of: player.fileName) { arrange() }
    }

    private var slider: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 14) {
                ForEach(Array(top.enumerated()), id: \.element.id) { place, track in
                    Button {
                        play(track, in: top)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Sleeve(data: track.art, progress: 0, size: 132)
                                .overlay(alignment: .topLeading) {
                                    Text("\(place + 1)")
                                        .font(.system(size: 15, weight: .bold, design: .rounded))
                                        .frame(width: 30, height: 30)
                                        .background(Theme.ink.opacity(0.85), in: .circle)
                                        .padding(9)
                                }
                            Text(track.title).font(.system(size: 14, weight: .semibold, design: .rounded)).lineLimit(1)
                            Text(track.artist).font(.caption).foregroundStyle(Theme.soft).lineLimit(1)
                        }
                        .foregroundStyle(.white)
                        .frame(width: 132, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
        .frame(height: 180)
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 20, weight: .bold, design: .rounded))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Theme.soft)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func arrange() {
        let plays = Dictionary(grouping: PlayHistory.all, by: \.song).mapValues(\.count)
        songs = player.library.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        top = Array(songs
            .filter { plays[$0.id.lastPathComponent] != nil }
            .sorted { plays[$0.id.lastPathComponent, default: 0] > plays[$1.id.lastPathComponent, default: 0] }
            .prefix(10))
    }

    private func play(_ track: Track, in list: [Track]) {
        let all = list.map(\.id)
        let start = all.firstIndex(of: track.id) ?? 0
        Task { await player.play(queue: Array(all[start...] + all[..<start])) }
    }
}
