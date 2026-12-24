import SwiftUI
import UniformTypeIdentifiers

struct HomeView: View {
    @State private var player = SongPlayer()
    @State private var picking = false
    @State private var python = "Python not started"

    var body: some View {
        VStack(spacing: 14) {
            if let data = player.song.cover, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 220, height: 220)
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
            Text(player.message).font(.footnote).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .buttonStyle(.borderedProminent)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.03, green: 0.08, blue: 0.11))
        .preferredColorScheme(.dark)
        .fileImporter(isPresented: $picking, allowedContentTypes: [.audio]) { result in
            Task { await player.importSong(result) }
        }
        .task {
            python = PythonHost.start()
            await player.restore()
            await player.follow()
        }
    }
}
