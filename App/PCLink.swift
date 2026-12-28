import AVFoundation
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

struct PCResult: Codable, Identifiable, Sendable {
    let id: String
    let title: String
    let artist: String
    let detail: String
    let cover: String?
}

struct PCDownload: Codable, Identifiable, Sendable {
    let id: Int
    var title: String
    var artist: String
    var state = "queued"
    var percent: Double?
    var error = ""

    var finished: Bool {
        ["done", "failed", "cancelled", "gone"].contains(state)
    }
}

struct PCWaiting: Codable, Identifiable, Sendable {
    var song: PCResult
    var note = ""

    var id: String { song.id }
}

private func stored<T: Decodable>(_ key: String) -> [T] {
    UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([T].self, from: $0) } ?? []
}

private func keep<T: Encodable>(_ list: [T], _ key: String) {
    UserDefaults.standard.set(try? JSONEncoder().encode(list), forKey: key)
}

private struct PCResults: Decodable {
    let songs: [PCResult]
}

extension PCResult {
    static func key(_ title: String) -> String {
        SongSearch.fold(title)
            .replacingOccurrences(of: "[\\(\\[【][^\\)\\]】]*(official|music video|\\bmv\\b|audio|lyric video)[^\\)\\]】]*[\\)\\]】]",
                                  with: "", options: .regularExpression)
            .filter { $0.isLetter || $0.isNumber }
    }

    var seconds: Int? {
        let parts = (detail.components(separatedBy: " · ").last ?? "").split(separator: ":").compactMap { Int($0) }
        return parts.count == 2 ? parts[0] * 60 + parts[1] : nil
    }

    private func repeats(_ other: PCResult) -> Bool {
        guard Self.key(title) == Self.key(other.title), Self.key(artist) == Self.key(other.artist) else { return false }
        guard let mine = seconds, let theirs = other.seconds else { return true }
        return abs(mine - theirs) <= 3
    }

    static func unique(_ list: [PCResult]) -> [PCResult] {
        list.reduce(into: []) { kept, result in
            if !kept.contains(where: { result.repeats($0) }) {
                kept.append(result)
            }
        }
    }
}

extension PCResult {
    private static let versions = ["karaoke", "カラオケ", "instrumental", "インスト", "off vocal", "offvocal", "cover",
                                   "カバー", "歌ってみた", "叩いてみた", "弾いてみた", "remix", "nightcore", "sped up",
                                   "slowed", "live", "acoustic", "piano", "drum", "russian"]

    private var versionWords: Set<String> {
        let text = SongSearch.fold("\(title) \(artist)")
        return Set(Self.versions.filter { word in
            let folded = SongSearch.fold(word)
            guard folded.allSatisfy(\.isASCII) else { return text.contains(folded) }
            return text.range(of: "\\b\(folded)\\b", options: .regularExpression) != nil
        })
    }

    private var plainTitle: String {
        let bare = title.replacingOccurrences(of: "[\\(\\[（【][^\\)\\]）】]*[\\)\\]）】]", with: "", options: .regularExpression)
        let key = Self.key(bare)
        return key.isEmpty ? Self.key(title) : key
    }

    private static func otherScript(_ first: String, _ second: String) -> Bool {
        first.allSatisfy(\.isASCII) != second.allSatisfy(\.isASCII)
    }

    static func match(_ wanted: PCResult, in found: [PCResult]) -> PCResult? {
        let artist = key(wanted.artist)
        let allowed = wanted.versionWords
        var fallback: PCResult?
        for result in found where result.versionWords.isSubset(of: allowed) {
            let other = key(result.artist)
            let sameArtist = !artist.isEmpty && !other.isEmpty && (artist.contains(other) || other.contains(artist))
            let sameTitle = wanted.plainTitle == result.plainTitle
            var gap: Int?
            if let mine = wanted.seconds, let theirs = result.seconds {
                gap = abs(mine - theirs)
            }
            if sameTitle && sameArtist && (gap ?? 0) <= 15 {
                return result
            }
            guard fallback == nil, let gap, gap <= 1 else { continue }
            if (sameArtist && otherScript(wanted.title, result.title))
                || (sameTitle && otherScript(wanted.artist, result.artist)) {
                fallback = result
            }
        }
        return fallback
    }
}

private struct PCHome: Decodable {
    let top: [PCResult]
    let releases: [PCResult]
}

private struct PCTaste: Encodable {
    let artists: [String]
    let have: [String]
}

private struct PCQueued: Decodable {
    let id: Int
}

private struct PCJob: Decodable {
    let title: String
    let artist: String
    let state: String
    let percent: Double?
    let error: String
    let song: String
}

private struct PCSyncNew: Encodable {
    let name: String
    let title: String
    let artist: String
    let lyrics: String
    let duration: Double
}

private struct PCSyncID: Decodable {
    let id: String
}

private struct PCSync: Decodable {
    let state: String
    let message: String
    let lrc: String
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
    private(set) var results: [PCResult] = []
    private(set) var suggestions: [PCResult] = stored("pcSuggestions") {
        didSet { keep(suggestions, "pcSuggestions") }
    }
    private(set) var suggestedFrom: [String] = stored("pcSuggestedFrom") {
        didSet { keep(suggestedFrom, "pcSuggestedFrom") }
    }
    private(set) var waiting: [PCWaiting] = stored("pcWaiting") {
        didSet { keep(waiting, "pcWaiting") }
    }
    private(set) var online = false
    @ObservationIgnored private var sending = false
    @ObservationIgnored private var polling = false
    private(set) var albums: [PCResult] = []
    private(set) var top: [PCResult] = stored("pcTop") {
        didSet { keep(top, "pcTop") }
    }
    private(set) var releases: [PCResult] = []
    private(set) var looking = false
    private(set) var downloads: [PCDownload] = (UserDefaults.standard.data(forKey: "pcDownloads")
        .flatMap { try? JSONDecoder().decode([PCDownload].self, from: $0) }) ?? [] {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(downloads), forKey: "pcDownloads") }
    }
    private(set) var syncing = false
    private(set) var syncStatus = ""
    @ObservationIgnored private var token = PCToken.read()
    @ObservationIgnored private var pollProblem = ""

    func autoSync(_ pasted: String, player: SongPlayer) async {
        let name = player.fileName
        guard !syncing, !name.isEmpty else { return }
        syncing = true
        defer { syncing = false }
        syncStatus = "Sending the song to your PC…"
        do {
            let file = URL.documentsDirectory.appending(path: name)
            var lyrics = pasted
            if lyrics.isEmpty {
                let own = try await AVURLAsset(url: file).load(.lyrics) ?? ""
                if SongInfo.parse(own).isEmpty {
                    lyrics = own
                }
            }
            var start = try request("sync")
            start.httpMethod = "POST"
            start.httpBody = try JSONEncoder().encode(PCSyncNew(
                name: name, title: player.song.title, artist: player.song.artist,
                lyrics: lyrics, duration: player.duration))
            let id = try JSONDecoder().decode(PCSyncID.self, from: try await data(start)).id
            var upload = try request("sync/\(id)")
            upload.httpMethod = "PUT"
            let (_, response) = try await URLSession.shared.upload(for: upload, fromFile: file)
            try check(response)
            while true {
                try await Task.sleep(for: .seconds(2))
                let found = try JSONDecoder().decode(PCSync.self, from: try await data(request("sync/\(id)")))
                if found.state == "failed" {
                    throw PCError(errorDescription: found.message)
                }
                if found.state == "done" {
                    guard !SongInfo.parse(found.lrc).isEmpty else {
                        throw PCError(errorDescription: "Your PC sent no timed lyrics.")
                    }
                    try found.lrc.write(to: SongInfo.timingFile(for: name), atomically: true, encoding: .utf8)
                    if player.fileName == name {
                        await player.reloadLyrics()
                    }
                    syncStatus = found.message.isEmpty ? "Lyrics timed and saved." : found.message
                    return
                }
                syncStatus = found.message
            }
        } catch {
            syncStatus = error.localizedDescription
        }
    }

    func clearResults() {
        results = []
        albums = []
        looking = false
        status = ""
    }

    func find(_ text: String, albumsOnly: Bool = false) async {
        looking = true
        status = ""
        do {
            var found: [PCResult] = []
            var fromPC = paired && online
            if fromPC {
                do {
                    let path = albumsOnly ? "albums" : "search"
                    found = try await matches(for: text, path: path)
                    if found.isEmpty, let kana = SongSearch.kana(text) {
                        found = try await matches(for: kana, path: path)
                    }
                } catch is URLError where !Task.isCancelled {
                    online = false
                    fromPC = false
                }
            }
            if !fromPC {
                try await Task.sleep(for: .milliseconds(500))
                found = try await AppleSongs.search(text)
                if found.isEmpty, let kana = SongSearch.kana(text) {
                    found = try await AppleSongs.search(kana)
                }
            }
            try Task.checkCancellation()
            if albumsOnly && fromPC {
                albums = found
            } else {
                results = PCResult.unique(found)
            }
            status = found.isEmpty ? "Nothing found." : ""
        } catch {
            if Task.isCancelled {
                return
            }
            status = error.localizedDescription
        }
        looking = false
    }

    private func matches(for text: String, path: String) async throws -> [PCResult] {
        var parts = URLComponents()
        parts.queryItems = [URLQueryItem(name: "q", value: text)]
        let query = (parts.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B")
        let (body, response) = try await URLSession.shared.data(for: request("\(path)?\(query)"))
        if (response as? HTTPURLResponse)?.statusCode == 404 {
            throw PCError(errorDescription: "Update Utabako on your PC to search albums.")
        }
        try check(response)
        return try JSONDecoder().decode(PCResults.self, from: body).songs
    }

    func loadHome() async {
        if paired && online {
            do {
                let (body, response) = try await URLSession.shared.data(for: request("home"))
                if (response as? HTTPURLResponse)?.statusCode == 404 {
                    throw PCError(errorDescription: "Update Utabako on your PC to see top songs and new releases.")
                }
                try check(response)
                let found = try JSONDecoder().decode(PCHome.self, from: body)
                top = PCResult.unique(found.top)
                releases = found.releases
            } catch is URLError {
                if !Task.isCancelled {
                    online = false
                }
            } catch {
                if !Task.isCancelled {
                    status = error.localizedDescription
                }
            }
        } else if top.isEmpty, let found = try? await AppleSongs.top() {
            top = found
        }
    }

    func suggest(artists: [String], have: [String]) async {
        guard !artists.isEmpty else { return }
        if paired && online {
            do {
                var ask = try request("discover")
                ask.httpMethod = "POST"
                ask.httpBody = try JSONEncoder().encode(PCTaste(artists: artists, have: Array(have.prefix(1000))))
                suggestions = PCResult.unique(try JSONDecoder().decode(PCResults.self, from: try await data(ask)).songs)
                suggestedFrom = artists
            } catch {
                if !Task.isCancelled {
                    status = error.localizedDescription
                }
            }
        } else {
            let found = await AppleSongs.suggestions(for: artists)
            if !found.isEmpty && !Task.isCancelled {
                suggestions = found
                suggestedFrom = artists
            }
        }
    }

    func tracks(of album: PCResult) async throws -> [PCResult] {
        let body = try await data(request("album/\(album.id)"))
        return try JSONDecoder().decode(PCResults.self, from: body).songs
    }

    func download(_ result: PCResult) async {
        add(result)
        await send()
    }

    func download(all wanted: [PCResult]) async {
        wanted.forEach(add)
        status = wanted.count == 1 ? "Added 1 song to Downloads." : "Added \(wanted.count) songs to Downloads."
        await send()
    }

    func drop(_ item: PCWaiting) {
        waiting.removeAll { $0.id == item.id }
    }

    func connect() async -> Bool {
        guard paired else { return false }
        do {
            var ping = try request("jobs/0")
            ping.timeoutInterval = 4
            let (_, response) = try await URLSession.shared.data(for: ping)
            let code = (response as? HTTPURLResponse)?.statusCode
            online = code == 200 || code == 404
            if code == 401 {
                status = "Your PC no longer knows this iPhone. Tap Forget and pair again."
            }
        } catch {
            if !Task.isCancelled {
                online = false
            }
        }
        return online
    }

    func sync(player: SongPlayer, always: Bool = false) async {
        guard always || !waiting.isEmpty || downloads.contains(where: { !$0.finished }) else { return }
        guard await connect() else { return }
        await sendWaiting()
        await poll(player: player)
    }

    private func add(_ result: PCResult) {
        if let place = waiting.firstIndex(where: { $0.id == result.id }) {
            waiting[place].note = ""
        } else {
            waiting.append(PCWaiting(song: result))
        }
    }

    private func send() async {
        if await connect() {
            await sendWaiting()
        }
    }

    private func sendWaiting() async {
        guard !sending else { return }
        sending = true
        defer { sending = false }
        while let item = waiting.first(where: { $0.note.isEmpty }) {
            do {
                var wanted = item.song
                if wanted.id.hasPrefix("itunes-") {
                    var found = try await matches(for: "\(wanted.title) \(wanted.artist)", path: "search")
                    var picked = PCResult.match(wanted, in: found)
                    if picked == nil {
                        found = try await matches(for: wanted.title, path: "search")
                        picked = PCResult.match(wanted, in: found)
                    }
                    guard let picked else {
                        if let place = waiting.firstIndex(where: { $0.id == item.id }) {
                            waiting[place].note = "No sure match. Tap to choose."
                        }
                        continue
                    }
                    wanted = picked
                }
                guard waiting.contains(where: { $0.id == item.id }) else { continue }
                try await queue(wanted)
                drop(item)
            } catch is URLError {
                if !Task.isCancelled {
                    online = false
                }
                return
            } catch {
                status = error.localizedDescription
                if let place = waiting.firstIndex(where: { $0.id == item.id }) {
                    waiting[place].note = "Your PC couldn't add it. Tap to choose."
                }
            }
        }
    }

    private func queue(_ result: PCResult) async throws {
        var ask = try request("jobs")
        ask.httpMethod = "POST"
        var wanted = ["id": result.id]
        if let quality = UserDefaults.standard.string(forKey: "downloadQuality"), !quality.isEmpty {
            wanted["quality"] = quality
        }
        ask.httpBody = try JSONEncoder().encode(wanted)
        let job = try JSONDecoder().decode(PCQueued.self, from: try await data(ask))
        downloads.removeAll { $0.id == job.id }
        downloads.insert(PCDownload(id: job.id, title: result.title, artist: result.artist), at: 0)
    }

    func clearFinished() {
        downloads.removeAll(where: \.finished)
    }

    func poll(player: SongPlayer) async {
        guard paired, !busy, !polling else { return }
        polling = true
        defer { polling = false }
        var problem = ""
        for item in downloads where !item.finished {
            do {
                try await update(item, player: player)
            } catch is CancellationError {
                return
            } catch let error as URLError {
                if error.code == .cancelled {
                    return
                }
                online = false
                break
            } catch {
                problem = "\(item.title): \(error.localizedDescription)"
            }
        }
        if !problem.isEmpty {
            status = problem
        } else if status == pollProblem {
            status = ""
        }
        pollProblem = problem
    }

    private func update(_ item: PCDownload, player: SongPlayer) async throws {
        let (body, response) = try await URLSession.shared.data(for: request("jobs/\(item.id)"))
        var changed = item
        if (response as? HTTPURLResponse)?.statusCode == 404 {
            changed.state = "gone"
        } else {
            try check(response)
            let job = try JSONDecoder().decode(PCJob.self, from: body)
            changed.title = job.title.isEmpty ? item.title : job.title
            changed.artist = job.artist.isEmpty ? item.artist : job.artist
            changed.state = job.state
            changed.percent = job.percent
            changed.error = job.error
            if job.state == "done" {
                guard !busy else { return }
                busy = true
                defer { busy = false }
                try await loadList()
                if let song = songs.first(where: { $0.id == job.song }) {
                    if !song.onPhone {
                        try await save(song)
                        saved += 1
                        await player.refreshSongs()
                    }
                } else {
                    changed.error = "Saved on your PC, but it can't be sent to this iPhone."
                }
            }
        }
        if let place = downloads.firstIndex(where: { $0.id == item.id }) {
            downloads[place] = changed
        }
    }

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
            self.online = true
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
        online = false
        songs = []
        results = []
        albums = []
        top = []
        releases = []
        suggestions = []
        suggestedFrom = []
        downloads = []
        status = ""
    }

    func get(_ wanted: [PCSong], player: SongPlayer) async {
        await work {
            UIApplication.shared.isIdleTimerDisabled = true
            defer { UIApplication.shared.isIdleTimerDisabled = false }
            var count = 0
            var problems: [String] = []
            for song in wanted where !song.onPhone {
                self.status = "Getting \(count + 1): \(song.title)"
                do {
                    try await self.save(song)
                    count += 1
                    self.saved += 1
                } catch let error as PCError {
                    problems.append(error.localizedDescription)
                }
            }
            let added = count == 1 ? "Added 1 song" : "Added \(count) songs"
            self.status = problems.first.map { "\(added). \(problems.count) failed: \($0)" } ?? added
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
        let host = address.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "https://", with: "")
            .replacingOccurrences(of: "http://", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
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
