import PhotosUI
import SwiftUI

struct EditTagsView: View {
    let player: SongPlayer
    @Environment(\.dismiss) private var dismiss
    @State private var file = ""
    @State private var tags = TagEdit()
    @State private var cover: Data?
    @State private var problem = ""
    @State private var choice: PhotosPickerItem?
    @State private var picked: Data?
    @State private var reverting = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Sleeve(data: reverting ? nil : picked ?? cover, progress: 0, size: 150)
                PhotosPicker("Change cover", selection: $choice, matching: .images)
                    .buttonStyle(.glass)
                if hasOwnCover && !reverting {
                    Button("Use the original cover", role: .destructive) {
                        choice = nil
                        picked = nil
                        reverting = true
                    }
                }
                if reverting {
                    Text("The original cover returns when you save.").font(.footnote).foregroundStyle(Theme.soft)
                }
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
        .onChange(of: choice) { _, item in
            guard let item else { return }
            Task { await load(item) }
        }
    }

    private var hasOwnCover: Bool {
        picked != nil || FileManager.default.fileExists(atPath: SongInfo.coverFile(for: file).path)
    }

    /// Photos are large, so the copy kept is a square of at most 1024 pixels, cut from the middle.
    private func load(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                problem = "Could not read that picture."
                return
            }
            let short = min(image.size.width, image.size.height)
            let side = min(short, 1024)
            let scale = side / short
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let square = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
                image.draw(in: CGRect(origin: CGPoint(x: (side - size.width) / 2, y: (side - size.height) / 2), size: size))
            }
            picked = square.jpegData(compressionQuality: 0.85)
            reverting = false
            problem = ""
        } catch {
            problem = "Could not read that picture: \(error.localizedDescription)"
        }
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
            let target = SongInfo.coverFile(for: file)
            if reverting {
                if FileManager.default.fileExists(atPath: target.path) {
                    try FileManager.default.removeItem(at: target)
                }
            } else if let picked {
                try picked.write(to: target, options: .atomic)
            }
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
