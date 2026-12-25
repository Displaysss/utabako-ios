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
    @ObservationIgnored var autoAdvance = true
    @ObservationIgnored private var sleepEnd: Date?
    @ObservationIgnored private var audio: AVAudioPlayer?
    @ObservationIgnored private var files: [URL] = []
    @ObservationIgnored private var index = 0
    @ObservationIgnored private var queue: [String]?
    @ObservationIgnored private var counted = false
    @ObservationIgnored private var cover: Data?
    @ObservationIgnored private var upNextCover: Data?
    @ObservationIgnored private var sent: PlaybackAttributes.ContentState?
    @ObservationIgnored private var wantsPlay = false
    @ObservationIgnored private var widgetShows = NowSnapshot()

    func restore() async {
        guard audio == nil else { return }
        scan()
        await load()
    }

    func importSongs(_ result: Result<[URL], any Error>) async {
        do {
            for url in try result.get() {
                let access = url.startAccessingSecurityScopedResource()
                defer {
                    if access { url.stopAccessingSecurityScopedResource() }
                }
                let target = URL.documentsDirectory.appending(path: url.lastPathComponent)
                try Data(contentsOf: url).write(to: target, options: .atomic)
            }
            scan()
            if audio == nil {
                await load()
            } else {
                await loadUpNext()
                refresh()
            }
        } catch {
            message = "Import failed: \(error.localizedDescription)"
        }
    }

    func perform(_ action: String) async {
        await restore()
        switch action {
        case "next": await skip(1)
        case "previous": await skip(-1)
        default: toggle()
        }
        if let sent {
            await DemoActivity.show(sent)
        }
    }

    func skip(_ step: Int) async {
        guard !files.isEmpty else { return }
        let resume = wantsPlay
        audio?.stop()
        index = (index + step + files.count) % files.count
        await load()
        if resume {
            toggle()
        }
    }

    func toggle() {
        guard let audio else { return }
        if audio.isPlaying {
            audio.pause()
            wantsPlay = false
        } else {
            do {
                try AVAudioSession.sharedInstance().setCategory(.playback)
                try AVAudioSession.sharedInstance().setActive(true)
                wantsPlay = audio.play()
            } catch {
                message = "Could not play: \(error.localizedDescription)"
            }
            NowPlaying.connect { action in await SongPlayer.shared.perform(action) }
        }
        isPlaying = audio.isPlaying
        refresh()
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

    func startActivity() {
        Task {
            do {
                let now = state()
                try await DemoActivity.start(now)
                sent = now
            } catch {
                message = "Could not start: \(error.localizedDescription)"
            }
        }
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
            cover = thumbnail(song.cover, side: 64, limit: 1500)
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
        while !Task.isCancelled {
            if let end = sleepEnd, Date() >= end {
                setSleep(0)
                if isPlaying {
                    toggle()
                }
            }
            if let audio {
                if autoAdvance && wantsPlay && !audio.isPlaying && audio.currentTime == 0 {
                    await skip(1)
                } else {
                    isPlaying = audio.isPlaying
                    position = audio.currentTime
                    // A listen counts after 30 seconds.
                    if !counted && audio.isPlaying && audio.currentTime >= 30 {
                        counted = true
                        PlayHistory.add(fileName)
                    }
                    let next = song.lines.last { $0.time <= audio.currentTime + 0.3 + UserDefaults.standard.double(forKey: "offset") } ?? LyricLine(time: 0)
                    if next.time != current.time {
                        current = next
                        refresh()
                    }
                }
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    func tracks() async -> [Track] {
        var list: [Track] = []
        for url in allSongs() {
            let info = try? await SongInfo.read(url)
            let name = url.deletingPathExtension().lastPathComponent
            let title = info.map { $0.title == "Test song" ? name : $0.title } ?? name
            list.append(Track(id: url, title: title, artist: info?.artist ?? "", art: thumbnail(info?.cover, side: 156, limit: 20000),
                              added: (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast))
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
        await load()
        toggle()
    }

    func play(_ url: URL) async {
        queue = nil
        scan()
        guard let found = files.firstIndex(of: url) else { return }
        audio?.stop()
        index = found
        await load()
        toggle()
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
        scan()
        if wasCurrent {
            audio?.stop()
            audio = nil
            wantsPlay = false
            isPlaying = false
            song = SongInfo()
            fileName = ""
            video = nil
            current = LyricLine(time: 0)
            position = 0
            duration = 0
            await load()
        } else {
            await loadUpNext()
        }
    }

    private func state() -> PlaybackAttributes.ContentState {
        var state = PlaybackAttributes.ContentState(title: song.title, isPlaying: isPlaying, cover: cover, upNextCover: upNextCover)
        state.line = current.line
        state.romaji = current.romaji
        if let found = song.lines.lastIndex(where: { $0.time == current.time }) {
            let first = found - found % 2
            state.line = song.lines[first].line
            state.romaji = song.lines[first].romaji
            state.next = first + 1 < song.lines.count ? song.lines[first + 1].line : ""
        }
        return state
    }

    private func refresh() {
        guard let audio else { return }
        FloatingLyrics.shared.update(title: song.title, lyric: current, playing: audio.isPlaying)
        updateWidget(playing: audio.isPlaying)
        NowPlaying.show(song, current, elapsed: audio.currentTime, duration: audio.duration, playing: audio.isPlaying)
        let now = state()
        if now != sent {
            sent = now
            Task { await DemoActivity.show(now) }
        }
    }

    /// Writes only on a change of song or state, not on every lyric line.
    private func updateWidget(playing: Bool) {
        let next = NowSnapshot(title: song.title, artist: song.artist, isPlaying: playing, cover: song.cover)
        guard next != widgetShows, let file = NowSnapshot.file else { return }
        var small = next
        small.cover = thumbnail(song.cover, side: 330, limit: 60000)
        do {
            try JSONEncoder().encode(small).write(to: file, options: .atomic)
            widgetShows = next
            WidgetCenter.shared.reloadAllTimelines()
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
        do {
            song = try await SongInfo.read(files[index])
            if song.title == "Test song" {
                song.title = files[index].deletingPathExtension().lastPathComponent
            }
            audio = try AVAudioPlayer(contentsOf: files[index])
            duration = audio?.duration ?? 0
            fileName = files[index].lastPathComponent
            counted = false
            video = clip(for: fileName)
            position = 0
            current = LyricLine(time: 0)
            cover = thumbnail(song.cover, side: 64, limit: 1500)
            await loadUpNext()
            refresh()
        } catch {
            message = "Could not read the song: \(error.localizedDescription)"
        }
    }

    private func loadUpNext() async {
        upNextCover = nil
        guard files.count > 1 else { return }
        let info = try? await SongInfo.read(files[(index + 1) % files.count])
        upNextCover = thumbnail(info?.cover, side: 32, limit: 500)
    }

    /// Live Activity data is capped at 4 KB, so covers are shrunk hard.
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
