import AVFoundation
import Observation

@MainActor @Observable
final class SongPlayer {
    private(set) var song = SongInfo()
    private(set) var current = LyricLine(time: 0)
    private(set) var isPlaying = false
    private(set) var message = "Choose your song file"
    @ObservationIgnored private var audio: AVAudioPlayer?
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
            isPlaying = false
            try data.write(to: saved, options: .atomic)
            await load()
        } catch {
            message = "Import failed: \(error.localizedDescription)"
        }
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

    func startActivity() {
        do {
            try DemoActivity.start(title: song.title, line: current.line, romaji: current.romaji)
            message = "Activity started. Lock the phone."
            let line = current
            Task { await DemoActivity.show(line: line.line, romaji: line.romaji) }
        } catch {
            message = "Could not start: \(error.localizedDescription)"
        }
    }

    func follow() async {
        while !Task.isCancelled {
            if let audio {
                isPlaying = audio.isPlaying
                let next = song.lines.last { $0.time <= audio.currentTime } ?? LyricLine(time: 0)
                if next.time != current.time {
                    current = next
                    publish()
                    Task { await DemoActivity.show(line: next.line, romaji: next.romaji) }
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
