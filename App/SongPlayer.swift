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
    private(set) var library: [Track] = []
    @ObservationIgnored private var trackCache: [URL: (stamp: String, track: Track)] = [:]
    @ObservationIgnored private var request = 0
    @ObservationIgnored private var loading = false
    @ObservationIgnored private var resumeAfterInterruption = false
    @ObservationIgnored var autoAdvance = true
    @ObservationIgnored private var sleepEnd: Date?
    @ObservationIgnored private var audio: AVAudioPlayer?
    @ObservationIgnored private var files: [URL] = []
    @ObservationIgnored private var index = 0
    @ObservationIgnored private var queue: [String]? {
        didSet { UserDefaults.standard.set(queue, forKey: "queue") }
    }
    @ObservationIgnored private var counted = false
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
            setPlaying(false)
        }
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
            if action.hasPrefix("jump:"), let step = Int(action.dropFirst(5)) {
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
            try AVAudioSession.sharedInstance().setCategory(.playback)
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
        if playing != isPlaying {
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
                    toggle()
                }
            }
            if !loading, let audio {
                if autoAdvance && wantsPlay && !audio.isPlaying && audio.currentTime == 0 {
                    await skip(1)
                } else {
                    if isPlaying != audio.isPlaying {
                        isPlaying = audio.isPlaying
                        refresh()
                    }
                    position = audio.currentTime
                    if !counted && audio.isPlaying && audio.currentTime >= 30 {
                        counted = true
                        PlayHistory.add(fileName)
                    }
                    let next = song.lines.last { $0.time <= audio.currentTime + 0.3 + UserDefaults.standard.double(forKey: "offset") } ?? LyricLine(time: -1)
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
                              added: (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast)
            trackCache[url] = (stamp, track)
            list.append(track)
        }
        library = list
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
        trackCache[url] = nil
        library.removeAll { $0.id == url }
        scan()
        if files.isEmpty {
            queue = nil
            scan()
        }
        if wasCurrent {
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

    private func updateWidget(_ audio: AVAudioPlayer) {
        let settings = UserDefaults.standard
        let offset = settings.double(forKey: "offset")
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

    private func load() async {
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
            let next = try AVAudioPlayer(contentsOf: url)
            audio?.stop()
            audio = next
            song = info
            duration = next.duration
            fileName = url.lastPathComponent
            counted = false
            UserDefaults.standard.set(fileName, forKey: "lastSong")
            video = clip(for: fileName)
            position = 0
            current = LyricLine(time: -1)
            loading = false
            if wantsPlay {
                start()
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
            audio?.stop()
            audio = nil
            wantsPlay = false
            isPlaying = false
            message = "Could not read the song: \(error.localizedDescription)"
        }
    }

    private func loadUpNext() async {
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
