import CryptoKit
import Foundation
import Network
import Observation
import Security

struct Listen: Codable, Hashable, Sendable {
    var artist: String
    var track: String
    var album: String
    var started: Int
    var duration: Int
}

enum ScrobbleService: String, CaseIterable {
    case lastfm, listenbrainz

    var name: String {
        self == .lastfm ? "Last.fm" : "ListenBrainz"
    }
}

private enum ScrobbleFailure: LocalizedError {
    case rejected(String)
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .rejected(let text), .failed(let text): text
        }
    }
}

@MainActor @Observable
final class Scrobbler {
    static let shared = Scrobbler()

    private(set) var users: [ScrobbleService: String] = [:]
    private(set) var waiting: [ScrobbleService: Int] = [:]
    private(set) var problems: [ScrobbleService: String] = [:]
    @ObservationIgnored private var sending: Set<ScrobbleService> = []
    @ObservationIgnored private let monitor = NWPathMonitor()

    private init() {
        for service in ScrobbleService.allCases {
            if Secret.read(service.rawValue) != nil {
                users[service] = UserDefaults.standard.string(forKey: "scrobbleUser.\(service.rawValue)") ?? ""
            }
            waiting[service] = pending(service).count
        }
        monitor.pathUpdateHandler = { @Sendable path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in Scrobbler.shared.flush() }
        }
        monitor.start(queue: .global(qos: .utility))
    }

    func add(_ listen: Listen) {
        for service in users.keys {
            save(Array((pending(service) + [listen]).suffix(2000)), for: service)
        }
        flush()
    }

    func flush() {
        for service in users.keys {
            Task { await send(service) }
        }
    }

    func signIn(token: String) async {
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            var request = URLRequest(url: URL(string: "https://api.listenbrainz.org/1/validate-token")!)
            request.setValue("Token \(token)", forHTTPHeaderField: "Authorization")
            let reply = try await json(request).body
            guard reply["valid"] as? Bool == true, let user = reply["user_name"] as? String else {
                throw ScrobbleFailure.failed("That token was not accepted.")
            }
            try connect(.listenbrainz, user: user, secret: token)
        } catch {
            problems[.listenbrainz] = error.localizedDescription
        }
    }

    func signIn(username: String, password: String, key: String, secret: String) async {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let secret = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let reply = try await lastfm(["method": "auth.getMobileSession", "username": username,
                                          "password": password, "api_key": key], secret: secret)
            guard let session = reply["session"] as? [String: Any],
                  let user = session["name"] as? String, let token = session["key"] as? String else {
                throw ScrobbleFailure.failed("Last.fm did not return a session.")
            }
            try connect(.lastfm, user: user, secret: [key, secret, token].joined(separator: "\n"))
        } catch {
            problems[.lastfm] = error.localizedDescription
        }
    }

    func signOut(_ service: ScrobbleService) {
        Secret.write(nil, service.rawValue)
        UserDefaults.standard.removeObject(forKey: "scrobbleUser.\(service.rawValue)")
        users[service] = nil
        problems[service] = nil
        save([], for: service)
    }

    private func connect(_ service: ScrobbleService, user: String, secret: String) throws {
        guard Secret.write(secret, service.rawValue) else {
            throw ScrobbleFailure.failed("Could not save the sign-in on this iPhone.")
        }
        UserDefaults.standard.set(user, forKey: "scrobbleUser.\(service.rawValue)")
        users[service] = user
        problems[service] = nil
        flush()
    }

    private func pending(_ service: ScrobbleService) -> [Listen] {
        guard let data = UserDefaults.standard.data(forKey: "scrobbles.\(service.rawValue)") else { return [] }
        return (try? JSONDecoder().decode([Listen].self, from: data)) ?? []
    }

    private func save(_ listens: [Listen], for service: ScrobbleService) {
        UserDefaults.standard.set(try? JSONEncoder().encode(listens), forKey: "scrobbles.\(service.rawValue)")
        waiting[service] = listens.count
    }

    private func send(_ service: ScrobbleService) async {
        guard !sending.contains(service) else { return }
        sending.insert(service)
        defer { sending.remove(service) }
        var size = 50
        while users[service] != nil, let secret = Secret.read(service.rawValue) {
            let batch = Array(pending(service).prefix(size))
            if batch.isEmpty { return }
            do {
                if service == .lastfm {
                    try await scrobble(batch, secret: secret)
                } else {
                    try await submit(batch, token: secret)
                }
                problems[service] = nil
            } catch ScrobbleFailure.rejected(let text) {
                problems[service] = text
                if size > 1 {
                    size = 1
                    continue
                }
            } catch {
                problems[service] = error.localizedDescription
                return
            }
            let done = Set(batch)
            save(pending(service).filter { !done.contains($0) }, for: service)
        }
    }

    private func submit(_ batch: [Listen], token: String) async throws {
        let payload: [[String: Any]] = batch.map { listen in
            var track: [String: Any] = [
                "artist_name": listen.artist,
                "track_name": listen.track,
                "additional_info": ["duration": listen.duration, "submission_client": "Utabako"] as [String: Any]
            ]
            if !listen.album.isEmpty {
                track["release_name"] = listen.album
            }
            return ["listened_at": listen.started, "track_metadata": track]
        }
        var request = URLRequest(url: URL(string: "https://api.listenbrainz.org/1/submit-listens")!)
        request.httpMethod = "POST"
        request.setValue("Token \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "listen_type": batch.count == 1 ? "single" : "import",
            "payload": payload
        ] as [String: Any])
        let reply = try await json(request)
        if reply.status == 200 { return }
        let text = reply.body["error"] as? String ?? "ListenBrainz error \(reply.status)"
        if reply.status == 400 {
            throw ScrobbleFailure.rejected(text)
        }
        throw ScrobbleFailure.failed(text)
    }

    private func scrobble(_ batch: [Listen], secret: String) async throws {
        let parts = secret.components(separatedBy: "\n")
        guard parts.count == 3 else {
            throw ScrobbleFailure.failed("Sign in to Last.fm again.")
        }
        var fields = ["method": "track.scrobble", "api_key": parts[0], "sk": parts[2]]
        for (number, listen) in batch.enumerated() {
            fields["artist[\(number)]"] = listen.artist
            fields["track[\(number)]"] = listen.track
            fields["timestamp[\(number)]"] = String(listen.started)
            fields["duration[\(number)]"] = String(listen.duration)
            if !listen.album.isEmpty {
                fields["album[\(number)]"] = listen.album
            }
        }
        _ = try await lastfm(fields, secret: parts[1])
    }

    private func lastfm(_ fields: [String: String], secret: String) async throws -> [String: Any] {
        let base = fields.keys.sorted().map { $0 + (fields[$0] ?? "") }.joined() + secret
        var all = fields
        all["api_sig"] = Insecure.MD5.hash(data: Data(base.utf8)).map { String(format: "%02x", $0) }.joined()
        all["format"] = "json"
        let safe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        let body = all.map { key, value in
            "\(key.addingPercentEncoding(withAllowedCharacters: safe) ?? "")=\(value.addingPercentEncoding(withAllowedCharacters: safe) ?? "")"
        }.joined(separator: "&")
        var request = URLRequest(url: URL(string: "https://ws.audioscrobbler.com/2.0/")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(body.utf8)
        let reply = try await json(request)
        if let code = reply.body["error"] as? Int {
            let text = reply.body["message"] as? String ?? "Last.fm error \(code)"
            if code == 6 || code == 7 {
                throw ScrobbleFailure.rejected(text)
            }
            throw ScrobbleFailure.failed(text)
        }
        guard reply.status == 200 else {
            throw ScrobbleFailure.failed("Last.fm error \(reply.status)")
        }
        return reply.body
    }

    private func json(_ request: URLRequest) async throws -> (status: Int, body: [String: Any]) {
        let (data, response) = try await URLSession.shared.data(for: request)
        let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        return ((response as? HTTPURLResponse)?.statusCode ?? 0, body)
    }
}

private enum Secret {
    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "utabako.scrobble",
         kSecAttrAccount as String: account]
    }

    static func read(_ account: String) -> String? {
        var search = query(account)
        search[kSecReturnData as String] = true
        var found: CFTypeRef?
        guard SecItemCopyMatching(search as CFDictionary, &found) == errSecSuccess,
              let data = found as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func write(_ value: String?, _ account: String) -> Bool {
        SecItemDelete(query(account) as CFDictionary)
        guard let value else { return true }
        var item = query(account)
        item[kSecValueData as String] = Data(value.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }
}
