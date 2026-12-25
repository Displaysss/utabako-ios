import SwiftUI

@main
struct UtabakoApp: App {
    init() {
        PlaybackRemote.handler = { await SongPlayer.shared.perform($0) }
    }

    var body: some Scene {
        WindowGroup {
            HomeView()
        }
    }
}
