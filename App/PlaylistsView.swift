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
                .onMove(perform: query.isEmpty ? { store.move(from: $0, to: $1) } : nil)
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
    @State private var adding = false
    @State private var ordering = false
    @State private var renaming = false
    @State private var newName = ""
    @State private var loaded = false

    private var list: Playlist? {
        store.lists.first { $0.id == id }
    }

    private var songs: [Track] {
        let known = Dictionary(player.library.map { ($0.id.lastPathComponent, $0) }) { first, _ in first }
        return (list?.songs ?? []).compactMap { known[$0] }
    }

    var body: some View {
        CollectionList(key: id.uuidString, songs: songs, loaded: loaded, play: { urls in
            Task { await player.play(queue: urls) }
        }, remove: { track in
            store.toggle(track.id.lastPathComponent, in: id)
        })
        .navigationTitle(list?.name ?? "Playlist")
        .toolbar {
            Button("Add songs", systemImage: "plus") { adding = true }
            Menu("More", systemImage: "ellipsis") {
                Button("Rename", systemImage: "pencil") {
                    newName = list?.name ?? ""
                    renaming = true
                }
                Button("Reorder songs", systemImage: "arrow.up.arrow.down") { ordering = true }
                    .disabled(songs.count < 2)
            }
        }
        .alert("Rename playlist", isPresented: $renaming) {
            TextField("Name", text: $newName)
            Button("Save") { store.rename(id, to: newName) }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $ordering) {
            NavigationStack {
                List {
                    ForEach(songs) { track in
                        TrackRow(track: track)
                    }
                    .onMove { from, to in
                        var names = songs.map(\.id.lastPathComponent)
                        names.move(fromOffsets: from, toOffset: to)
                        store.reorder(names, in: id)
                    }
                }
                .environment(\.editMode, .constant(.active))
                .navigationTitle("Reorder songs")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    Button("Done") { ordering = false }
                }
            }
        }
        .sheet(isPresented: $adding) {
            NavigationStack {
                List(player.library) { track in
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
                .navigationTitle("Add songs")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    Button("Done") { adding = false }
                }
            }
        }
        .task {
            _ = await player.tracks()
            loaded = true
        }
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
