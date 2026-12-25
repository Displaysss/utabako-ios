import SwiftUI

struct EditTagsView: View {
    let player: SongPlayer
    @Environment(\.dismiss) private var dismiss
    @State private var file = ""
    @State private var tags = TagEdit()
    @State private var cover: Data?
    @State private var problem = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Sleeve(data: cover, progress: 0, size: 150)
                field("Title", text: $tags.title)
                field("Artist", text: $tags.artist)
                field("Album", text: $tags.album)
                Button(action: save) {
                    Text("Save").frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.glassProminent)
                .disabled(file.isEmpty || tags.title.trimmingCharacters(in: .whitespaces).isEmpty)
                Text(problem).font(.footnote).foregroundStyle(.orange)
            }
            .padding(20)
        }
        .background { MusicBoxBackground() }
        .navigationTitle("Edit tags")
        .onAppear(perform: fill)
    }

    private func field(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.footnote).foregroundStyle(Theme.soft)
            TextField(label, text: text)
        }
        .padding(14)
        .glassEffect(in: .rect(cornerRadius: 18))
    }

    /// The song is remembered, so a track change while typing cannot save to the wrong one.
    private func fill() {
        guard file.isEmpty, !player.fileName.isEmpty else { return }
        file = player.fileName
        cover = player.song.cover
        tags = TagEdit(title: player.song.title, artist: player.song.artist, album: player.song.album)
    }

    private func save() {
        do {
            try JSONEncoder().encode(tags).write(to: SongInfo.tagsFile(for: file), options: .atomic)
            Task {
                if player.fileName == file {
                    await player.reloadTags()
                }
                dismiss()
            }
        } catch {
            problem = "Could not save: \(error.localizedDescription)"
        }
    }
}
