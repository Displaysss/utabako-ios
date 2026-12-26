import SwiftUI

struct Track: Identifiable {
    let id: URL
    let title: String
    let artist: String
    let art: Data?
    let added: Date
}

enum SongFilter: String, Identifiable {
    case all = "All songs"
    case favourites = "Favourites"
    case recent = "Recently added"

    var id: String { rawValue }
}

struct LibraryView: View {
    let player: SongPlayer
    @Binding var list: SongFilter?
    let addSongs: () -> Void
    @State private var showingPlaylists = false

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Text("Library").font(.system(size: 32, weight: .bold, design: .rounded))
                Spacer()
                SquareButton(symbol: "square.and.arrow.down", label: "Import from Files", action: addSongs)
            }
            ScrollView {
                LazyVStack(spacing: 22) {
                    LazyVGrid(columns: [GridItem(spacing: 14, alignment: .top), GridItem(alignment: .top)], spacing: 14) {
                        tile("Favourites", [0xFF78AA, 0x2B1B3D]) { list = .favourites }
                        tile("Recently added", [0x34D9C8, 0x0A0F1E]) { list = .recent }
                        tile("Playlists", [0x4F8CFF, 0x8F7BFF]) { showingPlaylists = true }
                        tile("Downloads", [0xFFC266, 0x7A3B4F], action: nil)
                    }
                    LibrarySongs(player: player)
                }
            }
            .scrollIndicators(.hidden)
        }
        .sheet(isPresented: $showingPlaylists) {
            PlaylistsView(player: player)
        }
    }

    private func tile(_ title: String, _ colors: [Int], action: (() -> Void)?) -> some View {
        Button {
            action?()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                RoundedRectangle(cornerRadius: 24)
                    .fill(LinearGradient(colors: colors.map(Theme.hex), startPoint: .topLeading, endPoint: .bottomTrailing))
                    .aspectRatio(168.0 / 136.0, contentMode: .fit)
                Text(title).font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(.white).lineLimit(1)
            }
        }
        .opacity(action == nil ? 0.55 : 1)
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
        return found.filter { $0.title.localizedStandardContains(query) || $0.artist.localizedStandardContains(query) }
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
            .searchable(text: $query, prompt: "Search songs or artists")
            .task { tracks = await player.tracks() }
        }
        .fontDesign(.rounded)
    }
}
