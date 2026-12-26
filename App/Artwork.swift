import PhotosUI
import SwiftUI

private func shrink(_ data: Data, to side: CGFloat) -> Data? {
    guard let image = UIImage(data: data) else { return nil }
    let scale = min(1, side / max(image.size.width, image.size.height, 1))
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.85) { _ in
        image.draw(in: CGRect(origin: .zero, size: size))
    }
}

@MainActor @Observable
final class BackgroundStore {
    static let shared = BackgroundStore()

    private(set) var image: UIImage?
    var dim = UserDefaults.standard.object(forKey: "backgroundDim") as? Double ?? 0.45 {
        didSet { UserDefaults.standard.set(dim, forKey: "backgroundDim") }
    }
    @ObservationIgnored private let file = URL.documentsDirectory.appending(path: "background.jpg")

    private init() {
        image = UIImage(contentsOfFile: file.path)
    }

    func set(_ data: Data) throws {
        guard let small = shrink(data, to: 2000) else { throw CocoaError(.fileReadCorruptFile) }
        try small.write(to: file, options: .atomic)
        image = UIImage(data: small)
    }

    func remove() {
        try? FileManager.default.removeItem(at: file)
        image = nil
    }
}

@MainActor @Observable
final class CoverStore {
    static let shared = CoverStore()

    private var version = 0
    @ObservationIgnored private var cache: [String: UIImage] = [:]
    @ObservationIgnored private let folder = URL.documentsDirectory.appending(path: "covers")

    private func file(_ key: String) -> URL {
        folder.appending(path: key + ".jpg")
    }

    func image(_ key: String) -> UIImage? {
        _ = version
        if let found = cache[key] {
            return found
        }
        let loaded = UIImage(contentsOfFile: file(key).path)
        cache[key] = loaded
        return loaded
    }

    func set(_ data: Data, for key: String) throws {
        guard let small = shrink(data, to: 600) else { throw CocoaError(.fileReadCorruptFile) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try small.write(to: file(key), options: .atomic)
        cache[key] = UIImage(data: small)
        version += 1
    }

    func remove(_ key: String) {
        try? FileManager.default.removeItem(at: file(key))
        cache[key] = nil
        version += 1
    }
}

struct CoverArt: View {
    let key: String
    let tracks: [Track]
    var colors: [Color] = Theme.sleeve

    var body: some View {
        let custom = CoverStore.shared.image(key)
        let arts = Array(tracks.lazy.compactMap { $0.art.flatMap { UIImage(data: $0) } }.prefix(4))
        Color.clear
            .overlay {
                if let custom {
                    fill(custom)
                } else if arts.count == 4 {
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            cell(arts[0])
                            cell(arts[1])
                        }
                        HStack(spacing: 0) {
                            cell(arts[2])
                            cell(arts[3])
                        }
                    }
                } else if let first = arts.first {
                    fill(first)
                } else {
                    LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .clipped()
    }

    private func fill(_ image: UIImage) -> some View {
        Image(uiImage: image).resizable().scaledToFill()
    }

    private func cell(_ image: UIImage) -> some View {
        Color.clear.overlay { fill(image) }.clipped()
    }
}

struct PhotoButton: View {
    let title: String
    let save: @MainActor (Data) throws -> Void
    @State private var item: PhotosPickerItem?
    @State private var problem = ""

    var body: some View {
        VStack(spacing: 4) {
            PhotosPicker(title, selection: $item, matching: .images)
                .buttonStyle(.glass)
            if !problem.isEmpty {
                Text(problem).font(.footnote).foregroundStyle(.orange)
            }
        }
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            Task {
                do {
                    guard let data = try await picked.loadTransferable(type: Data.self) else {
                        throw CocoaError(.fileReadUnknown)
                    }
                    try save(data)
                    problem = ""
                } catch {
                    problem = "Could not use that picture."
                }
                item = nil
            }
        }
    }
}

struct CoverHeader: View {
    let key: String
    let tracks: [Track]
    var colors: [Color] = Theme.sleeve

    var body: some View {
        VStack(spacing: 10) {
            CoverArt(key: key, tracks: tracks, colors: colors)
                .frame(width: 170, height: 170)
                .clipShape(.rect(cornerRadius: 28))
            HStack(spacing: 12) {
                PhotoButton(title: "Change cover") { try CoverStore.shared.set($0, for: key) }
                if CoverStore.shared.image(key) != nil {
                    Button("Use song covers") { CoverStore.shared.remove(key) }
                        .buttonStyle(.glass)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}
