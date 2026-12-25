import UIKit
import WidgetKit

@MainActor
enum WidgetFeed {
    private static var lastKey = ""
    private static var lastStart = 0.0

    static func write(key: String, position: Double, playing: Bool, make: () -> NowSnapshot) throws {
        guard let file = NowSnapshot.file else { return }
        let start = playing ? Date().timeIntervalSince1970 - position : position
        guard key != lastKey || abs(start - lastStart) > 1 else { return }
        try JSONEncoder().encode(make()).write(to: file, options: .atomic)
        lastKey = key
        lastStart = start
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func clear() {
        guard let file = NowSnapshot.file else { return }
        try? FileManager.default.removeItem(at: file)
        lastKey = ""
        WidgetCenter.shared.reloadAllTimelines()
    }

    static func accent() -> [Double] {
        let theme = ThemeStore.shared
        var (red, green, blue, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        UIColor(hue: theme.hue, saturation: theme.saturation, brightness: theme.brightness, alpha: 1)
            .getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [Double(red), Double(green), Double(blue)]
    }
}
