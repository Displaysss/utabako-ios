import AppIntents

struct SongEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Song"
    static let defaultQuery = SongQuery()

    let id: String
    let title: String
    let artist: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(artist)")
    }
}

struct SongQuery: EntityStringQuery {
    @MainActor private func find(_ wanted: (Track) -> Bool) async -> [SongEntity] {
        await SongPlayer.shared.tracks()
            .filter(wanted)
            .sorted { $0.added > $1.added }
            .map { SongEntity(id: $0.id.lastPathComponent, title: $0.title, artist: $0.artist) }
    }

    @MainActor func entities(for identifiers: [String]) async throws -> [SongEntity] {
        await find { identifiers.contains($0.id.lastPathComponent) }
    }

    @MainActor func entities(matching string: String) async throws -> [SongEntity] {
        await find { $0.matches(string) }
    }

    @MainActor func suggestedEntities() async throws -> [SongEntity] {
        Array(await find { _ in true }.prefix(100))
    }
}

struct ArtistEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Artist"
    static let defaultQuery = ArtistQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

struct ArtistQuery: EntityStringQuery {
    @MainActor private func all() async -> [ArtistEntity] {
        let tracks = await SongPlayer.shared.tracks()
        return Taste.artists(tracks: tracks, plays: PlayHistory.all, limit: tracks.count)
            .map { ArtistEntity(id: SongSearch.fold($0), name: $0) }
    }

    @MainActor func entities(for identifiers: [String]) async throws -> [ArtistEntity] {
        await all().filter { identifiers.contains($0.id) }
    }

    @MainActor func entities(matching string: String) async throws -> [ArtistEntity] {
        let words = SongSearch.fold(string).split(whereSeparator: \.isWhitespace)
        return await all().filter { artist in
            let index = SongSearch.index([artist.name])
            return words.allSatisfy { index.contains($0) || SongSearch.near(String($0), in: index) }
        }
    }

    @MainActor func suggestedEntities() async throws -> [ArtistEntity] {
        Array(await all().prefix(50))
    }
}

struct PlaylistEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Playlist"
    static let defaultQuery = PlaylistQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

struct PlaylistQuery: EntityStringQuery {
    @MainActor private func all() -> [PlaylistEntity] {
        PlaylistStore.shared.lists.map { PlaylistEntity(id: $0.id.uuidString, name: $0.name) }
    }

    @MainActor func entities(for identifiers: [String]) async throws -> [PlaylistEntity] {
        all().filter { identifiers.contains($0.id) }
    }

    @MainActor func entities(matching string: String) async throws -> [PlaylistEntity] {
        all().filter { SongSearch.fold($0.name).contains(SongSearch.fold(string)) }
    }

    @MainActor func suggestedEntities() async throws -> [PlaylistEntity] {
        all()
    }
}

struct NothingToPlay: Error, CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource {
        "There are no songs to play there."
    }
}

@MainActor
private func playSongs(_ songs: [URL]) async throws {
    guard !songs.isEmpty else { throw NothingToPlay() }
    let player = SongPlayer.shared
    await player.restore()
    await player.play(queue: songs)
    Task { await player.follow() }
}

struct PlaySongIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play song"

    @Parameter(title: "Song") var song: SongEntity

    @MainActor func perform() async throws -> some IntentResult {
        let all = SongPlayer.shared.allSongs()
        guard let first = all.firstIndex(where: { $0.lastPathComponent == song.id }) else { throw NothingToPlay() }
        try await playSongs(Array(all[first...]) + all[..<first])
        return .result()
    }
}

struct PlayArtistIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play artist"

    @Parameter(title: "Artist") var artist: ArtistEntity

    @MainActor func perform() async throws -> some IntentResult {
        let tracks = await SongPlayer.shared.tracks()
        try await playSongs(tracks.filter { Credit.names($0.artist).contains { SongSearch.fold($0) == artist.id } }.map(\.id))
        return .result()
    }
}

struct PlayPlaylistIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play playlist"

    @Parameter(title: "Playlist") var playlist: PlaylistEntity

    @MainActor func perform() async throws -> some IntentResult {
        let names = PlaylistStore.shared.lists.first { $0.id.uuidString == playlist.id }?.songs ?? []
        let all = SongPlayer.shared.allSongs()
        try await playSongs(names.compactMap { name in all.first { $0.lastPathComponent == name } })
        return .result()
    }
}

struct ResumeIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Resume music"

    @MainActor func perform() async throws -> some IntentResult {
        await SongPlayer.shared.perform("play")
        return .result()
    }
}

struct PauseIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Pause music"

    @MainActor func perform() async throws -> some IntentResult {
        await SongPlayer.shared.perform("pause")
        return .result()
    }
}

struct SkipIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Skip song"

    @MainActor func perform() async throws -> some IntentResult {
        await SongPlayer.shared.perform("next")
        return .result()
    }
}

struct PreviousIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Previous song"

    @MainActor func perform() async throws -> some IntentResult {
        await SongPlayer.shared.perform("previous")
        return .result()
    }
}

struct UtabakoShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: PlaySongIntent(),
                    phrases: ["Play \(\.$song) in \(.applicationName)", "Play a song in \(.applicationName)"],
                    shortTitle: "Play song", systemImageName: "music.note")
        AppShortcut(intent: PlayArtistIntent(),
                    phrases: ["Play songs by \(\.$artist) in \(.applicationName)", "Play an artist in \(.applicationName)"],
                    shortTitle: "Play artist", systemImageName: "music.mic")
        AppShortcut(intent: PlayPlaylistIntent(),
                    phrases: ["Play my \(\.$playlist) playlist in \(.applicationName)", "Play a playlist in \(.applicationName)"],
                    shortTitle: "Play playlist", systemImageName: "music.note.list")
        AppShortcut(intent: ResumeIntent(), phrases: ["Resume \(.applicationName)"],
                    shortTitle: "Resume", systemImageName: "play.fill")
        AppShortcut(intent: PauseIntent(), phrases: ["Pause \(.applicationName)"],
                    shortTitle: "Pause", systemImageName: "pause.fill")
        AppShortcut(intent: SkipIntent(), phrases: ["Skip song in \(.applicationName)"],
                    shortTitle: "Skip", systemImageName: "forward.fill")
        AppShortcut(intent: PreviousIntent(), phrases: ["Previous song in \(.applicationName)"],
                    shortTitle: "Previous", systemImageName: "backward.fill")
    }
}
