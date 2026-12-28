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
        let plays = Array((all + [Play(song: song, at: Date())]).suffix(30000))
        if let data = try? JSONEncoder().encode(plays) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

enum Taste {
    static func mainArtist(_ name: String) -> String {
        let plain = name.replacingOccurrences(of: "(?i)\\s*[\\(\\[（【]?\\s*\\b(feat\\.|ft\\.|featuring\\b).*$",
                                              with: "", options: .regularExpression)
        let first = plain.split(whereSeparator: { ",、".contains($0) }).first.map(String.init) ?? plain
        return first.trimmingCharacters(in: .whitespaces)
    }

    static func artists(tracks: [Track], plays: [Play], now: Date = Date(), limit: Int = 6) -> [String] {
        var names: [String: String] = [:]
        var byFile: [String: String] = [:]
        var owned: [String: Int] = [:]
        for track in tracks {
            let name = mainArtist(track.artist)
            guard !name.isEmpty else { continue }
            let key = SongSearch.fold(name)
            names[key] = name
            byFile[track.id.lastPathComponent] = key
            owned[key, default: 0] += 1
        }
        var played: [String: Double] = [:]
        for play in plays {
            guard let key = byFile[play.song] else { continue }
            let days = max(0, now.timeIntervalSince(play.at) / 86_400)
            played[key, default: 0] += pow(0.5, days / 30)
        }
        return names.keys.sorted {
            let first = (played[$0, default: 0], owned[$0, default: 0])
            let second = (played[$1, default: 0], owned[$1, default: 0])
            return first == second ? $0 < $1 : first > second
        }
        .prefix(limit)
        .compactMap { names[$0] }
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
                    PCBrowse(player: player, tracks: tracks) {
                        ScrollView(.horizontal) {
                            HStack(alignment: .top, spacing: 12) {
                                ForEach(mixes) { mix in
                                    tile(mix)
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                    }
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
            VStack(alignment: .leading, spacing: 4) {
                CoverArt(key: "mix-" + mix.name, tracks: top(mix), colors: mix.colors.map { Theme.hex($0) })
                    .frame(width: 104, height: 104)
                    .clipShape(.rect(cornerRadius: 20))
                Text(mix.name).font(.system(size: 13, weight: .semibold, design: .rounded))
                Text("\(mix.songs.count) songs").font(.caption).foregroundStyle(Theme.soft)
            }
            .lineLimit(1)
            .foregroundStyle(.white)
            .frame(width: 104, alignment: .leading)
            .contentShape(.rect)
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
