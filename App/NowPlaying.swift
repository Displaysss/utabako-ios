import MediaPlayer
import UIKit

@MainActor
enum NowPlaying {
    private static var connected = false

    static func connect(toggle: @escaping @MainActor @Sendable () -> Void) {
        guard !connected else { return }
        connected = true
        let center = MPRemoteCommandCenter.shared()
        for command in [center.playCommand, center.pauseCommand, center.togglePlayPauseCommand] {
            command.addTarget { @Sendable _ in
                Task { @MainActor in toggle() }
                return .success
            }
        }
    }

    static func show(_ song: SongInfo, _ lyric: LyricLine, elapsed: Double, duration: Double, playing: Bool) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: lyric.line.isEmpty ? song.title : lyric.line,
            MPMediaItemPropertyArtist: lyric.romaji.isEmpty ? song.artist : lyric.romaji,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0
        ]
        if let data = song.cover, let image = UIImage(data: data) {
            info[MPMediaItemPropertyArtwork] = artwork(image)
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private nonisolated static func artwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { @Sendable _ in image }
    }
}
