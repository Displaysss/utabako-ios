import SwiftUI

struct SyncView: View {
    let player: SongPlayer
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var paired = true
    @State private var rows: [[String]] = []
    @State private var times: [Double] = []
    @State private var song = ""
    @State private var problem = ""

    var body: some View {
        VStack(spacing: 16) {
            if rows.isEmpty {
                Text("Paste the lyrics, one line each.").foregroundStyle(Theme.soft)
                TextEditor(text: $text)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .glassEffect(in: .rect(cornerRadius: 18))
                Toggle("Every second line is romaji", isOn: $paired)
                Button("Start tapping", action: begin)
                    .buttonStyle(.glassProminent)
                    .disabled(text.isEmpty || player.fileName.isEmpty)
                auto
            } else {
                tapping
            }
            Text(problem).font(.footnote).foregroundStyle(.orange)
        }
        .padding(20)
        .background { MusicBoxBackground() }
        .navigationTitle("Tap to sync")
        .onDisappear { player.autoAdvance = true }
    }

    @ViewBuilder private var auto: some View {
        let link = PCLink.shared
        Button("Auto sync on my PC") {
            Task { await link.autoSync(text, player: player) }
        }
        .buttonStyle(.glass)
        .disabled(!link.paired || link.syncing || player.fileName.isEmpty)
        Text(link.paired
             ? "Leave the box empty to use the song's lyrics or let your PC find them."
             : "Pair with your PC first, under Get songs from my PC.")
            .font(.footnote)
            .foregroundStyle(Theme.soft)
            .multilineTextAlignment(.center)
        if !link.syncStatus.isEmpty {
            Text(link.syncStatus)
                .font(.footnote)
                .multilineTextAlignment(.center)
        }
    }

    private var tapping: some View {
        let done = times.count == rows.count
        return VStack(spacing: 16) {
            Text("\(times.count) of \(rows.count) lines").foregroundStyle(Theme.soft)
            Spacer()
            if !done {
                ForEach(rows[times.count].indices, id: \.self) { place in
                    Text(rows[times.count][place]).font(.title2.bold()).multilineTextAlignment(.center)
                }
            }
            Spacer()
            if done {
                Button("Save timing", action: save).buttonStyle(.glassProminent)
            } else {
                Button {
                    times.append(player.position)
                } label: {
                    Text("Tap when this line starts").frame(maxWidth: .infinity, minHeight: 90)
                }
                .buttonStyle(.glassProminent)
            }
            HStack {
                Button("Undo") { _ = times.popLast() }.disabled(times.isEmpty)
                Button("Back 5 s") { player.seek(to: player.position - 5) }
                Button(player.isPlaying ? "Pause" : "Play") { player.toggle() }
            }
            .buttonStyle(.glass)
        }
    }

    private func begin() {
        let lines = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let size = paired ? 2 : 1
        rows = stride(from: 0, to: lines.count, by: size).map { Array(lines[$0..<min($0 + size, lines.count)]) }
        times = []
        song = player.fileName
        player.autoAdvance = false
        player.seek(to: 0)
        if !player.isPlaying {
            player.toggle()
        }
    }

    private func save() {
        guard song == player.fileName else {
            problem = "The song changed, so nothing was saved."
            return
        }
        let timed = zip(rows, times).flatMap { row, time in
            row.map { String(format: "[%02d:%05.2f]%@", Int(time) / 60, time.truncatingRemainder(dividingBy: 60), $0) }
        }
        do {
            try timed.joined(separator: "\n").write(to: SongInfo.timingFile(for: song), atomically: true, encoding: .utf8)
            Task { await player.reloadLyrics() }
            dismiss()
        } catch {
            problem = "Could not save: \(error.localizedDescription)"
        }
    }
}
