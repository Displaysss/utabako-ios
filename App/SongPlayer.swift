import AppIntents
import AVFoundation
import Observation
import UIKit
import WidgetKit

@MainActor @Observable
final class SongPlayer {
    static let shared = SongPlayer()

    private(set) var song = SongInfo()
    private(set) var current = LyricLine(time: 0)
    private(set) var isPlaying = false
    private(set) var message = "Add songs from the menu"
    private(set) var position = 0.0
    private(set) var duration = 0.0
    private(set) var favorites = Set(UserDefaults.standard.stringArray(forKey: "favorites") ?? [])
    private(set) var fileName = ""
    private(set) var video: URL?
    private(set) var sleepMinutes = 0
    private(set) var loop = UserDefaults.standard.string(forKey: "loop") ?? "all"
    private(set) var library: [Track] = []
    private(set) var upcoming: [URL] = []
    private(set) var songOffset = 0.0
    var lyricsOffset: Double {
        UserDefaults.standard.double(forKey: "offset") + songOffset
    }
    @ObservationIgnored private var trackCache: [URL: (stamp: String, track: Track)] = [:]
    @ObservationIgnored private var request = 0
    @ObservationIgnored private var loading = false
    @ObservationIgnored private var resumeAfterInterruption = false
    @ObservationIgnored var autoAdvance = true {
        didSet { applyLoop() }
    }
    @ObservationIgnored private var sleepEnd: Date?
    @ObservationIgnored private var audio: EQPlayer?
    @ObservationIgnored private var outgoing: EQPlayer?
    @ObservationIgnored private var files: [URL] = []
    @ObservationIgnored private var index = 0
    @ObservationIgnored private var queue: [String]? {
        didSet { UserDefaults.standard.set(queue, forKey: "queue") }
    }
    @ObservationIgnored private var counted = false
    @ObservationIgnored private var heard = 0.0
    @ObservationIgnored private var startedAt: Date?
    @ObservationIgnored private var scrobbled = false
    @ObservationIgnored private var heardFrom: (song: String, time: Double)?
    @ObservationIgnored private var unsaved = 0.0
    @ObservationIgnored private var wantsPlay = false
    @ObservationIgnored private var upNext: [NowSnapshot.Song] = []
    @ObservationIgnored private var following = false

    private init() {
        let center = NotificationCenter.default
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { note in
            let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            Task { @MainActor in SongPlayer.shared.interrupted(type: type, options: options) }
        }
        center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { note in
            let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            Task { @MainActor in SongPlayer.shared.routeChanged(reason) }
        }
    }

    private func interrupted(type: UInt?, options: UInt) {
        guard let type, let kind = AVAudioSession.InterruptionType(rawValue: type) else { return }
        if kind == .began {
            stopOutgoing()
            resumeAfterInterruption = wantsPlay
            wantsPlay = false
            isPlaying = false
            refresh()
        } else if resumeAfterInterruption && AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume) {
            resumeAfterInterruption = false
            start()
            refresh()
        }
    }

    private func routeChanged(_ reason: UInt?) {
        if reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
            pause()
        }
    }

    static func prepareAudio() throws {
        try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, policy: .longFormAudio)
    }

    func pause() {
        wantsPlay = false
        isPlaying = false
        resumeAfterInterruption = false
        stopOutgoing()
        audio?.pause()
        refresh()
    }

    func restore() async {
        guard audio == nil, !loading else { return }
        queue = UserDefaults.standard.stringArray(forKey: "queue")
        scan()
        if files.isEmpty {
            queue = nil
            scan()
        }
        let last = UserDefaults.standard.string(forKey: "lastSong")
        index = files.firstIndex { $0.lastPathComponent == last } ?? index
        await load()
    }

    func importSongs(_ result: Result<[URL], any Error>) async {
        do {
            var failed: String?
            for url in try result.get() {
                let access = url.startAccessingSecurityScopedResource()
                defer {
                    if access { url.stopAccessingSecurityScopedResource() }
                }
                do {
                    let target = URL.documentsDirectory.appending(path: url.lastPathComponent)
                    try Data(contentsOf: url).write(to: target, options: .atomic)
                } catch {
                    failed = error.localizedDescription
                }
            }
            await refreshSongs()
            if let failed {
                message = "Import failed: \(failed)"
            }
        } catch {
            message = "Import failed: \(error.localizedDescription)"
        }
    }

    func refreshSongs() async {
        await tracks()
        scan()
        if audio == nil {
            await load()
        } else {
            await loadUpNext()
            refresh()
        }
    }

    func perform(_ action: String) async {
        await restore()
        switch action {
        case "next": await skip(1)
        case "previous": await skip(-1)
        case "toggle": toggle()
        case "play": setPlaying(true)
        case "pause": setPlaying(false)
        default:
            if action.hasPrefix("seek:"), let time = Double(action.dropFirst(5)) {
                seek(to: time)
            } else if action.hasPrefix("jump:"), let step = Int(action.dropFirst(5)) {
                await skip(step)
                if !isPlaying {
                    toggle()
                }
            } else if action.hasPrefix("mix:") {
                let mixes = Mix.build(from: allSongs(), plays: PlayHistory.all)
                if let mix = mixes.first(where: { $0.name == String(action.dropFirst(4)) }) {
                    await play(queue: mix.songs)
                }
            }
        }
        Task { await follow() }
    }

    func skip(_ step: Int) async {
        guard !files.isEmpty else { return }
        audio?.stop()
        index = (index + step + files.count) % files.count
        await load()
    }

    func toggle() {
        if loading {
            wantsPlay.toggle()
            isPlaying = wantsPlay
            return
        }
        guard let audio else { return }
        if audio.isPlaying {
            stopOutgoing()
            audio.pause()
            wantsPlay = false
            isPlaying = false
        } else {
            start()
        }
        refresh()
    }

    private func start() {
        guard let audio else { return }
        do {
            try Self.prepareAudio()
            try AVAudioSession.sharedInstance().setActive(true)
            wantsPlay = audio.play()
        } catch {
            wantsPlay = false
            message = "Could not play: \(error.localizedDescription)"
        }
        isPlaying = audio.isPlaying
        NowPlaying.connect { action in await SongPlayer.shared.perform(action) }
    }

    func setPlaying(_ playing: Bool) {
        if !playing && !loading {
            pause()
        } else if playing != isPlaying {
            toggle()
        }
    }

    func seek(to time: Double) {
        guard let audio else { return }
        audio.currentTime = min(max(time, 0), audio.duration)
        position = audio.currentTime
        refresh()
    }

    func reloadLyrics() async {
        guard files.indices.contains(index) else { return }
        do {
            song.lines = try await SongInfo.read(files[index]).lines
            current = LyricLine(time: -1)
        } catch {
            message = "Could not reload lyrics: \(error.localizedDescription)"
        }
    }

    func reloadTags() async {
        guard files.indices.contains(index) else { return }
        do {
            song = try await SongInfo.read(files[index])
            if song.title == "Test song" {
                song.title = files[index].deletingPathExtension().lastPathComponent
            }
            refresh()
        } catch {
            message = "Could not reload the song: \(error.localizedDescription)"
        }
    }

    private func clip(for song: String) -> URL? {
        ["mp4", "mov", "m4v"]
            .map { URL.documentsDirectory.appending(path: "\(song).mv.\($0)") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    func setVideo(_ result: Result<URL, any Error>) {
        guard !fileName.isEmpty else { return }
        do {
            let url = try result.get()
            let access = url.startAccessingSecurityScopedResource()
            defer {
                if access { url.stopAccessingSecurityScopedResource() }
            }
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            removeVideo()
            let target = URL.documentsDirectory.appending(path: "\(fileName).mv.\(url.pathExtension.lowercased())")
            try data.write(to: target, options: .atomic)
            video = clip(for: fileName)
        } catch {
            message = "Could not add the clip: \(error.localizedDescription)"
        }
    }

    func removeVideo() {
        guard let old = video else { return }
        do {
            try FileManager.default.removeItem(at: old)
            video = nil
        } catch {
            message = "Could not remove the clip: \(error.localizedDescription)"
        }
    }

    func applyEQ() {
        audio?.applyEQ()
        outgoing?.applyEQ()
    }

    private var songOffsets: [String: Double] {
        UserDefaults.standard.dictionary(forKey: "songOffsets") as? [String: Double] ?? [:]
    }

    func setSongOffset(_ value: Double) {
        guard !fileName.isEmpty else { return }
        songOffset = (min(max(value, -10), 10) * 10).rounded() / 10
        var saved = songOffsets
        saved[fileName] = songOffset == 0 ? nil : songOffset
        UserDefaults.standard.set(saved, forKey: "songOffsets")
        current = LyricLine(time: -1)
        refresh()
    }

    func cycleLoop() {
        loop = loop == "off" ? "all" : loop == "all" ? "one" : "off"
        UserDefaults.standard.set(loop, forKey: "loop")
        applyLoop()
    }

    private func applyLoop() {
        audio?.numberOfLoops = loop == "one" && autoAdvance ? -1 : 0
    }

    func setSleep(_ minutes: Int) {
        sleepMinutes = minutes
        sleepEnd = minutes > 0 ? Date().addingTimeInterval(Double(minutes) * 60) : nil
    }

    func follow() async {
        guard !following else { return }
        following = true
        defer { following = false }
        while !Task.isCancelled {
            if let end = sleepEnd, Date() >= end {
                setSleep(0)
                if isPlaying {
                    pause()
                }
            }
            if outgoing?.isPlaying == false {
                stopOutgoing()
            }
            if !loading, let audio, case let fade = crossfadeLength(audio), fade > 0 {
                index = (index + 1) % files.count
                await load(fade: fade)
            }
            if !loading, let audio {
                let ended = wantsPlay && !audio.isPlaying && audio.currentTime == 0
                if ended && autoAdvance && !(loop == "off" && index == files.count - 1) {
                    await skip(1)
                } else {
                    if ended && autoAdvance {
                        wantsPlay = false
                    }
                    if isPlaying != audio.isPlaying {
                        isPlaying = audio.isPlaying
                        refresh()
                    }
                    position = audio.currentTime
                    listen(audio)
                    if !counted && audio.isPlaying && audio.currentTime >= 30 {
                        counted = true
                        PlayHistory.add(fileName)
                    }
                    let next = song.lines.last { $0.time <= audio.currentTime + 0.3 + lyricsOffset } ?? LyricLine(time: -1)
                    if next.time != current.time {
                        current = next
                        refresh()
                    }
                }
            }
            if !loading, let audio {
                updateWidget(audio)
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    private func listen(_ audio: EQPlayer) {
        let time = audio.currentTime
        if audio.isPlaying, let from = heardFrom, from.song == fileName, time > from.time, time - from.time < 5 {
            unsaved += time - from.time
            heard += time - from.time
            if startedAt == nil {
                startedAt = Date().addingTimeInterval(-time)
            }
            scrobbleIfHeard(audio)
        }
        if let from = heardFrom, from.song == fileName, from.time > audio.duration - 2, time < 2 {
            resetScrobble()
        }
        heardFrom = (fileName, time)
        if unsaved >= 10 || (!audio.isPlaying && unsaved > 0) {
            ListenTime.add(unsaved)
            unsaved = 0
        }
    }

    private func scrobbleIfHeard(_ audio: EQPlayer) {
        guard !scrobbled, let startedAt, audio.duration > 30, heard >= min(audio.duration / 2, 240) else { return }
        scrobbled = true
        let artist = song.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !artist.isEmpty else { return }
        Scrobbler.shared.add(Listen(artist: artist, track: song.title, album: song.album,
                                    started: Int(startedAt.timeIntervalSince1970), duration: Int(audio.duration)))
    }

    private func resetScrobble() {
        heard = 0
        startedAt = nil
        scrobbled = false
    }

    @discardableResult
    func tracks() async -> [Track] {
        var list: [Track] = []
        for url in allSongs() {
            let stamp = [url, SongInfo.tagsFile(for: url.lastPathComponent), SongInfo.coverFile(for: url.lastPathComponent)]
                .map { "\((try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate?.timeIntervalSince1970 ?? 0)" }
                .joined(separator: " ")
            if let cached = trackCache[url], cached.stamp == stamp {
                list.append(cached.track)
                continue
            }
            let info = try? await SongInfo.read(url)
            let name = url.deletingPathExtension().lastPathComponent
            let title = info.map { $0.title == "Test song" ? name : $0.title } ?? name
            let track = Track(id: url, title: title, artist: info?.artist ?? "", art: thumbnail(info?.cover, side: 156, limit: 20000),
                              added: (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast,
                              search: SongSearch.index([title, info?.artist ?? "", info?.album ?? ""]),
                              album: info?.album ?? "")
            trackCache[url] = (stamp, track)
            list.append(track)
        }
        let changed = library.map(\.id) != list.map(\.id)
        library = list
        if changed {
            UtabakoShortcuts.updateAppShortcutParameters()
        }
        return list
    }

    var isFavorite: Bool {
        favorites.contains(fileName)
    }

    func toggleFavorite() {
        guard !fileName.isEmpty else { return }
        favorites.formSymmetricDifference([fileName])
        UserDefaults.standard.set(Array(favorites), forKey: "favorites")
    }

    func play(queue urls: [URL]) async {
        guard !urls.isEmpty else { return }
        audio?.stop()
        queue = urls.map(\.lastPathComponent)
        files = []
        index = 0
        scan()
        wantsPlay = true
        await load()
    }

    func play(_ url: URL) async {
        queue = nil
        scan()
        guard let found = files.firstIndex(of: url) else { return }
        audio?.stop()
        index = found
        wantsPlay = true
        await load()
    }

    func setUpcoming(_ coming: [URL]) async {
        guard files.indices.contains(index) else { return }
        files = Array(files[...index]) + coming
        queue = files.map(\.lastPathComponent)
        await loadUpNext()
        refresh()
    }

    func enqueue(_ url: URL, next: Bool) async {
        guard files.indices.contains(index) else { return }
        let current = files[index]
        guard url != current else { return }
        var played = Array(files[..<index])
        var coming = Array(files[(index + 1)...])
        played.removeAll { $0 == url }
        coming.removeAll { $0 == url }
        coming.insert(url, at: next ? 0 : coming.count)
        files = played + [current]
        index = played.count
        await setUpcoming(coming)
    }

    func delete(all urls: Set<URL>) async {
        for url in urls.sorted(by: { a, _ in a.lastPathComponent != fileName }) {
            await delete(url)
        }
    }

    func delete(_ url: URL) async {
        let wasCurrent = files.indices.contains(index) && files[index] == url
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            message = "Could not delete: \(error.localizedDescription)"
            return
        }
        try? FileManager.default.removeItem(at: SongInfo.tagsFile(for: url.lastPathComponent))
        try? FileManager.default.removeItem(at: SongInfo.coverFile(for: url.lastPathComponent))
        try? FileManager.default.removeItem(at: SongInfo.timingFile(for: url.lastPathComponent))
        if let old = clip(for: url.lastPathComponent) {
            try? FileManager.default.removeItem(at: old)
        }
        PlaylistStore.shared.forget(url.lastPathComponent)
        var offsets = songOffsets
        offsets[url.lastPathComponent] = nil
        UserDefaults.standard.set(offsets, forKey: "songOffsets")
        trackCache[url] = nil
        library.removeAll { $0.id == url }
        scan()
        if files.isEmpty {
            queue = nil
            scan()
        }
        if wasCurrent {
            stopOutgoing()
            audio?.stop()
            audio = nil
            wantsPlay = false
            isPlaying = false
            song = SongInfo()
            fileName = ""
            video = nil
            current = LyricLine(time: -1)
            position = 0
            duration = 0
            await load()
            if audio == nil {
                WidgetFeed.clear()
            }
        } else {
            await loadUpNext()
            refresh()
        }
    }

    private func refresh() {
        guard let audio else { return }
        FloatingLyrics.shared.update(title: song.title, lyric: current, playing: audio.isPlaying)
        updateWidget(audio)
        NowPlaying.show(song, current, elapsed: audio.currentTime, duration: audio.duration, playing: audio.isPlaying)
    }

    private func updateWidget(_ audio: EQPlayer) {
        let settings = UserDefaults.standard
        let offset = lyricsOffset
        let shows = settings.string(forKey: "lyrics") ?? "both"
        let accent = WidgetFeed.accent()
        let stamp = song.lines.reduce(0) { $0 + $1.time }
        let key = [fileName, song.title, song.artist, "\(audio.isPlaying)", "\(offset)", shows, "\(accent)",
                   "\(song.lines.count) \(stamp)", "\(song.cover?.count ?? 0)", upNext.map(\.title).joined(separator: "/")]
            .joined(separator: "|")
        do {
            try WidgetFeed.write(key: key, position: audio.currentTime, playing: audio.isPlaying) {
                let mixes = Mix.build(from: allSongs(), plays: PlayHistory.all).filter { !$0.songs.isEmpty }
                return NowSnapshot(
                    title: song.title, artist: song.artist, isPlaying: audio.isPlaying,
                    cover: thumbnail(song.cover, side: 330, limit: 60000),
                    position: audio.currentTime, duration: audio.duration, savedAt: Date(),
                    offset: offset, shows: shows, accent: accent,
                    lines: song.lines.map { NowSnapshot.Line(time: $0.time, line: $0.line, romaji: $0.romaji) },
                    upNext: upNext,
                    mixes: mixes.prefix(4).map { NowSnapshot.Mix(name: $0.name, colors: $0.colors) })
            }
        } catch {
            message = "Could not update the widget: \(error.localizedDescription)"
        }
    }

    func allSongs() -> [URL] {
        let found = (try? FileManager.default.contentsOfDirectory(at: .documentsDirectory, includingPropertiesForKeys: nil)) ?? []
        return found
            .filter { ["m4a", "mp3", "aac", "wav"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func scan() {
        let playing = files.indices.contains(index) ? files[index] : nil
        files = allSongs()
        if let queue {
            files = queue.compactMap { name in files.first { $0.lastPathComponent == name } }
        }
        index = playing.flatMap { files.firstIndex(of: $0) } ?? min(index, max(files.count - 1, 0))
    }

    private func stopOutgoing() {
        outgoing?.stop()
        outgoing = nil
        audio?.volume = 1
    }

    private func crossfadeLength(_ audio: EQPlayer) -> Double {
        let seconds = UserDefaults.standard.double(forKey: "crossfade")
        let last = loop == "off" && index == files.count - 1
        guard seconds > 0, autoAdvance, wantsPlay, audio.isPlaying, loop != "one", !last,
              files.count > 1, audio.duration > seconds * 2 else { return 0 }
        let left = audio.duration - audio.currentTime
        return left <= seconds ? left : 0
    }

    private func load(fade: Double = 0) async {
        guard files.indices.contains(index) else { return }
        request += 1
        let mine = request
        let url = files[index]
        loading = true
        do {
            var info = try await SongInfo.read(url)
            guard mine == request else { return }
            if info.title == "Test song" {
                info.title = url.deletingPathExtension().lastPathComponent
            }
            let next = try EQPlayer(contentsOf: url)
            stopOutgoing()
            if fade > 0, wantsPlay, audio?.isPlaying == true {
                outgoing = audio
                next.volume = 0
            } else {
                audio?.stop()
            }
            audio = next
            applyLoop()
            song = info
            duration = next.duration
            fileName = url.lastPathComponent
            songOffset = songOffsets[fileName] ?? 0
            counted = false
            resetScrobble()
            UserDefaults.standard.set(fileName, forKey: "lastSong")
            video = clip(for: fileName)
            position = 0
            current = LyricLine(time: -1)
            loading = false
            if wantsPlay {
                start()
                if let old = outgoing {
                    next.setVolume(1, fadeDuration: fade)
                    old.setVolume(0, fadeDuration: fade)
                }
            } else {
                isPlaying = false
            }
            refresh()
            await loadUpNext()
            guard mine == request else { return }
            refresh()
        } catch {
            guard mine == request else { return }
            loading = false
            stopOutgoing()
            audio?.stop()
            audio = nil
            wantsPlay = false
            isPlaying = false
            message = "Could not read the song: \(error.localizedDescription)"
        }
    }

    private func loadUpNext() async {
        upcoming = Array(files.dropFirst(index + 1))
        var found: [NowSnapshot.Song] = []
        let count = min(3, files.count - 1)
        if count > 0 {
            let coming = (1...count).map { files[(index + $0) % files.count] }
            for url in coming {
                let info = try? await SongInfo.read(url)
                let name = url.deletingPathExtension().lastPathComponent
                let title = info.map { $0.title == "Test song" ? name : $0.title } ?? name
                found.append(NowSnapshot.Song(title: title, artist: info?.artist ?? "",
                                              cover: thumbnail(info?.cover, side: 96, limit: 6000)))
            }
        }
        upNext = found
    }

    private func thumbnail(_ data: Data?, side: CGFloat, limit: Int) -> Data? {
        guard let data, let image = UIImage(data: data) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: side, height: side)
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        for quality in [0.6, 0.4, 0.25, 0.1, 0.01] {
            if let jpeg = small.jpegData(compressionQuality: quality), jpeg.count <= limit {
                return jpeg
            }
        }
        return nil
    }
}
