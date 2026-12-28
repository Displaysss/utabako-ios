import SwiftUI
import UniformTypeIdentifiers

enum Page: CaseIterable {
    case box, library, discover, recap, settings

    var title: String {
        switch self {
        case .box: "Music box"
        case .library: "Library"
        case .discover: "Discover"
        case .recap: "Recap"
        case .settings: "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .box: "opticaldisc"
        case .library: "square.grid.2x2"
        case .discover: "sparkles"
        case .recap: "chart.bar"
        case .settings: "gearshape"
        }
    }
}

struct HomeView: View {
    @State private var player = SongPlayer.shared
    @State private var page = Page.box
    @State private var picking = false
    @State private var list: SongFilter?
    @AppStorage("textSize") private var textSize = "medium"
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 14) {
            switch page {
            case .box:
                MusicBoxView(player: player) { picking = true }
            case .library:
                LibraryView(player: player, list: $list) { picking = true }
                miniPlayer
            case .discover:
                DiscoverView(player: player)
                miniPlayer
            case .recap:
                RecapView(player: player)
                miniPlayer
            case .settings:
                SettingsView(player: player, asTab: true)
                    .padding(.horizontal, -20)
            }
            tabBar
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .background { MusicBoxBackground() }
        .background { FloatingSurface().frame(width: 320, height: 120) }
        .fontDesign(.rounded)
        .dynamicTypeSize(textSize == "small" ? .medium : textSize == "large" ? .xLarge : .large)
        .preferredColorScheme(.dark)
        .sheet(item: $list) { filter in
            SongList(player: player, filter: filter)
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            Task { await player.importSongs(result) }
        }
        .task {
            await player.restore()
            await player.follow()
        }
        .task(id: scenePhase) {
            while scenePhase == .active && !Task.isCancelled {
                await PCLink.shared.sync(player: player)
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    private var miniPlayer: some View {
        HStack(spacing: 12) {
            Sleeve(data: player.song.cover, progress: player.duration > 0 ? player.position / player.duration : 0, size: 52)
            VStack(alignment: .leading) {
                Text(player.song.title).fontWeight(.semibold).lineLimit(1)
                Text(player.song.artist).font(.footnote).foregroundStyle(Theme.soft).lineLimit(1)
            }
            Spacer(minLength: 0)
            SquareButton(symbol: player.isPlaying ? "pause.fill" : "play.fill", label: "Play or pause") { player.toggle() }
            SquareButton(symbol: "forward.fill", label: "Next") { Task { await player.skip(1) } }
        }
        .padding(8)
        .glassEffect(in: .rect(cornerRadius: 22))
    }

    private var tabBar: some View {
        HStack(spacing: 10) {
            ScrollViewReader { bar in
                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                ForEach(Page.allCases, id: \.self) { item in
                    Button {
                        page = item
                    } label: {
                        VStack(spacing: 2) {
                            Image(systemName: item.symbol).font(.system(size: 20))
                            Text(item.title).font(.system(size: 11))
                        }
                        .frame(width: 84)
                        .frame(minHeight: 52)
                        .foregroundStyle(page == item ? Theme.accent : Theme.soft)
                        .background(.white.opacity(page == item ? 0.16 : 0), in: .rect(cornerRadius: 16))
                        .contentShape(.rect)
                    }
                    .id(item)
                }
                    }
                }
                .scrollIndicators(.hidden)
                .clipShape(.rect(cornerRadius: 16))
                .onChange(of: page) { _, chosen in
                    withAnimation { bar.scrollTo(chosen) }
                }
            }
            .padding(4)
            .glassEffect(in: .rect(cornerRadius: 22))
            SquareButton(symbol: "magnifyingglass", label: "Search", size: 60) { list = .all }
        }
    }
}
