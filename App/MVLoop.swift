import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

/// A muted clip on repeat.
struct MVLoop: UIViewRepresentable {
    let url: URL
    let playing: Bool

    final class Screen: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        let player = AVQueuePlayer()
        var looper: AVPlayerLooper?
    }

    func makeUIView(context: Context) -> Screen {
        let screen = Screen()
        screen.player.isMuted = true
        screen.player.allowsExternalPlayback = false
        screen.player.preventsDisplaySleepDuringVideoPlayback = false
        screen.looper = AVPlayerLooper(player: screen.player, templateItem: AVPlayerItem(url: url))
        if let layer = screen.layer as? AVPlayerLayer {
            layer.player = screen.player
            layer.videoGravity = .resizeAspectFill
        }
        return screen
    }

    func updateUIView(_ screen: Screen, context: Context) {
        if playing {
            screen.player.play()
        } else {
            screen.player.pause()
        }
    }
}

struct MVClipRows: View {
    let player: SongPlayer
    @State private var picking = false

    var body: some View {
        Button(player.video == nil ? "Add MV clip" : "Change MV clip") { picking = true }
            .disabled(player.fileName.isEmpty)
            .fileImporter(isPresented: $picking, allowedContentTypes: [.mpeg4Movie, .quickTimeMovie]) { result in
                player.setVideo(result)
            }
        if player.video != nil {
            Button("Remove MV clip", role: .destructive) { player.removeVideo() }
        }
    }
}
