import AppIntents
import SwiftUI

@main
struct UtabakoApp: App {
    init() {
        PlaybackRemote.handler = { await SongPlayer.shared.perform($0) }
        NowPlaying.connect { await SongPlayer.shared.perform($0) }
        UtabakoShortcuts.updateAppShortcutParameters()
        Scrobbler.shared.flush()
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
        }
    }
}
