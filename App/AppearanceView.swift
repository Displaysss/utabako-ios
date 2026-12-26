import SwiftUI

@MainActor @Observable
final class ThemeStore {
    static let shared = ThemeStore()

    var hue: Double { didSet { UserDefaults.standard.set(hue, forKey: "hue") } }
    var saturation: Double { didSet { UserDefaults.standard.set(saturation, forKey: "saturation") } }
    var brightness: Double { didSet { UserDefaults.standard.set(brightness, forKey: "brightness") } }

    private init() {
        let saved = UserDefaults.standard
        hue = saved.object(forKey: "hue") as? Double ?? 0.484
        saturation = saved.object(forKey: "saturation") as? Double ?? 0.76
        brightness = saved.object(forKey: "brightness") as? Double ?? 0.851
    }

    var color: Color {
        Color(hue: hue, saturation: saturation, brightness: brightness)
    }

    func reset() {
        (hue, saturation, brightness) = (0.484, 0.76, 0.851)
    }
}

struct AppearanceView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Text("Appearance").font(.system(size: 32, weight: .bold, design: .rounded))
                ColorWheel(theme: ThemeStore.shared)
                Button("Back to teal") { ThemeStore.shared.reset() }
                    .buttonStyle(.glass)
                picture
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .background { MusicBoxBackground() }
        .presentationDragIndicator(.visible)
    }

    private var picture: some View {
        @Bindable var store = BackgroundStore.shared
        return VStack(spacing: 12) {
            Text("Background").font(.headline)
            PhotoButton(title: "Choose a picture") { try BackgroundStore.shared.set($0) }
            if store.image != nil {
                Text("Darkness").font(.footnote).foregroundStyle(Theme.soft)
                Slider(value: $store.dim, in: 0...0.85)
                Button("Remove picture") { store.remove() }
                    .buttonStyle(.glass)
            }
        }
    }
}

/// Hue ring with a saturation and brightness triangle, as in the PC app.
struct ColorWheel: View {
    let theme: ThemeStore
    @State private var onRing: Bool?

    private let center = CGPoint(x: 130, y: 130)
    private let outer: CGFloat = 128
    private let inner: CGFloat = 106

    private func point(_ radius: CGFloat, _ turn: Double) -> CGPoint {
        CGPoint(x: center.x + radius * cos(turn * 2 * .pi), y: center.y - radius * sin(turn * 2 * .pi))
    }

    private var corners: [CGPoint] {
        (0..<3).map { point(inner - 6, theme.hue + Double($0) / 3) }
    }

    var body: some View {
        Canvas { context, _ in
            var ring = Path(ellipseIn: CGRect(x: 2, y: 2, width: outer * 2, height: outer * 2))
            ring.addEllipse(in: CGRect(x: 130 - inner, y: 130 - inner, width: inner * 2, height: inner * 2))
            let hues = (0...6).map { Color(hue: Double(6 - $0) / 6, saturation: 1, brightness: 1) }
            context.fill(ring, with: .conicGradient(Gradient(colors: hues), center: center), style: FillStyle(eoFill: true))
            triangle(context)
            let c = corners
            let pure = theme.saturation * theme.brightness
            let weights = [pure, theme.brightness - pure, 1 - theme.brightness]
            let dot = CGPoint(
                x: zip(c, weights).reduce(0) { $0 + $1.0.x * $1.1 },
                y: zip(c, weights).reduce(0) { $0 + $1.0.y * $1.1 })
            knob(context, point((outer + inner) / 2, theme.hue), 12)
            knob(context, dot, 7)
        }
        .frame(width: 260, height: 260)
        .contentShape(.circle)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { pick($0.startLocation, $0.location) }
                .onEnded { _ in onRing = nil }
        )
        .accessibilityLabel("Accent colour")
        .accessibilityAdjustableAction { direction in
            theme.hue = (theme.hue + (direction == .increment ? 0.03 : 0.97)).truncatingRemainder(dividingBy: 1)
        }
    }

    private func triangle(_ context: GraphicsContext) {
        let c = corners
        var shape = Path()
        shape.addLines(c)
        shape.closeSubpath()
        context.fill(shape, with: .color(.black))
        var light = context
        light.blendMode = .plusLighter
        let colors = [Color(hue: theme.hue, saturation: 1, brightness: 1), .white]
        for (i, color) in colors.enumerated() {
            let others = c.indices.filter { $0 != i }.map { c[$0] }
            let edge = CGPoint(x: (others[0].x + others[1].x) / 2, y: (others[0].y + others[1].y) / 2)
            light.fill(shape, with: .linearGradient(Gradient(colors: [color, .black]), startPoint: c[i], endPoint: edge))
        }
    }

    private func knob(_ context: GraphicsContext, _ at: CGPoint, _ radius: CGFloat) {
        let circle = Path(ellipseIn: CGRect(x: at.x - radius, y: at.y - radius, width: radius * 2, height: radius * 2))
        context.stroke(circle, with: .color(.black.opacity(0.4)), lineWidth: 4)
        context.stroke(circle, with: .color(.white), lineWidth: 2.4)
    }

    private func pick(_ start: CGPoint, _ now: CGPoint) {
        if onRing == nil {
            onRing = hypot(start.x - center.x, start.y - center.y) >= inner
        }
        if onRing == true {
            let turn = atan2(center.y - now.y, now.x - center.x) / (2 * .pi)
            theme.hue = turn < 0 ? turn + 1 : turn
            return
        }
        let c = corners
        let d = (c[1].y - c[2].y) * (c[0].x - c[2].x) + (c[2].x - c[1].x) * (c[0].y - c[2].y)
        let first = ((c[1].y - c[2].y) * (now.x - c[2].x) + (c[2].x - c[1].x) * (now.y - c[2].y)) / d
        let second = ((c[2].y - c[0].y) * (now.x - c[2].x) + (c[0].x - c[2].x) * (now.y - c[2].y)) / d
        let w = [first, second, 1 - first - second].map { max(0, Double($0)) }
        let sum = w[0] + w[1] + w[2]
        let value = min(1, (w[0] + w[1]) / sum)
        theme.brightness = value
        theme.saturation = value > 0 ? min(1, w[0] / sum / value) : 0
    }
}
