import Foundation
import Observation
import Security
import UIKit

struct PCSong: Decodable, Identifiable, Sendable {
    let id: String
    let name: String
    let size: Int
    let title: String
    let artist: String
    let lyrics: Bool

    var target: URL? {
        let safe = (name as NSString).lastPathComponent
        guard safe == name, !safe.hasPrefix("."),
              ["mp3", "m4a"].contains((safe as NSString).pathExtension.lowercased()) else { return nil }
        return URL.documentsDirectory.appending(path: safe)
    }

    var onPhone: Bool {
        target.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }
}

private struct PCSongList: Decodable {
    let songs: [PCSong]
}

private struct PCPairing: Decodable {
    let token: String
    let name: String
}

private struct PCError: LocalizedError {
    let errorDescription: String?
}

private enum PCToken {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "utabako.pc"]
    }

    static func read() -> String? {
        var request = query
        request[kSecReturnData as String] = true
        var found: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &found) == errSecSuccess,
              let data = found as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func write(_ token: String?) -> Bool {
        SecItemDelete(query as CFDictionary)
        guard let token else { return true }
        var item = query
        item[kSecValueData as String] = Data(token.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }
}

@MainActor @Observable
final class PCLink {
    static let shared = PCLink()

    var address = UserDefaults.standard.string(forKey: "pcAddress") ?? "" {
        didSet { UserDefaults.standard.set(address, forKey: "pcAddress") }
    }
    private(set) var songs: [PCSong] = []
    private(set) var paired = PCToken.read() != nil
    private(set) var busy = false
    private(set) var status = ""
    private(set) var saved = 0
    @ObservationIgnored private var token = PCToken.read()

    func pair(_ code: String) async {
        await work {
            var request = try self.request("pair")
            request.httpMethod = "POST"
            request.httpBody = try JSONEncoder().encode(["code": code.trimmingCharacters(in: .whitespaces)])
            let found = try JSONDecoder().decode(PCPairing.self, from: try await self.data(request))
            guard PCToken.write(found.token) else {
                throw PCError(errorDescription: "Could not save the pairing on this iPhone.")
            }
            self.token = found.token
            self.paired = true
            self.status = "Paired with \(found.name)"
            try await self.loadList()
        }
    }

    func refresh() async {
        await work {
            try await self.loadList()
        }
    }

    func forget() {
        _ = PCToken.write(nil)
        token = nil
        paired = false
        songs = []
        status = ""
    }

    func get(_ wanted: [PCSong], player: SongPlayer) async {
        await work {
            UIApplication.shared.isIdleTimerDisabled = true
            defer { UIApplication.shared.isIdleTimerDisabled = false }
            var count = 0
            for song in wanted where !song.onPhone {
                self.status = "Getting \(count + 1): \(song.title)"
                try await self.save(song)
                count += 1
                self.saved += 1
            }
            self.status = count == 1 ? "Added 1 song" : "Added \(count) songs"
        }
        await player.refreshSongs()
    }

    private func save(_ song: PCSong) async throws {
        guard let target = song.target else {
            throw PCError(errorDescription: "The PC sent a file name the app can't use: \(song.name)")
        }
        let (temp, response) = try await URLSession.shared.download(for: request("song/\(song.id)/file"))
        try check(response)
        let size = try temp.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard size == song.size else {
            throw PCError(errorDescription: "\(song.title) arrived incomplete. Try again.")
        }
        let timing = SongInfo.timingFile(for: song.name)
        if song.lyrics && !FileManager.default.fileExists(atPath: timing.path) {
            let text = try await data(request("song/\(song.id)/lyrics"))
            try text.write(to: timing, options: .atomic)
        }
        try FileManager.default.moveItem(at: temp, to: target)
    }

    private func loadList() async throws {
        songs = try JSONDecoder().decode(PCSongList.self, from: try await data(request("songs"))).songs
        if songs.isEmpty {
            status = "No MP3 or M4A songs in your PC music folder."
        }
    }

    private func work(_ job: @MainActor () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        status = "Talking to your PC…"
        do {
            try await job()
            if status == "Talking to your PC…" {
                status = ""
            }
        } catch {
            status = error.localizedDescription
        }
    }

    private func request(_ path: String) throws -> URLRequest {
        let host = address.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "http://", with: "")
        guard !host.isEmpty,
              let url = URL(string: "http://\(host.contains(":") ? host : host + ":47800")/\(path)") else {
            throw PCError(errorDescription: "Type the address shown on your PC.")
        }
        var request = URLRequest(url: url, timeoutInterval: 60)
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func data(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response)
        return data
    }

    private func check(_ response: URLResponse) throws {
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch code {
        case 200: return
        case 401: throw PCError(errorDescription: "Your PC no longer knows this iPhone. Tap Forget and pair again.")
        case 403: throw PCError(errorDescription: "Wrong or expired code. Get a new one on your PC.")
        default: throw PCError(errorDescription: "Your PC answered with error \(code).")
        }
    }
}
