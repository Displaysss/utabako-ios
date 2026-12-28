import SwiftUI

struct LibrarySongs: View {
    let player: SongPlayer
    let query: String
    let open: (SongFilter) -> Void
    @AppStorage("songSort") private var sort = "title"
    @State private var songs: [Track] = []
    @State private var top: [Track] = []
    @State private var loaded = false
    @State private var selecting = false
    @State private var selected: Set<URL> = []
    @State private var doomed: Set<URL> = []

    private var shown: [Track] {
        let found = query.isEmpty ? songs : songs.filter { $0.matches(query) }
        switch sort {
        case "artist": return found.sorted { $0.artist.localizedStandardCompare($1.artist) == .orderedAscending }
        case "recent": return found.sorted { $0.added > $1.added }
        default: return found
        }
    }

    var body: some View {
        LazyVStack(spacing: 6) {
            HStack(spacing: 8) {
                chip("♥ Favourites", .pink) { open(.favourites) }
                chip("Recently added", Theme.accent) { open(.recent) }
                Spacer()
            }
            if query.isEmpty {
            heading("Top 10")
            if top.isEmpty {
                note("Play some songs and your favourites show up here.")
            } else {
                slider
            }
            }
            HStack {
                heading("All songs")
                if selecting && !selected.isEmpty {
                    Button("Delete \(selected.count)", role: .destructive) { doomed = selected }
                }
                Picker("Sort", selection: $sort) {
                    Text("Title").tag("title")
                    Text("Artist").tag("artist")
                    Text("Recently added").tag("recent")
                }
                .tint(Theme.soft)
                Button(selecting ? "Done" : "Select") {
                    selecting.toggle()
                    selected = []
                }
                .disabled(songs.isEmpty)
            }
            if !songs.isEmpty && shown.isEmpty {
                note("No matches.")
            }
            if songs.isEmpty {
                if loaded {
                    note("No songs yet.")
                } else {
                    ProgressView()
                }
            }
            ForEach(shown) { track in
                Button {
                    if selecting {
                        selected.formSymmetricDifference([track.id])
                    } else {
                        play(track, in: shown)
                    }
                } label: {
                    HStack {
                        if selecting {
                            Image(systemName: selected.contains(track.id) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(Theme.accent)
                        }
                        Sleeve(data: track.art, progress: 0, size: 38)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(track.title).font(.system(size: 14, weight: .semibold, design: .rounded)).lineLimit(1)
                            Text(track.artist).font(.caption2).foregroundStyle(Theme.soft).lineLimit(1)
                        }
                    }
                    .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.white.opacity(track.id.lastPathComponent == player.fileName ? 0.2 : 0.08),
                                    in: .rect(cornerRadius: 14))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .queueMenu(player, track.id) { doomed = [track.id] }
                .accessibilityAddTraits(selected.contains(track.id) ? .isSelected : [])
            }
        }
        .confirmationDialog(doomed.count == 1 ? "Delete this song?" : "Delete \(doomed.count) songs?",
                            isPresented: Binding(get: { !doomed.isEmpty }, set: { if !$0 { doomed = [] } }),
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                let urls = doomed
                selecting = false
                selected = []
                Task { await player.delete(all: urls) }
            }
        } message: {
            Text("This removes the file from your iPhone. You can't undo it.")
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
                            Sleeve(data: track.art, progress: 0, size: 84)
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
                        .frame(width: 84, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .queueMenu(player, track.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.viewAligned)
        .scrollIndicators(.hidden)
        .frame(height: 122)
    }

    private func chip(_ title: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(color.opacity(0.22), in: .rect(cornerRadius: 12))
            .buttonStyle(.plain)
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
