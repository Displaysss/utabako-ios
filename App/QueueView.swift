import SwiftUI

extension View {
    func queueMenu(_ player: SongPlayer, _ song: URL, delete: (() -> Void)? = nil) -> some View {
        contextMenu {
            Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") {
                Task { await player.enqueue(song, next: true) }
            }
            Button("Add to end of queue", systemImage: "text.append") {
                Task { await player.enqueue(song, next: false) }
            }
            if let delete {
                Button("Delete song", systemImage: "trash", role: .destructive, action: delete)
            }
        }
    }
}

struct QueueView: View {
    let player: SongPlayer
    @Environment(\.dismiss) private var dismiss

    private var songs: [Track] {
        let known = Dictionary(player.library.map { ($0.id.lastPathComponent, $0) }) { first, _ in first }
        return player.upcoming.compactMap { known[$0.lastPathComponent] }
    }

    var body: some View {
        NavigationStack {
            List {
                if songs.isEmpty {
                    Text("Nothing up next. Long press a song to add it.").foregroundStyle(Theme.soft)
                }
                ForEach(songs) { track in
                    TrackRow(track: track)
                        .listRowBackground(Color.white.opacity(0.08))
                }
                .onMove { from, to in
                    var list = songs.map(\.id)
                    list.move(fromOffsets: from, toOffset: to)
                    Task { await player.setUpcoming(list) }
                }
                .onDelete { offsets in
                    var list = songs.map(\.id)
                    list.remove(atOffsets: offsets)
                    Task { await player.setUpcoming(list) }
                }
            }
            .scrollContentBackground(.hidden)
            .background { MusicBoxBackground() }
            .navigationTitle("Up next")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Clear") { Task { await player.setUpcoming([]) } }
                        .disabled(songs.isEmpty)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task { await player.tracks() }
        }
        .fontDesign(.rounded)
    }
}
