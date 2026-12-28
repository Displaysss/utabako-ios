import AVFoundation
import SwiftUI

enum EQ {
    static let frequencies: [Float] = [60, 230, 910, 3600, 14000]
    static let presets: [(name: String, gains: [Double])] = [
        ("Flat", [0, 0, 0, 0, 0]),
        ("Vocal", [-2, 0, 3, 3, 0]),
        ("Bass boost", [6, 4, 0, 0, 0]),
        ("Treble boost", [0, 0, 0, 3, 5])
    ]
    static var gains: [Double] {
        let saved = UserDefaults.standard.array(forKey: "eqGains") as? [Double]
        return saved?.count == frequencies.count ? saved! : presets[0].gains
    }
}

@MainActor
final class EQPlayer {
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let unit = AVAudioUnitEQ(numberOfBands: EQ.frequencies.count)
    private let file: AVAudioFile
    private var base = 0.0
    private var last = 0.0
    private var playing = false
    private var generation = 0
    private var fading: Task<Void, Never>?
    private var observer: (any NSObjectProtocol)?
    var numberOfLoops = 0
    let duration: Double

    init(contentsOf url: URL) throws {
        file = try AVAudioFile(forReading: url)
        duration = Double(file.length) / file.processingFormat.sampleRate
        engine.attach(node)
        engine.attach(unit)
        engine.connect(node, to: unit, format: file.processingFormat)
        engine.connect(unit, to: engine.mainMixerNode, format: file.processingFormat)
        applyEQ()
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.restart() }
        }
    }

    func applyEQ() {
        let gains = EQ.gains
        for (i, band) in unit.bands.enumerated() {
            band.filterType = i == 0 ? .lowShelf : i == unit.bands.count - 1 ? .highShelf : .parametric
            band.frequency = EQ.frequencies[i]
            band.bandwidth = 1
            band.gain = Float(gains[i])
            band.bypass = false
        }
        unit.globalGain = -Float(max(gains.max() ?? 0, 0))
    }

    var isPlaying: Bool {
        playing && engine.isRunning
    }

    var volume: Float {
        get { engine.mainMixerNode.outputVolume }
        set {
            fading?.cancel()
            engine.mainMixerNode.outputVolume = newValue
        }
    }

    func setVolume(_ target: Float, fadeDuration: Double) {
        fading?.cancel()
        let from = engine.mainMixerNode.outputVolume
        let steps = max(Int(fadeDuration * 20), 1)
        fading = Task { [weak self] in
            for step in 1...steps {
                try? await Task.sleep(for: .milliseconds(50))
                if Task.isCancelled { return }
                self?.engine.mainMixerNode.outputVolume = from + (target - from) * Float(step) / Float(steps)
            }
        }
    }

    var currentTime: Double {
        get {
            if isPlaying, let now = node.lastRenderTime, let time = node.playerTime(forNodeTime: now) {
                last = min(base + max(Double(time.sampleTime) / time.sampleRate, 0), duration)
            }
            return last
        }
        set {
            let resume = playing
            halt()
            last = min(max(newValue, 0), duration)
            if resume { play() }
        }
    }

    @discardableResult
    func play() -> Bool {
        if isPlaying { return true }
        do {
            if !engine.isRunning { try engine.start() }
        } catch {
            return false
        }
        halt()
        let rate = file.processingFormat.sampleRate
        var start = AVAudioFramePosition(last * rate)
        if start >= file.length {
            start = 0
            last = 0
        }
        base = Double(start) / rate
        let mine = generation
        node.scheduleSegment(file, startingFrame: start, frameCount: AVAudioFrameCount(file.length - start), at: nil,
                             completionCallbackType: .dataPlayedBack) { @Sendable [weak self] _ in
            Task { @MainActor in self?.finished(mine) }
        }
        node.play()
        playing = true
        return true
    }

    func pause() {
        _ = currentTime
        halt()
        engine.pause()
    }

    func stop() {
        _ = currentTime
        halt()
        fading?.cancel()
        engine.stop()
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
    }

    private func halt() {
        generation += 1
        playing = false
        node.stop()
    }

    private func finished(_ scheduled: Int) {
        guard scheduled == generation, engine.isRunning else { return }
        halt()
        last = 0
        if numberOfLoops != 0 { play() }
    }

    private func restart() {
        guard playing else { return }
        halt()
        play()
    }
}

struct EqualizerView: View {
    let player: SongPlayer
    @State private var gains = EQ.gains

    var body: some View {
        List {
            Section("Presets") {
                ForEach(EQ.presets, id: \.name) { preset in
                    Button {
                        gains = preset.gains
                    } label: {
                        HStack {
                            Text(preset.name).foregroundStyle(.white)
                            Spacer()
                            if gains == preset.gains {
                                Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                            }
                        }
                    }
                }
            }
            Section("Custom") {
                ForEach(gains.indices, id: \.self) { i in
                    VStack(alignment: .leading) {
                        Text("\(Int(EQ.frequencies[i])) Hz: \(Int(gains[i])) dB")
                        Slider(value: $gains[i], in: -12...12, step: 1)
                            .accessibilityLabel("\(Int(EQ.frequencies[i])) hertz")
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background { MusicBoxBackground() }
        .navigationTitle("Equalizer")
        .onChange(of: gains) {
            UserDefaults.standard.set(gains, forKey: "eqGains")
            player.applyEQ()
        }
    }
}
