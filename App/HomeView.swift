import SwiftUI
import UniformTypeIdentifiers

struct HomeView: View {
    @State private var player = SongPlayer()
    @State private var picking = false
    @State private var link = ""
    @State private var python = "Python not started"

    var body: some View {
        ScrollView {
        VStack(spacing: 14) {
            if let data = player.song.cover, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 150, height: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 28))
            }
            Text(player.song.title).font(.title2.bold())
            Text(player.song.artist).foregroundStyle(.secondary)
            Text(player.current.line).font(.headline)
            Text(player.current.romaji).foregroundStyle(.teal)
            Button(player.isPlaying ? "Pause" : "Play") { player.toggle() }
            Button("Start activity") { player.startActivity() }
            Button("Stop activity") { Task { await DemoActivity.stop() } }
            Button("Choose song") { picking = true }
            Text(python).font(.footnote)
            TextField("Paste a YouTube link", text: $link)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Download") { Task { await player.download(link) } }
                .disabled(link.isEmpty)
            Button("Copy result") { UIPasteboard.general.string = player.message }
            Text(player.message).font(.footnote).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .buttonStyle(.borderedProminent)
        .padding()
        .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.03, green: 0.08, blue: 0.11))
        .preferredColorScheme(.dark)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.audio]) { result in
            Task { await player.importSong(result) }
        }
        .alert("Download", isPresented: Binding(get: { player.report != nil }, set: { if !$0 { player.report = nil } })) {
            Button("Copy") { UIPasteboard.general.string = player.report }
            Button("OK", role: .cancel) {}
        } message: {
            Text(player.report ?? "")
        }
        .task {
            python = PythonHost.start()
            await player.restore()
            await player.follow()
        }
    }
}
