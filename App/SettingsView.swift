import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    let player: SongPlayer
    var asTab = false
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lyrics") private var lyrics = "both"
    @AppStorage("offset") private var offset = 0.0
    @AppStorage("textSize") private var textSize = "medium"
    @State private var picking = false
    @AppStorage("mvLoop") private var showClip = true
    @State private var used = ""

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section("This song") {
                    NavigationLink("Edit tags") { EditTagsView(player: player) }
                    MVClipRows(player: player)
                    Toggle("MV loop", isOn: $showClip)
                }
                Section("Look") {
                    NavigationLink("Colour") { AppearanceView() }
                    Picker("Text size", selection: $textSize) {
                        Text("Small").tag("small")
                        Text("Medium").tag("medium")
                        Text("Large").tag("large")
                    }
                }
                Section("Playback") {
                    Picker("Sleep timer", selection: Binding(get: { player.sleepMinutes }, set: { player.setSleep($0) })) {
                        ForEach([0, 15, 30, 45, 60], id: \.self) { minutes in
                            Text(minutes == 0 ? "Off" : "\(minutes) min").tag(minutes)
                        }
                    }
                }
                Section("Lyrics") {
                    NavigationLink("Tap to sync this song") { SyncView(player: player) }
                    Picker("Lyrics shown", selection: $lyrics) {
                        Text("JP + romaji").tag("both")
                        Text("JP").tag("jp")
                        Text("Romaji").tag("romaji")
                    }
                    Stepper(value: $offset, in: -3...3, step: 0.1) {
                        LabeledContent("Lyrics earlier by", value: String(format: "%.1f s", offset))
                    }
                }
                Section("Lock Screen") {
                    Button("Start activity") { player.startActivity() }
                    Button("Stop activity") { Task { await DemoActivity.stop() } }
                }
                Section("Songs and storage") {
                    Button("Add songs") { picking = true }
                    LabeledContent("Storage used", value: used)
                    LabeledContent("Use my PC", value: "Coming last")
                }
                }
                .listRowBackground(Rectangle().fill(.ultraThinMaterial))
            }
            .scrollContentBackground(.hidden)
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

    private func measure() {
        let bytes = player.allSongs().reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
        used = ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}
