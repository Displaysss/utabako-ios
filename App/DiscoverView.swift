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
        let plays = Array((all + [Play(song: song, at: Date())]).suffix(2000))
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
        let recent = Set(plays.filter { now.timeIntervalSince($0.at) < 30 * 86_400 }.map(\.song))
        let hour = { (play: Play) in calendar.component(.hour, from: play.at) }
        return [
            Mix(name: "On repeat", colors: [0x34D9C8, 0x0A0F1E], songs: top { now.timeIntervalSince($0.at) < 14 * 86_400 }),
            Mix(name: "Forgotten gems", colors: [0x8F7BFF, 0x2B1B3D], songs: library.filter { !recent.contains($0.lastPathComponent) }.shuffled()),
            Mix(name: "Morning mix", colors: [0xFFC266, 0xFF78AA], songs: top { (5..<12).contains(hour($0)) }),
            Mix(name: "Night mix", colors: [0x4F8CFF, 0x1A1440], songs: top { hour($0) >= 20 || hour($0) < 5 }),
            Mix(name: "This season", colors: [0xFF78AA, 0x7A3B4F], songs: top { season($0.at) == season(now) }),
            Mix(name: "Surprise me", colors: [0xFFC266, 0x17504C], songs: library.shuffled())
        ]
    }
}

struct DiscoverView: View {
    let player: SongPlayer
    @State private var mixes: [Mix] = []

    var body: some View {
        VStack(spacing: 18) {
            Text("Discover")
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .frame(maxWidth: .infinity, alignment: .leading)
            ScrollView {
                LazyVGrid(columns: [GridItem(spacing: 14), GridItem()], spacing: 14) {
                    ForEach(mixes) { mix in
                        tile(mix)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .onAppear {
            mixes = Mix.build(from: player.allSongs(), plays: PlayHistory.all)
        }
    }

    private func tile(_ mix: Mix) -> some View {
        Button {
            Task { await player.play(queue: mix.songs) }
        } label: {
            VStack(alignment: .leading) {
                Spacer()
                Text(mix.name).font(.system(size: 17, weight: .bold, design: .rounded))
                Text("\(mix.songs.count) songs").font(.footnote).opacity(0.8)
            }
            .foregroundStyle(.white)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 136, alignment: .leading)
            .background(
                LinearGradient(colors: mix.colors.map { Theme.hex($0) }, startPoint: .topLeading, endPoint: .bottomTrailing),
                in: .rect(cornerRadius: 24))
        }
        .disabled(mix.songs.isEmpty)
        .opacity(mix.songs.isEmpty ? 0.5 : 1)
    }
}
