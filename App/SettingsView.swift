import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    let player: SongPlayer
    var asTab = false
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lyrics") private var lyrics = "both"
    @AppStorage("offset") private var offset = 0.0
    @AppStorage("textSize") private var textSize = "medium"
    @AppStorage("lyricsSize") private var lyricsSize = 1.0
    @AppStorage("downloadQuality") private var quality = ""
    @State private var picking = false
    @AppStorage("mvLoop") private var showClip = true
    @AppStorage("crossfade") private var crossfade = 0.0
    @State private var used = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    thisSong
                    look
                    playback
                    lyricsOptions
                    storage
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .background { MusicBoxBackground() }
            .navigationTitle("Settings")
            .toolbar {
                if !asTab {
                    Button("Done") { dismiss() }
                }
            }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
                Task {
                    await player.importSongs(result)
                    measure()
                }
            }
            .onAppear(perform: measure)
        }
        .fontDesign(.rounded)
        .tint(Theme.accent)
    }

    private var thisSong: some View {
        card("This song") {
            link("Edit tags") { EditTagsView(player: player) }
            MVClipRows(player: player)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            Toggle("MV loop", isOn: $showClip)
                .frame(minHeight: 44)
        }
    }

    private var look: some View {
        card("Look") {
            link("Colour and background") { AppearanceView() }
            link("App icon") { AppIconView() }
            choice("Text size") {
                Picker("Text size", selection: $textSize) {
                    Text("Small").tag("small")
                    Text("Medium").tag("medium")
                    Text("Large").tag("large")
                }
            }
        }
    }

    private var playback: some View {
        card("Playback") {
            link("Equalizer") { EqualizerView(player: player) }
            link("Scrobbling") { ScrobbleView() }
            VStack(alignment: .leading) {
                Text(crossfade > 0 ? "Crossfade: \(Int(crossfade)) s" : "Crossfade: off")
                Slider(value: $crossfade, in: 0...12, step: 1)
                    .accessibilityLabel("Crossfade seconds")
            }
            .frame(minHeight: 44)
            choice("Sleep timer") {
                Picker("Sleep timer", selection: Binding(get: { player.sleepMinutes }, set: { player.setSleep($0) })) {
                    ForEach([0, 15, 30, 45, 60], id: \.self) { minutes in
                        Text(minutes == 0 ? "Off" : "\(minutes) min").tag(minutes)
                    }
                }
            }
        }
    }

    private var lyricsOptions: some View {
        card("Lyrics") {
            link("Sync lyrics for this song") { SyncView(player: player) }
            action("Floating lyrics on or off") { FloatingLyrics.shared.toggle() }
            if !FloatingLyrics.shared.problem.isEmpty {
                Text(FloatingLyrics.shared.problem).font(.footnote).foregroundStyle(.orange)
            }
            choice("Lyrics shown") {
                Picker("Lyrics shown", selection: $lyrics) {
                    Text("JP + romaji").tag("both")
                    Text("JP").tag("jp")
                    Text("Romaji").tag("romaji")
                }
            }
            choice("Lyrics size") {
                Picker("Lyrics size", selection: $lyricsSize) {
                    Text("Small").tag(0.85)
                    Text("Medium").tag(1.0)
                    Text("Large").tag(1.2)
                    Text("Extra large").tag(1.4)
                }
            }
            Stepper(value: $offset, in: -3...3, step: 0.1) {
                Text("Lyrics earlier by \(String(format: "%.1f s", offset))")
            }
            .frame(minHeight: 44)
        }
    }

    private var storage: some View {
        card("Songs and storage") {
            action("Add songs") { picking = true }
            info("Storage used", used)
            link("Get songs from my PC") { PCView(player: player) }
            link("Download songs") { PCDownloadView(player: player) }
            choice("Download quality") {
                Picker("Download quality", selection: $quality) {
                    Text("PC setting").tag("")
                    Text("MP3 320 kbps").tag("320")
                    Text("MP3 192 kbps").tag("192")
                    Text("MP3 128 kbps").tag("128")
                }
            }
        }
    }

    private func card(_ title: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline).foregroundStyle(Theme.soft).padding(.leading, 8)
            VStack(spacing: 4) {
                rows()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .glassEffect(in: .rect(cornerRadius: 22))
        }
    }

    private func link(_ title: String, @ViewBuilder to destination: () -> some View) -> some View {
        NavigationLink(destination: destination()) {
            HStack {
                Text(title).foregroundStyle(.white)
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.soft)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
    }

    private func choice(_ title: String, @ViewBuilder picker: () -> some View) -> some View {
        HStack {
            Text(title)
            Spacer()
            picker().pickerStyle(.menu).labelsHidden()
        }
        .frame(minHeight: 44)
    }

    private func action(_ title: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(title)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
        }
    }

    private func info(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(Theme.soft)
        }
        .frame(minHeight: 44)
    }

    private func measure() {
        let bytes = player.allSongs().reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
        used = ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}
