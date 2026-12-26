import SwiftUI

struct PCDownloadView: View {
    let player: SongPlayer
    @State private var tracks: [Track] = []

    var body: some View {
        ScrollView {
            PCBrowse(player: player, tracks: tracks)
                .padding(20)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background { MusicBoxBackground() }
        .navigationTitle("Download songs")
        .task { tracks = await player.tracks() }
    }
}
