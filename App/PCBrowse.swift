import SwiftUI

struct PCBrowse<Shelf: View>: View {
    let player: SongPlayer
    let tracks: [Track]
    private let shelf: () -> Shelf
    private let link = PCLink.shared
    @State private var text = ""
    @State private var albumsOnly = false
    @State private var opened: PCResult?
    @State private var albumSongs: [PCResult] = []
    @State private var albumProblem = ""
    @State private var albumLoading = false
    @State private var allTop = false
    @State private var ownedArtists: [String: [String]] = [:]

    init(player: SongPlayer, tracks: [Track] = [], @ViewBuilder shelf: @escaping () -> Shelf) {
        self.player = player
        self.tracks = tracks
        self.shelf = shelf
    }

    private var wanted: String {
        text.trimmingCharacters(in: .whitespaces)
    }

    var body: some View {
        LazyVStack(spacing: 12) {
            content
        }
        .sheet(item: $opened) { albumSheet($0) }
        .task(id: link.online) {
            if link.top.isEmpty || (link.online && link.releases.isEmpty) {
                await link.loadHome()
            }
            if link.suggestions.isEmpty || (link.online && link.suggestions.first?.id.hasPrefix("itunes-") == true) {
                await suggest()
            }
        }
        .task(id: "\(albumsOnly) \(wanted)") {
            guard !wanted.isEmpty else {
                link.clearResults()
                return
            }
            do {
                try await Task.sleep(for: .milliseconds(300))
            } catch {
                return
            }
            await link.find(wanted, albumsOnly: albumsOnly)
        }
        .task {
            while !Task.isCancelled {
                await link.sync(player: player, always: true)
                try? await Task.sleep(for: .seconds(3))
            }
        }
        .task(id: tracks.count) {
            ownedArtists = Dictionary(grouping: tracks) { PCResult.key($0.title) }
                .mapValues { $0.map { PCResult.key($0.artist) }.filter { !$0.isEmpty } }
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
        if !link.online {
            Text(link.paired ? "Your PC isn't connected. Songs you pick will download when it is."
                             : "Pair with your PC in Settings. Songs you pick will wait until then.")
                .font(.footnote)
                .foregroundStyle(Theme.soft)
                .multilineTextAlignment(.center)
        }
        if !wanted.isEmpty && link.online {
            Picker("Search for", selection: $albumsOnly) {
                Text("Songs").tag(false)
                Text("Albums").tag(true)
            }
            .pickerStyle(.segmented)
        }
        if !link.status.isEmpty {
            Text(link.status)
                .font(.footnote)
                .foregroundStyle(Theme.soft)
                .multilineTextAlignment(.center)
        }
        if !link.downloads.isEmpty || !link.waiting.isEmpty {
            downloads
        }
        if wanted.isEmpty {
            shelf()
            if !link.top.isEmpty {
                topSongs
            }
            if link.online && !link.releases.isEmpty {
                newReleases
            }
            let fresh = link.suggestions.filter { !owned($0) }
            if !link.suggestions.isEmpty {
                HStack {
                    Text("Songs for you").font(.headline)
                    Spacer()
                    Button("Refresh") { Task { await suggest() } }
                        .font(.footnote)
                }
                if !link.suggestedFrom.isEmpty {
                    Text("Based on \(link.suggestedFrom.prefix(3).joined(separator: ", "))")
                        .font(.caption)
                        .foregroundStyle(Theme.soft)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(fresh) { row($0) }
            }
        } else if albumsOnly && link.online {
            ForEach(link.albums) { albumRow($0) }
        } else {
            ForEach(link.results) { row($0) }
        }
    }

    @ViewBuilder private var topSongs: some View {
        HStack {
            Text("Top songs").font(.headline)
            Spacer()
            if link.top.count > 3 {
                Button(allTop ? "Show less" : "See all") { allTop.toggle() }
                    .font(.footnote)
            }
        }
        ForEach(Array(link.top.prefix(allTop ? link.top.count : 3).enumerated()), id: \.element.id) { place, result in
            HStack(spacing: 10) {
                Text("\(place + 1)")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 22)
                row(result)
            }
        }
    }

    @ViewBuilder private var newReleases: some View {
        Text("New releases")
            .font(.headline)
            .frame(maxWidth: .infinity, alignment: .leading)
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: 12) {
                ForEach(link.releases) { album in
                    Button {
                        open(album)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            cover(album, side: 104, corner: 20)
                            Text(album.title).font(.system(size: 13, weight: .semibold, design: .rounded))
                            Text(Credit.clean(album.artist)).font(.caption).foregroundStyle(Theme.soft)
                        }
                        .lineLimit(1)
                        .frame(width: 104, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func open(_ album: PCResult) {
        albumSongs = []
        albumProblem = ""
        albumLoading = true
        opened = album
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
            ForEach(link.waiting) { item in
                waitingRow(item)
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

    private func waitingRow(_ item: PCWaiting) -> some View {
        HStack {
            Button {
                guard !item.note.isEmpty else { return }
                albumsOnly = false
                text = "\(item.song.title) \(item.song.artist)"
                link.drop(item)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.song.title).lineLimit(1)
                    Text(item.note.isEmpty ? "Waiting for your PC" : item.note)
                        .font(.caption)
                        .foregroundStyle(item.note.isEmpty ? Theme.soft : .orange)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Button("Remove \(item.song.title)", systemImage: "xmark") { link.drop(item) }
                .labelStyle(.iconOnly)
                .foregroundStyle(Theme.soft)
                .frame(width: 44, height: 44)
        }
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

    private func cover(_ result: PCResult, side: CGFloat = 48, corner: CGFloat = 12) -> some View {
        AsyncImage(url: result.cover.flatMap(URL.init(string:))) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            LinearGradient(colors: Theme.sleeve, startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .frame(width: side, height: side)
        .clipShape(.rect(cornerRadius: corner))
    }

    private func albumRow(_ album: PCResult) -> some View {
        Button {
            open(album)
        } label: {
            HStack(spacing: 12) {
                cover(album)
                VStack(alignment: .leading, spacing: 2) {
                    Text(album.title).lineLimit(1)
                    Text([Credit.clean(album.artist), album.detail].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(Theme.soft)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Theme.soft)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func albumSheet(_ album: PCResult) -> some View {
        let missing = albumSongs.filter { !owned($0) }
        return NavigationStack {
            ScrollView {
                LazyVStack(spacing: 12) {
                    if albumLoading {
                        ProgressView()
                    } else if !albumProblem.isEmpty {
                        Text(albumProblem).foregroundStyle(.orange)
                    } else if albumSongs.isEmpty {
                        Text("No songs can be downloaded from this album.").foregroundStyle(Theme.soft)
                    } else {
                        Button(missing.isEmpty ? "All on this iPhone" : "Download \(missing.count) of \(albumSongs.count)",
                               systemImage: "arrow.down.circle") {
                            Task { await link.download(all: missing) }
                        }
                        .buttonStyle(.glassProminent)
                        .disabled(missing.isEmpty || link.busy)
                        if !link.status.isEmpty {
                            Text(link.status)
                                .font(.footnote)
                                .foregroundStyle(Theme.soft)
                        }
                        ForEach(albumSongs) { row($0) }
                    }
                }
                .padding()
            }
            .navigationTitle(album.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button("Done") { opened = nil }
            }
            .task(id: album.id) {
                do {
                    albumSongs = try await link.tracks(of: album)
                } catch {
                    albumProblem = error.localizedDescription
                }
                albumLoading = false
            }
        }
        .fontDesign(.rounded)
    }

    private func row(_ result: PCResult) -> some View {
        HStack(spacing: 12) {
            cover(result)
            VStack(alignment: .leading, spacing: 2) {
                Text(result.title).lineLimit(1)
                Text([Credit.clean(result.artist), result.detail].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(Theme.soft)
                    .lineLimit(1)
                if owned(result) {
                    Label("On this iPhone", systemImage: "checkmark.circle.fill")
                        .font(.caption2)
                        .foregroundStyle(Theme.soft)
                }
            }
            Spacer(minLength: 0)
            Button {
                Task { await link.download(result) }
            } label: {
                Image(systemName: link.waiting.contains { $0.id == result.id } ? "clock" : "arrow.down.circle")
                    .font(.title2)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Download \(result.title)")
        }
    }

    private func owned(_ result: PCResult) -> Bool {
        let artist = PCResult.key(result.artist)
        return ownedArtists[PCResult.key(result.title)]?.contains {
            artist.contains($0) || $0.contains(artist)
        } ?? false
    }

    private func suggest() async {
        await link.suggest(artists: Taste.artists(tracks: tracks, plays: PlayHistory.all), have: tracks.map(\.title))
    }
}

extension PCBrowse where Shelf == EmptyView {
    init(player: SongPlayer, tracks: [Track] = []) {
        self.init(player: player, tracks: tracks) { EmptyView() }
    }
}
