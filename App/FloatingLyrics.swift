import AVFoundation
import AVKit
import Observation
import os
import SwiftUI

@MainActor @Observable
final class FloatingLyrics {
    static let shared = FloatingLyrics()

    private(set) var problem = ""
    @ObservationIgnored let layer = AVSampleBufferDisplayLayer()
    @ObservationIgnored private let delegate = FloatingDelegate()
    @ObservationIgnored private var controller: AVPictureInPictureController?
    @ObservationIgnored private var title = ""
    @ObservationIgnored private var lyric = LyricLine(time: 0)

    private let size = CGSize(width: 640, height: 240)

    func update(title: String, lyric: LyricLine, playing: Bool) {
        self.title = title
        self.lyric = lyric
        delegate.paused.withLock { $0 = !playing }
        guard let controller else { return }
        controller.invalidatePlaybackState()
        draw()
    }

    func toggle() {
        problem = ""
        if let controller, controller.isPictureInPictureActive {
            controller.stopPictureInPicture()
            return
        }
        guard AVPictureInPictureController.isPictureInPictureSupported() else {
            problem = "This device does not support a floating window."
            return
        }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            problem = "Could not start: \(error.localizedDescription)"
            return
        }
        if controller == nil {
            let source = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: layer, playbackDelegate: delegate)
            controller = AVPictureInPictureController(contentSource: source)
        }
        draw()
        Task {
            for _ in 0..<20 {
                if controller?.isPictureInPicturePossible == true {
                    controller?.startPictureInPicture()
                    return
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
            problem = "iOS did not open the floating window. Play a song and try again."
        }
    }

    private func draw() {
        var buffer: CVPixelBuffer?
        let options = [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] as CFDictionary
        CVPixelBufferCreate(nil, Int(size.width), Int(size.height), kCVPixelFormatType_32BGRA, options, &buffer)
        guard let buffer else { return }

        CVPixelBufferLockBaseAddress(buffer, [])
        if let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height),
                                   bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                   space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
            context.translateBy(x: 0, y: size.height)
            context.scaleBy(x: 1, y: -1)
            UIGraphicsPushContext(context)
            paint()
            UIGraphicsPopContext()
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])
        show(buffer)
    }

    private func paint() {
        UIColor(Theme.ink).setFill()
        UIRectFill(CGRect(origin: .zero, size: size))
        let shown = UserDefaults.standard.string(forKey: "lyrics") ?? "both"
        var top = shown == "romaji" ? "" : lyric.line
        var bottom = shown == "jp" ? "" : lyric.romaji
        if top.isEmpty && bottom.isEmpty {
            top = lyric.line.isEmpty ? title : lyric.line
            bottom = lyric.romaji
        }
        if top.isEmpty {
            (top, bottom) = (bottom, "")
        }
        if bottom.isEmpty {
            write(top, in: CGRect(x: 24, y: 40, width: 592, height: 160), points: 46, color: UIColor(Theme.accent))
        } else {
            write(top, in: CGRect(x: 24, y: 12, width: 592, height: 128), points: 46, color: UIColor(Theme.accent))
            write(bottom, in: CGRect(x: 24, y: 140, width: 592, height: 90), points: 30, color: .white)
        }
    }

    private func write(_ text: String, in area: CGRect, points: CGFloat, color: UIColor) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        var size = points
        var attributes: [NSAttributedString.Key: Any] = [:]
        var height: CGFloat = 0
        repeat {
            attributes = [.font: UIFont.systemFont(ofSize: size, weight: .bold), .foregroundColor: color, .paragraphStyle: style]
            height = (text as NSString).boundingRect(with: CGSize(width: area.width, height: .greatestFiniteMagnitude),
                                                     options: .usesLineFragmentOrigin, attributes: attributes, context: nil).height
            size -= 2
        } while height > area.height && size > 18
        let used = min(height, area.height)
        let target = CGRect(x: area.minX, y: area.midY - used / 2, width: area.width, height: used)
        (text as NSString).draw(with: target, options: .usesLineFragmentOrigin, attributes: attributes, context: nil)
    }

    private func show(_ buffer: CVPixelBuffer) {
        var format: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: buffer, formatDescriptionOut: &format)
        guard let format else { return }
        var timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
                                        decodeTimeStamp: .invalid)
        var sample: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: buffer, formatDescription: format,
                                                 sampleTiming: &timing, sampleBufferOut: &sample)
        guard let sample else { return }
        if let list = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true), CFArrayGetCount(list) > 0 {
            let first = unsafeBitCast(CFArrayGetValueAtIndex(list, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(first, Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        let renderer = layer.sampleBufferRenderer
        if renderer.status == .failed {
            renderer.flush()
        }
        renderer.enqueue(sample)
    }
}

nonisolated final class FloatingDelegate: NSObject, AVPictureInPictureSampleBufferPlaybackDelegate, Sendable {
    let paused = OSAllocatedUnfairLock(initialState: true)

    func pictureInPictureController(_ controller: AVPictureInPictureController, setPlaying playing: Bool) {
        paused.withLock { $0 = !playing }
        Task { @MainActor in SongPlayer.shared.setPlaying(playing) }
    }

    func pictureInPictureControllerTimeRangeForPlayback(_ controller: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity)
    }

    func pictureInPictureControllerIsPlaybackPaused(_ controller: AVPictureInPictureController) -> Bool {
        paused.withLock { $0 }
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}

    func pictureInPictureController(_ controller: AVPictureInPictureController, skipByInterval skipInterval: CMTime,
                                    completion completionHandler: @escaping () -> Void) {
        completionHandler()
    }
}

struct FloatingSurface: UIViewRepresentable {
    final class Surface: UIView {
        override func layoutSubviews() {
            super.layoutSubviews()
            FloatingLyrics.shared.layer.frame = bounds
        }
    }

    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.isUserInteractionEnabled = false
        view.layer.addSublayer(FloatingLyrics.shared.layer)
        return view
    }

    func updateUIView(_ view: Surface, context: Context) {}
}
