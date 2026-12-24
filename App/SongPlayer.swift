import AVFoundation
import Observation

@MainActor @Observable
final class SongPlayer {
    private(set) var song = SongInfo()
    private(set) var current = LyricLine(time: 0)
    private(set) var isPlaying = false
    private(set) var message = "Choose your song file"
    var report: String?
    @ObservationIgnored private var audio: AVAudioPlayer?
    @ObservationIgnored private var sent = ""
    private let saved = URL.documentsDirectory.appending(path: "test.m4a")

    func restore() async {
        if FileManager.default.fileExists(atPath: saved.path) {
            await load()
        }
    }

    func importSong(_ result: Result<URL, any Error>) async {
        do {
            let url = try result.get()
            let access = url.startAccessingSecurityScopedResource()
            defer {
                if access { url.stopAccessingSecurityScopedResource() }
            }
            let data = try Data(contentsOf: url)
            audio?.stop()
            await DemoActivity.stop()
            isPlaying = false
            try data.write(to: saved, options: .atomic)
            await load()
        } catch {
            message = "Import failed: \(error.localizedDescription)"
        }
    }

    func download(_ address: String) async {
        message = "Downloading..."
        audio?.stop()
        isPlaying = false
        await DemoActivity.stop()
        let target = saved
        let reply = await Task.detached { PythonHost.download(address, to: target) }.value
        if reply.hasPrefix("Downloaded") {
            await load()
        }
        message = reply.hasPrefix("Downloaded") ? reply : "Download failed"
        report = reply
    }

    func toggle() {
        guard let audio else { return }
        if audio.isPlaying {
            audio.pause()
            isPlaying = false
            publish()
            return
        }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback)
            try AVAudioSession.sharedInstance().setActive(true)
            isPlaying = audio.play()
            NowPlaying.connect { [weak self] in self?.toggle() }
            publish()
        } catch {
            message = "Could not play: \(error.localizedDescription)"
        }
    }

    /// Two lines per update, so iOS gets half as many updates.
    private func page() -> (line: String, romaji: String, next: String) {
        let lines = song.lines
        guard let index = lines.lastIndex(where: { $0.time == current.time }) else {
            return (current.line, current.romaji, "")
        }
        let first = index - index % 2
        let second = first + 1 < lines.count ? lines[first + 1].line : ""
        return (lines[first].line, lines[first].romaji, second)
    }

    func startActivity() {
        Task {
            do {
                let now = page()
                try await DemoActivity.start(title: song.title, line: now.line, romaji: now.romaji, next: now.next)
                sent = now.line + now.next
                message = "Activity started. Lock the phone."
            } catch {
                message = "Could not start: \(error.localizedDescription)"
            }
        }
    }

    func follow() async {
        while !Task.isCancelled {
            if let audio {
                isPlaying = audio.isPlaying
                let next = song.lines.last { $0.time <= audio.currentTime + 0.3 } ?? LyricLine(time: 0)
                if next.time != current.time {
                    current = next
                    publish()
                    let now = page()
                    if now.line + now.next != sent {
                        sent = now.line + now.next
                        Task { await DemoActivity.show(line: now.line, romaji: now.romaji, next: now.next) }
                    }
                }
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    private func publish() {
        guard let audio else { return }
        NowPlaying.show(song, current, elapsed: audio.currentTime, duration: audio.duration, playing: audio.isPlaying)
    }

    private func load() async {
        do {
            song = try await SongInfo.read(saved)
            audio = try AVAudioPlayer(contentsOf: saved)
            current = LyricLine(time: 0)
            message = song.lines.isEmpty ? "No timed lyrics in this file" : "\(song.lines.count) timed lines"
        } catch {
            message = "Could not read the song: \(error.localizedDescription)"
        }
    }
}
