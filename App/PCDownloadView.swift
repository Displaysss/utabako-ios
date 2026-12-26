import SwiftUI

struct PCDownloadView: View {
    let player: SongPlayer
    private let link = PCLink.shared
    @State private var text = ""

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                if link.paired {
                    search
                } else {
                    Text("Pair with your PC first, under Get songs from my PC.")
                        .foregroundStyle(Theme.soft)
                        .multilineTextAlignment(.center)
                }
                if !link.status.isEmpty {
                    Text(link.status)
                        .font(.footnote)
                        .foregroundStyle(Theme.soft)
                        .multilineTextAlignment(.center)
                }
                if !link.downloads.isEmpty {
                    downloads
                }
                ForEach(link.results) { result in
                    row(result)
                }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .background { MusicBoxBackground() }
        .navigationTitle("Download songs")
        .task {
            while !Task.isCancelled {
                await link.poll(player: player)
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private var search: some View {
        HStack {
            TextField("Song, artist or YouTube link", text: $text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .onSubmit(run)
                .padding(14)
                .glassEffect(in: .rect(cornerRadius: 18))
            Button(action: run) {
                Image(systemName: "magnifyingglass").frame(width: 30, height: 30)
            }
            .buttonStyle(.glass)
            .disabled(link.busy)
            .accessibilityLabel("Search")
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
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(result.title).lineLimit(1)
                Text([result.artist, result.detail].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(Theme.soft)
                    .lineLimit(1)
            }
            Spacer()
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
        .frame(minHeight: 52)
    }

    private func run() {
        let wanted = text.trimmingCharacters(in: .whitespaces)
        guard !wanted.isEmpty else { return }
        Task { await link.search(wanted) }
    }
}
