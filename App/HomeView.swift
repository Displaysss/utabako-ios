import SwiftUI
import UniformTypeIdentifiers

private let teal = Color(red: 0.2, green: 0.85, blue: 0.78)
private let ink = Color(red: 0.03, green: 0.08, blue: 0.11)

struct HomeView: View {
    @State private var player = SongPlayer.shared
    @State private var picking = false
    @State private var browsing = false

    var body: some View {
        VStack(spacing: 18) {
            header
            cover
            VStack(spacing: 2) {
                Text(player.song.title).font(.title2.bold()).lineLimit(1)
                Text(player.song.artist.isEmpty ? player.message : player.song.artist)
                    .foregroundStyle(.secondary).lineLimit(1)
            }
            karaoke
            Spacer(minLength: 0)
            seekBar
            controls
        }
        .fontDesign(.rounded)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .background {
            ZStack {
                ink
                RadialGradient(colors: [Color(red: 0.09, green: 0.31, blue: 0.3), .clear], center: .topLeading, startRadius: 0, endRadius: 420)
                RadialGradient(colors: [Color(red: 0.17, green: 0.11, blue: 0.24), .clear], center: .trailing, startRadius: 0, endRadius: 380)
            }
            .ignoresSafeArea()
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $browsing) {
            LibraryView(player: player)
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            Task { await player.importSongs(result) }
        }
        .task {
            await player.restore()
            await player.follow()
        }
    }

    private var header: some View {
        HStack {
            Text("Music box").font(.largeTitle.bold())
            Spacer()
            Button {
                browsing = true
            } label: {
                Image(systemName: "music.note.list").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Library")
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 16))
            Menu {
                Button("Add songs", systemImage: "music.note") { picking = true }
                Button("Start Lock Screen activity", systemImage: "lock") { player.startActivity() }
                Button("Stop activity", systemImage: "xmark") { Task { await DemoActivity.stop() } }
            } label: {
                Image(systemName: "ellipsis").frame(width: 44, height: 44)
            }
            .glassEffect(in: .rect(cornerRadius: 16))
        }
    }

    private var cover: some View {
        Group {
            if let data = player.song.cover, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                LinearGradient(colors: [.purple, .pink, .orange], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
        .frame(width: 236, height: 236)
        .clipShape(.rect(cornerRadius: 60))
        .padding(6)
        .overlay {
            RoundedRectangle(cornerRadius: 66).stroke(.white.opacity(0.14), lineWidth: 5)
            RoundedRectangle(cornerRadius: 66)
                .trim(from: 0, to: player.duration > 0 ? player.position / player.duration : 0)
                .stroke(teal, lineWidth: 5)
        }
    }

    private var karaoke: some View {
        let lines = player.song.lines
        let index = lines.lastIndex { $0.time == player.current.time }
        return VStack(spacing: 8) {
            row(index.flatMap { $0 > 0 ? lines[$0 - 1] : nil }, active: false)
            row(player.current, active: true)
            row(index.flatMap { $0 + 1 < lines.count ? lines[$0 + 1] : nil } ?? (index == nil ? lines.first : nil), active: false)
        }
        .frame(maxWidth: .infinity)
        .padding(12)
        .glassEffect(in: .rect(cornerRadius: 18))
    }

    private func row(_ lyric: LyricLine?, active: Bool) -> some View {
        VStack(spacing: 0) {
            Text(lyric?.line ?? " ").font(active ? .title3.bold() : .subheadline)
            Text(lyric?.romaji ?? " ").font(.caption).foregroundStyle(active ? teal : .secondary)
        }
        .foregroundStyle(active ? .primary : .secondary)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    private var seekBar: some View {
        Slider(
            value: Binding(get: { player.position }, set: { player.seek(to: $0) }),
            in: 0...max(player.duration, 1)
        )
        .tint(teal)
    }

    private var controls: some View {
        HStack(spacing: 28) {
            control("backward.fill", size: 56) { Task { await player.skip(-1) } }
            control(player.isPlaying ? "pause.fill" : "play.fill", size: 76) { player.toggle() }
            control("forward.fill", size: 56) { Task { await player.skip(1) } }
        }
    }

    private func control(_ symbol: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.title).foregroundStyle(.white).frame(width: size, height: size)
        }
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: size * 0.36))
    }
}
