import SwiftUI

struct Play: Codable {
    let song: String
    let at: Date
}

enum PlayHistory {
    private static let key = "plays"

    static var all: [Play] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Play].self, from: data)) ?? []
    }

    static func add(_ song: String) {
        let plays = Array((all + [Play(song: song, at: Date())]).suffix(10000))
        if let data = try? JSONEncoder().encode(plays) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

struct Mix: Identifiable {
    let name: String
    let colors: [Int]
    let songs: [URL]

    var id: String { name }

    static func build(from library: [URL], plays: [Play], now: Date = Date()) -> [Mix] {
        let calendar = Calendar.current
        let season = { (date: Date) in calendar.component(.month, from: date) % 12 / 3 }
        func top(_ wanted: (Play) -> Bool) -> [URL] {
            let counts = Dictionary(grouping: plays.filter(wanted), by: \.song).mapValues(\.count)
            return library
                .filter { counts[$0.lastPathComponent] != nil }
                .sorted { counts[$0.lastPathComponent, default: 0] > counts[$1.lastPathComponent, default: 0] }
                .prefix(30)
                .map { $0 }
        }
        let day = calendar.ordinality(of: .day, in: .era, for: now) ?? 0
        func mixed(_ songs: [URL], _ salt: String) -> [URL] {
            func rank(_ url: URL) -> UInt64 {
                "\(salt)\(day)\(url.lastPathComponent)".utf8.reduce(1_469_598_103_934_665_603) {
                    ($0 ^ UInt64($1)) &* 1_099_511_628_211
                }
            }
            return songs.sorted { rank($0) < rank($1) }
        }
        let recent = Set(plays.filter { now.timeIntervalSince($0.at) < 30 * 86_400 }.map(\.song))
        let hour = { (play: Play) in calendar.component(.hour, from: play.at) }
        return [
            Mix(name: "On repeat", colors: [0x34D9C8, 0x0A0F1E], songs: top { now.timeIntervalSince($0.at) < 14 * 86_400 }),
            Mix(name: "Forgotten gems", colors: [0x8F7BFF, 0x2B1B3D], songs: mixed(library.filter { !recent.contains($0.lastPathComponent) }, "gems")),
            Mix(name: "Morning mix", colors: [0xFFC266, 0xFF78AA], songs: top { (5..<12).contains(hour($0)) }),
            Mix(name: "Night mix", colors: [0x4F8CFF, 0x1A1440], songs: top { hour($0) >= 20 || hour($0) < 5 }),
            Mix(name: "This season", colors: [0xFF78AA, 0x7A3B4F], songs: top { season($0.at) == season(now) }),
            Mix(name: "Surprise me", colors: [0xFFC266, 0x17504C], songs: mixed(library, "surprise"))
        ]
    }
}

struct DiscoverView: View {
    let player: SongPlayer
    @State private var mixes: [Mix] = []
    @State private var opened: Mix?
    @State private var tracks: [Track] = []

    var body: some View {
        VStack(spacing: 18) {
            Text("Discover")
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .frame(maxWidth: .infinity, alignment: .leading)
            ScrollView {
                VStack(spacing: 22) {
                    LazyVGrid(columns: [GridItem(spacing: 14), GridItem()], spacing: 14) {
                        ForEach(mixes) { mix in
                            tile(mix)
                        }
                    }
                    PCBrowse(player: player, tracks: tracks)
                }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            mixes = Mix.build(from: player.allSongs(), plays: PlayHistory.all)
        }
        .task(id: PCLink.shared.saved) {
            tracks = await player.tracks()
            if PCLink.shared.saved > 0 {
                mixes = Mix.build(from: player.allSongs(), plays: PlayHistory.all)
            }
        }
        .sheet(item: $opened) { mix in
            MixDetail(player: player, mix: mix)
        }
    }

    private func top(_ mix: Mix) -> [Track] {
        mix.songs.prefix(4).compactMap { url in tracks.first { $0.id.lastPathComponent == url.lastPathComponent } }
    }

    private func tile(_ mix: Mix) -> some View {
        Button {
            opened = mix
        } label: {
            VStack(alignment: .leading) {
                Spacer()
                Text(mix.name).font(.system(size: 17, weight: .bold, design: .rounded))
                Text("\(mix.songs.count) songs").font(.footnote).opacity(0.8)
            }
            .foregroundStyle(.white)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 136, alignment: .leading)
            .background {
                ZStack {
                    CoverArt(key: "mix-" + mix.name, tracks: top(mix), colors: mix.colors.map { Theme.hex($0) })
                    LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
                }
                .clipShape(.rect(cornerRadius: 24))
            }
            .contentShape(.rect(cornerRadius: 24))
        }
        .disabled(mix.songs.isEmpty)
        .opacity(mix.songs.isEmpty ? 0.5 : 1)
    }
}

struct MixDetail: View {
    let player: SongPlayer
    let mix: Mix
    @Environment(\.dismiss) private var dismiss
    @State private var loaded = false

    private var songs: [Track] {
        let known = Dictionary(player.library.map { ($0.id.lastPathComponent, $0) }) { first, _ in first }
        return mix.songs.compactMap { known[$0.lastPathComponent] }
    }

    var body: some View {
        NavigationStack {
            CollectionList(key: "mix-" + mix.name, songs: songs, colors: mix.colors.map { Theme.hex($0) }, loaded: loaded, play: { urls in
                Task { await player.play(queue: urls) }
            })
            .navigationTitle(mix.name)
            .toolbar {
                Button("Done") { dismiss() }
            }
            .task {
                _ = await player.tracks()
                loaded = true
            }
        }
        .fontDesign(.rounded)
    }
}
