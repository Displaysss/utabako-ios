import SwiftUI

struct Track: Identifiable {
    let id: URL
    let title: String
    let artist: String
    let art: Data?
}

struct LibraryView: View {
    let player: SongPlayer
    @Environment(\.dismiss) private var dismiss
    @State private var tracks: [Track] = []
    @State private var query = ""

    private var shown: [Track] {
        guard !query.isEmpty else { return tracks }
        return tracks.filter { $0.title.localizedStandardContains(query) || $0.artist.localizedStandardContains(query) }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(shown) { track in
                    Button {
                        Task { await player.play(track.id) }
                        dismiss()
                    } label: {
                        row(track)
                    }
                    .swipeActions {
                        Button("Delete", role: .destructive) {
                            Task {
                                await player.delete(track.id)
                                tracks = await player.tracks()
                            }
                        }
                    }
                }
            }
            .navigationTitle("Library")
            .searchable(text: $query, prompt: "Search songs or artists")
            .overlay {
                if tracks.isEmpty {
                    ContentUnavailableView("No songs yet", systemImage: "music.note", description: Text("Add songs from the ⋯ menu."))
                }
            }
            .task { tracks = await player.tracks() }
        }
        .fontDesign(.rounded)
    }

    private func row(_ track: Track) -> some View {
        HStack(spacing: 12) {
            Group {
                if let data = track.art, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Rectangle().fill(.teal.gradient)
                }
            }
            .frame(width: 48, height: 48)
            .clipShape(.rect(cornerRadius: 14))
            VStack(alignment: .leading) {
                Text(track.title).lineLimit(1)
                Text(track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .foregroundStyle(.primary)
    }
}
