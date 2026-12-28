import AppIntents
import Foundation
import Observation
import SwiftUI

struct Playlist: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var songs: [String] = []
    var updatedAt = Date()
}

@MainActor @Observable
final class PlaylistStore {
    static let shared = PlaylistStore()

    private(set) var lists: [Playlist] = []
    private(set) var problem: String?
    @ObservationIgnored private let file = URL.documentsDirectory.appending(path: "playlists.json")
    @ObservationIgnored private var canSave = true

    private init() {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            lists = try JSONDecoder().decode([Playlist].self, from: Data(contentsOf: file))
        } catch {
            canSave = false
            problem = "Could not read your playlists, so changes are not saved."
        }
    }

    func create(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        lists.append(Playlist(name: trimmed))
        save()
    }

    func delete(_ id: UUID) {
        lists.removeAll { $0.id == id }
        CoverStore.shared.remove(id.uuidString)
        save()
    }

    func rename(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let index = lists.firstIndex(where: { $0.id == id }) else { return }
        lists[index].name = trimmed
        lists[index].updatedAt = Date()
        save()
    }

    func move(from: IndexSet, to: Int) {
        lists.move(fromOffsets: from, toOffset: to)
        save()
    }

    func reorder(_ songs: [String], in id: UUID) {
        guard let index = lists.firstIndex(where: { $0.id == id }) else { return }
        let missing = lists[index].songs.filter { !songs.contains($0) }
        lists[index].songs = songs + missing
        lists[index].updatedAt = Date()
        save()
    }

    func toggle(_ song: String, in id: UUID) {
        guard let index = lists.firstIndex(where: { $0.id == id }) else { return }
        if lists[index].songs.contains(song) {
            lists[index].songs.removeAll { $0 == song }
        } else {
            lists[index].songs.append(song)
        }
        lists[index].updatedAt = Date()
        save()
    }

    func forget(_ song: String) {
        guard lists.contains(where: { $0.songs.contains(song) }) else { return }
        for index in lists.indices {
            lists[index].songs.removeAll { $0 == song }
        }
        save()
    }

    private func save() {
        guard canSave else { return }
        do {
            try JSONEncoder().encode(lists).write(to: file, options: .atomic)
            UtabakoShortcuts.updateAppShortcutParameters()
        } catch {
            problem = "Could not save: \(error.localizedDescription)"
        }
    }
}
