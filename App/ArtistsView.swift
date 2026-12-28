import SwiftUI

struct ArtistPage: View {
    let player: SongPlayer
    let name: String

    private var songs: [Track] {
        let wanted = SongSearch.fold(name)
        return player.library
            .filter { track in
                let names = Credit.names(track.artist)
                return (names.isEmpty ? ["Unknown artist"] : names).contains { SongSearch.fold($0) == wanted }
            }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private var albums: [String] {
        Set(songs.map(\.album).filter { !$0.isEmpty }).sorted()
    }

    var body: some View {
        collection(title: name, key: "artist-" + name, songs: songs)
            .safeAreaInset(edge: .top) {
                if !albums.isEmpty {
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(albums, id: \.self) { album in
                                NavigationLink(album) {
                                    collection(title: album, key: "album-" + name + "-" + album,
                                               songs: songs.filter { $0.album == album })
                                }
                                .buttonStyle(.glass)
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .scrollIndicators(.hidden)
                }
            }
    }

    private func collection(title: String, key: String, songs: [Track]) -> some View {
        CollectionList(key: key.replacingOccurrences(of: "/", with: "-"), songs: songs, loaded: true, play: { urls in
            Task { await player.play(queue: urls) }
        })
        .navigationTitle(title)
    }
}
