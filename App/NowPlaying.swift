import MediaPlayer
import UIKit

@MainActor
enum NowPlaying {
    private static var connected = false

    static func connect(perform: @escaping @MainActor @Sendable (String) async -> Void) {
        guard !connected else { return }
        connected = true
        let center = MPRemoteCommandCenter.shared()
        let commands = [
            (center.playCommand, "play"), (center.pauseCommand, "pause"), (center.togglePlayPauseCommand, "toggle"),
            (center.nextTrackCommand, "next"), (center.previousTrackCommand, "previous")
        ]
        for (command, action) in commands {
            command.addTarget { @Sendable _ in
                Task { @MainActor in await perform(action) }
                return .success
            }
        }
        center.changePlaybackPositionCommand.addTarget { @Sendable event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let time = event.positionTime
            Task { @MainActor in await perform("seek:\(time)") }
            return .success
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
