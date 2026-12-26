import SwiftUI

enum Theme {
    @MainActor static var accent: Color { ThemeStore.shared.color }
    static let ink = Color(red: 8 / 255, green: 21 / 255, blue: 28 / 255)
    static let soft = Color(red: 185 / 255, green: 198 / 255, blue: 202 / 255)
    static let dim = Color(red: 143 / 255, green: 163 / 255, blue: 169 / 255)
    static let sleeve = [hex(0x8F7BFF), hex(0xFF78AA), hex(0xFFC266)]

    static func hex(_ value: Int) -> Color {
        Color(red: Double(value >> 16 & 255) / 255, green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }
}

struct MusicBoxBackground: View {
    var body: some View {
        let store = BackgroundStore.shared
        ZStack {
            Theme.ink
            if let image = store.image {
                Color.clear
                    .overlay { Image(uiImage: image).resizable().scaledToFill() }
                    .clipped()
                Theme.ink.opacity(store.dim)
            } else {
                RadialGradient(colors: [Theme.hex(0x17504C), .clear], center: UnitPoint(x: 0.15, y: 0.12), startRadius: 0, endRadius: 380)
                RadialGradient(colors: [Theme.hex(0x2B1B3D), .clear], center: UnitPoint(x: 0.95, y: 0.6), startRadius: 0, endRadius: 380)
            }
        }
        .ignoresSafeArea()
    }
}

struct SquareButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 44
    var filled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(filled ? Theme.ink : .white)
                .frame(width: size, height: size)
        }
        .glassEffect(filled ? .regular.tint(Theme.accent).interactive() : .regular.interactive(), in: .rect(cornerRadius: size * 0.38))
        .accessibilityLabel(label)
    }
}

/// The squared cover inside its progress ring.
struct Sleeve: View {
    let data: Data?
    let progress: Double
    let size: CGFloat

    var body: some View {
        let ring = AngularGradient(
            stops: [.init(color: Theme.accent, location: 0), .init(color: Theme.accent, location: progress),
                    .init(color: .white.opacity(0.14), location: progress), .init(color: .white.opacity(0.14), location: 1)],
            center: .center, angle: .degrees(-90))
        RoundedRectangle(cornerRadius: size * 0.28)
            .fill(ring)
            .overlay {
                Group {
                    if let data, let image = UIImage(data: data) {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        LinearGradient(colors: Theme.sleeve, startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                }
                .frame(width: size - 10, height: size - 10)
                .clipShape(.rect(cornerRadius: size * 0.25))
                .overlay { RoundedRectangle(cornerRadius: size * 0.25).stroke(Theme.ink, lineWidth: 2) }
            }
            .frame(width: size, height: size)
    }
}
