import SwiftUI

struct PlaylistsView: View {
    let player: SongPlayer
    @State private var store = PlaylistStore.shared
    @State private var query = ""
    @State private var naming = false
    @State private var name = ""
    @State private var tracks: [Track] = []

    private var shown: [Playlist] {
        query.isEmpty ? store.lists : store.lists.filter { $0.name.localizedStandardContains(query) }
    }

    var body: some View {
        NavigationStack {
            List {
                if let problem = store.problem {
                    Text(problem).foregroundStyle(.orange)
                }
                ForEach(shown) { list in
                    NavigationLink(value: list.id) {
                        HStack(spacing: 12) {
                            CoverArt(key: list.id.uuidString,
                                     tracks: list.songs.compactMap { name in tracks.first { $0.id.lastPathComponent == name } })
                                .frame(width: 50, height: 50)
                                .clipShape(.rect(cornerRadius: 14))
                            VStack(alignment: .leading) {
                                Text(list.name).fontWeight(.semibold)
                                Text("\(list.songs.count) songs").font(.footnote).foregroundStyle(Theme.soft)
                            }
                        }
                    }
                    .listRowBackground(Color.white.opacity(0.1))
                    .swipeActions {
                        Button("Delete", role: .destructive) { store.delete(list.id) }
                    }
                }
            }
            .listRowSpacing(10)
            .task { tracks = await player.tracks() }
            .scrollContentBackground(.hidden)
            .background { MusicBoxBackground() }
            .navigationTitle("Playlists")
            .searchable(text: $query, prompt: "Search your playlists")
            .toolbar {
                Button("New playlist", systemImage: "plus") {
                    name = ""
                    naming = true
                }
            }
            .alert("New playlist", isPresented: $naming) {
                TextField("Name", text: $name)
                Button("Create") { store.create(name) }
                Button("Cancel", role: .cancel) {}
            }
            .navigationDestination(for: UUID.self) { id in
                PlaylistDetail(player: player, id: id)
            }
        }
        .fontDesign(.rounded)
    }
}

struct PlaylistDetail: View {
    let player: SongPlayer
    let id: UUID
    @State private var store = PlaylistStore.shared
    @State private var tracks: [Track] = []
    @State private var query = ""
    @State private var adding = false

    private var list: Playlist? {
        store.lists.first { $0.id == id }
    }

    private var songs: [Track] {
        let names = list?.songs ?? []
        return names.compactMap { name in tracks.first { $0.id.lastPathComponent == name } }
    }

    var body: some View {
        List {
            CoverHeader(key: id.uuidString, tracks: songs)
                .listRowBackground(Color.clear)
            HStack(spacing: 16) {
                Button("Play", systemImage: "play.fill") { play(songs.map(\.id)) }
                    .buttonStyle(.glassProminent).tint(Theme.accent)
                Button("Shuffle", systemImage: "shuffle") { play(songs.map(\.id).shuffled()) }
                    .buttonStyle(.glass)
            }
            .frame(maxWidth: .infinity)
            .listRowBackground(Color.clear)
            ForEach(songs.filter { query.isEmpty || $0.title.localizedStandardContains(query) }) { track in
                Button {
                    let all = songs.map(\.id)
                    let start = all.firstIndex(of: track.id) ?? 0
                    play(Array(all[start...] + all[..<start]))
                } label: {
                    TrackRow(track: track)
                }
                .listRowBackground(Color.white.opacity(0.1))
                .swipeActions {
                    Button("Remove", role: .destructive) { store.toggle(track.id.lastPathComponent, in: id) }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background { MusicBoxBackground() }
        .navigationTitle(list?.name ?? "Playlist")
        .searchable(text: $query, prompt: "Search this playlist")
        .toolbar {
            Button("Add songs", systemImage: "plus") { adding = true }
        }
        .sheet(isPresented: $adding) {
            List(tracks) { track in
                Button {
                    store.toggle(track.id.lastPathComponent, in: id)
                } label: {
                    HStack {
                        TrackRow(track: track)
                        Spacer()
                        if list?.songs.contains(track.id.lastPathComponent) == true {
                            Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                        }
                    }
                }
            }
        }
        .task { tracks = await player.tracks() }
    }

    private func play(_ urls: [URL]) {
        Task { await player.play(queue: urls) }
    }
}

struct TrackRow: View {
    let track: Track

    var body: some View {
        HStack(spacing: 12) {
            Sleeve(data: track.art, progress: 0, size: 52)
            VStack(alignment: .leading) {
                Text(track.title).lineLimit(1)
                Text(track.artist).font(.caption).foregroundStyle(Theme.soft).lineLimit(1)
            }
        }
        .foregroundStyle(.white)
    }
}
