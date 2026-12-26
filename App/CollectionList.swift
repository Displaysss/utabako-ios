import SwiftUI

struct CollectionList: View {
    let key: String
    let songs: [Track]
    var colors: [Color] = Theme.sleeve
    let loaded: Bool
    let play: ([URL]) -> Void
    var remove: ((Track) -> Void)?
    @State private var query = ""

    private var shown: [Track] {
        query.isEmpty ? songs : songs.filter {
            $0.title.localizedStandardContains(query) || $0.artist.localizedStandardContains(query)
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                CoverHeader(key: key, tracks: songs, colors: colors)
                HStack(spacing: 16) {
                    Button("Play", systemImage: "play.fill") { play(songs.map(\.id)) }
                        .buttonStyle(.glassProminent).tint(Theme.accent)
                    Button("Shuffle", systemImage: "shuffle") { play(songs.map(\.id).shuffled()) }
                        .buttonStyle(.glass)
                }
                .disabled(songs.isEmpty)
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.soft)
                    TextField("Search", text: $query)
                        .autocorrectionDisabled()
                }
                .padding(12)
                .glassEffect(in: .rect(cornerRadius: 16))
                if songs.isEmpty {
                    if loaded {
                        Text("No songs yet.").foregroundStyle(Theme.soft).padding(.top, 20)
                    } else {
                        ProgressView().padding(.top, 20)
                    }
                }
                ForEach(shown) { track in
                    row(track)
                }
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .background { MusicBoxBackground() }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ track: Track) -> some View {
        HStack(spacing: 8) {
            Button {
                let all = songs.map(\.id)
                let start = all.firstIndex(of: track.id) ?? 0
                play(Array(all[start...] + all[..<start]))
            } label: {
                TrackRow(track: track)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if let remove {
                Button("Remove \(track.title)", systemImage: "minus.circle") { remove(track) }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(Theme.soft)
                    .frame(width: 44, height: 44)
            }
        }
        .padding(8)
        .background(.white.opacity(0.1), in: .rect(cornerRadius: 18))
    }
}
