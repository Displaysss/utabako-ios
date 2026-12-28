import SwiftUI

struct Track: Identifiable {
    let id: URL
    let title: String
    let artist: String
    let art: Data?
    let added: Date
    var search = ""
    var album = ""
}

enum SongFilter: String, Identifiable {
    case all = "All songs"
    case favourites = "Favourites"
    case recent = "Recently added"

    var id: String { rawValue }
}

enum LibraryTab: String, CaseIterable {
    case songs = "Songs", albums = "Albums", artists = "Artists", playlists = "Playlists"
}

enum LibrarySheet: Identifiable {
    case album(String), artist(String), playlist(UUID), playlists

    var id: String { "\(self)" }
}

struct LibraryView: View {
    let player: SongPlayer
    @Binding var list: SongFilter?
    let addSongs: () -> Void
    @State private var tab = LibraryTab.songs
    @State private var query = ""
    @State private var sheet: LibrarySheet?
    @State private var store = PlaylistStore.shared
    @AppStorage("albumSort") private var albumSort = "recent"

    private var found: [Track] {
        query.isEmpty ? player.library : player.library.filter { $0.matches(query) }
    }

    private var albums: [(name: String, songs: [Track])] {
        Dictionary(grouping: found.filter { !$0.album.isEmpty }, by: \.album)
            .map { (name: $0.key, songs: $0.value) }
            .sorted { a, b in
                if albumSort == "recent" {
                    return (a.songs.map(\.added).max() ?? .distantPast) > (b.songs.map(\.added).max() ?? .distantPast)
                }
                return a.name.localizedStandardCompare(b.name) == .orderedAscending
            }
    }

    private var artists: [(name: String, songs: [Track])] {
        var groups: [String: (name: String, songs: [Track])] = [:]
        for track in found {
            let names = Credit.names(track.artist)
            for name in names.isEmpty ? ["Unknown artist"] : names {
                groups[SongSearch.fold(name), default: (name, [])].songs.append(track)
            }
        }
        return groups.values
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Library").font(.system(size: 32, weight: .bold, design: .rounded))
                Spacer()
                SquareButton(symbol: "square.and.arrow.down", label: "Import from Files", action: addSongs)
            }
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.soft)
                TextField("Search your library", text: $query)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
            }
            .padding(11)
            .glassEffect(in: .rect(cornerRadius: 16))
            HStack(spacing: 6) {
                ForEach(LibraryTab.allCases, id: \.self) { item in
                    Button {
                        tab = item
                    } label: {
                        Text(item.rawValue)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .foregroundStyle(tab == item ? Theme.ink : .white)
                            .background(tab == item ? Theme.accent : .white.opacity(0.08), in: .rect(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == item ? .isSelected : [])
                }
            }
            ScrollView {
                switch tab {
                case .songs: LibrarySongs(player: player, query: query) { list = $0 }
                case .albums: albumGrid
                case .artists: artistRows
                case .playlists: playlistRows
                }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .task { await player.tracks() }
        .sheet(item: $sheet) { shown in
            switch shown {
            case .playlists: PlaylistsView(player: player)
            case .artist(let name): page { ArtistPage(player: player, name: name) }
            case .playlist(let id): page { PlaylistDetail(player: player, id: id) }
            case .album(let name):
                page {
                    CollectionList(key: "album-" + name.replacingOccurrences(of: "/", with: "-"),
                                   songs: player.library.filter { $0.album == name }, loaded: true, play: { urls in
                        Task { await player.play(queue: urls) }
                    })
                    .navigationTitle(name)
                }
            }
        }
    }

    private func page(@ViewBuilder _ content: () -> some View) -> some View {
        NavigationStack {
            content().toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { sheet = nil }
                }
            }
        }
        .fontDesign(.rounded)
    }

    private var albumGrid: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Sort", selection: $albumSort) {
                Text("Recently added").tag("recent")
                Text("Name").tag("name")
            }
            .tint(Theme.soft)
            if albums.isEmpty {
                Text("No albums found.").foregroundStyle(Theme.soft)
            }
            LazyVGrid(columns: [GridItem(spacing: 14, alignment: .top), GridItem(alignment: .top)], spacing: 16) {
                ForEach(albums, id: \.name) { album in
                    Button {
                        sheet = .album(album.name)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            CoverArt(key: "album-" + album.name.replacingOccurrences(of: "/", with: "-"), tracks: album.songs)
                                .aspectRatio(1, contentMode: .fit)
                                .clipShape(.rect(cornerRadius: 22))
                            Text(album.name).font(.system(size: 14, weight: .semibold, design: .rounded)).lineLimit(1)
                            Text(album.songs.first?.artist ?? "").font(.caption).foregroundStyle(Theme.soft).lineLimit(1)
                        }
                        .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var artistRows: some View {
        LazyVStack(spacing: 6) {
            ForEach(artists, id: \.name) { artist in
                row(artist.name, artist.songs.count) { sheet = .artist(artist.name) }
            }
        }
    }

    private var playlistRows: some View {
        LazyVStack(spacing: 6) {
            Button("New and edit playlists", systemImage: "plus") { sheet = .playlists }
                .buttonStyle(.glass)
            ForEach(store.lists.filter { query.isEmpty || $0.name.localizedStandardContains(query) }) { item in
                row(item.name, item.songs.count) { sheet = .playlist(item.id) }
            }
        }
    }

    private func row(_ title: String, _ count: Int, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).font(.system(size: 14, weight: .semibold, design: .rounded)).lineLimit(1)
                Spacer()
                Text(count == 1 ? "1 song" : "\(count) songs").font(.caption).foregroundStyle(Theme.soft)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(minHeight: 46)
            .background(.white.opacity(0.08), in: .rect(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }
}

struct SongList: View {
    let player: SongPlayer
    let filter: SongFilter
    @Environment(\.dismiss) private var dismiss
    @State private var tracks: [Track] = []
    @State private var query = ""

    private var shown: [Track] {
        var found = tracks
        if filter == .favourites {
            found = found.filter { player.favorites.contains($0.id.lastPathComponent) }
        }
        if filter == .recent {
            found.sort { $0.added > $1.added }
        }
        guard !query.isEmpty else { return found }
        return found.filter { $0.matches(query) }
    }

    var body: some View {
        NavigationStack {
            List(shown) { track in
                Button {
                    Task { await player.play(track.id) }
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        Sleeve(data: track.art, progress: 0, size: 52)
                        VStack(alignment: .leading) {
                            Text(track.title).lineLimit(1)
                            Text(track.artist).font(.caption).foregroundStyle(Theme.soft).lineLimit(1)
                        }
                    }
                    .foregroundStyle(.white)
                }
                .listRowBackground(Color.white.opacity(0.08))
                .queueMenu(player, track.id)
                .swipeActions {
                    Button("Delete", role: .destructive) {
                        Task {
                            await player.delete(track.id)
                            tracks = await player.tracks()
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background { MusicBoxBackground() }
            .navigationTitle(filter.rawValue)
            .searchable(text: $query, prompt: "Search songs, artists or albums")
            .task { tracks = await player.tracks() }
        }
        .fontDesign(.rounded)
    }
}
