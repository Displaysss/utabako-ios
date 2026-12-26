import SwiftUI

struct PCBrowse: View {
    let player: SongPlayer
    var tracks: [Track] = []
    private let link = PCLink.shared
    @State private var text = ""

    private var wanted: String {
        text.trimmingCharacters(in: .whitespaces)
    }

    var body: some View {
        LazyVStack(spacing: 12) {
            if link.paired {
                content
            } else {
                Text("Pair with your PC in Settings, under Get songs from my PC.")
                    .foregroundStyle(Theme.soft)
                    .multilineTextAlignment(.center)
            }
        }
        .task(id: wanted) {
            guard !wanted.isEmpty else {
                link.clearResults()
                return
            }
            do {
                try await Task.sleep(for: .milliseconds(300))
            } catch {
                return
            }
            await link.find(wanted)
        }
        .task {
            while !Task.isCancelled {
                await link.poll(player: player)
                try? await Task.sleep(for: .seconds(2))
            }
        }
        .task(id: tracks.count) {
            if link.suggestions.isEmpty {
                await suggest()
            }
        }
    }

    @ViewBuilder private var content: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.soft)
            TextField("Search songs to download", text: $text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if link.looking {
                ProgressView()
            } else if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }
                    .labelStyle(.iconOnly)
            }
        }
        .padding(14)
        .glassEffect(in: .rect(cornerRadius: 18))
        if !link.status.isEmpty {
            Text(link.status)
                .font(.footnote)
                .foregroundStyle(Theme.soft)
                .multilineTextAlignment(.center)
        }
        if !link.downloads.isEmpty {
            downloads
        }
        if wanted.isEmpty {
            if !link.suggestions.isEmpty {
                HStack {
                    Text("Songs for you").font(.headline)
                    Spacer()
                    Button("Refresh") { Task { await suggest() } }
                        .font(.footnote)
                }
                ForEach(link.suggestions) { row($0) }
            }
        } else {
            ForEach(link.results) { row($0) }
        }
    }

    private var downloads: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Downloads").font(.headline)
                Spacer()
                Button("Clear finished") { link.clearFinished() }
                    .font(.footnote)
                    .disabled(!link.downloads.contains(where: \.finished))
            }
            ForEach(link.downloads) { item in
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).lineLimit(1)
                    Text(note(item))
                        .font(.caption)
                        .foregroundStyle(item.error.isEmpty ? Theme.soft : .orange)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
        .glassEffect(in: .rect(cornerRadius: 22))
    }

    private func note(_ item: PCDownload) -> String {
        if !item.error.isEmpty {
            return item.error
        }
        switch item.state {
        case "queued": return "Waiting on your PC"
        case "downloading": return "Downloading \(Int(item.percent ?? 0))%"
        case "tagging": return "Adding tags"
        case "lyrics": return "Finding lyrics"
        case "syncing": return "Timing lyrics"
        case "embedding": return "Saving lyrics"
        case "done": return "On this iPhone"
        case "cancelled": return "Cancelled on your PC"
        case "gone": return "Removed from the PC queue"
        default: return "Failed on your PC"
        }
    }

    private func row(_ result: PCResult) -> some View {
        HStack(spacing: 12) {
            AsyncImage(url: result.cover.flatMap(URL.init(string:))) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                LinearGradient(colors: Theme.sleeve, startPoint: .topLeading, endPoint: .bottomTrailing)
            }
            .frame(width: 48, height: 48)
            .clipShape(.rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(result.title).lineLimit(1)
                Text([result.artist, result.detail].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(Theme.soft)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button {
                Task { await link.download(result) }
            } label: {
                Image(systemName: "arrow.down.circle")
                    .font(.title2)
                    .frame(width: 44, height: 44)
            }
            .disabled(link.busy)
            .accessibilityLabel("Download \(result.title)")
        }
    }

    private func suggest() async {
        let plays = Dictionary(grouping: PlayHistory.all, by: \.song).mapValues(\.count)
        var weights: [String: Int] = [:]
        for track in tracks where !track.artist.isEmpty {
            weights[track.artist, default: 0] += 1 + plays[track.id.lastPathComponent, default: 0]
        }
        let artists = weights.sorted { $0.value > $1.value }.prefix(6).map(\.key)
        await link.suggest(artists: Array(artists), have: tracks.map(\.title))
    }
}
