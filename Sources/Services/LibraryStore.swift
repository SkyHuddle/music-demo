import Foundation
import Observation

/// Where the library document lives. One implementation writes JSON to Application Support; the
/// protocol is the seam for the planned SQLite store.
protocol LibraryPersistence: Sendable {
    func load() throws -> LibrarySnapshot?
    func save(_ snapshot: LibrarySnapshot) throws
}

/// `Application Support/library.json`, written atomically (temp file + rename).
struct JSONFileLibraryPersistence: LibraryPersistence {
    let url: URL

    static var defaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("library.json")
    }

    func load() throws -> LibrarySnapshot? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try LibraryCodec.decode(Data(contentsOf: url))
    }

    func save(_ snapshot: LibrarySnapshot) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try LibraryCodec.encode(snapshot).write(to: url, options: [.atomic])
    }
}

/// Never touches disk (DEBUG demo data, previews, tests).
struct EphemeralLibraryPersistence: LibraryPersistence {
    let initial: LibrarySnapshot?

    func load() throws -> LibrarySnapshot? { initial }
    func save(_ snapshot: LibrarySnapshot) throws {}
}

struct PlaylistRow: Identifiable, Hashable {
    let entry: PlaylistEntry
    let item: VideoItem
    var id: UUID { entry.id }
}

enum PlaylistSort: String, CaseIterable, Identifiable, Sendable {
    case recentlyPlayed, recentlyAdded, title
    var id: String { rawValue }
    var label: String {
        switch self {
        case .recentlyPlayed: return "Recently played"
        case .recentlyAdded: return "Recently added"
        case .title: return "Title"
        }
    }
}

enum TrackSort: String, CaseIterable, Identifiable, Sendable {
    case custom, title, artist, recentlyAdded
    var id: String { rawValue }
    var label: String {
        switch self {
        case .custom: return "Custom order"
        case .title: return "Title"
        case .artist: return "Artist"
        case .recentlyAdded: return "Recently added"
        }
    }
}

@MainActor
@Observable
final class LibraryStore {

    private(set) var snapshot: LibrarySnapshot
    private(set) var lastError: String?

    @ObservationIgnored private let persistence: any LibraryPersistence
    @ObservationIgnored private let log: EventLog?

    init(persistence: any LibraryPersistence, log: EventLog? = nil) {
        self.persistence = persistence
        self.log = log
        do {
            snapshot = try persistence.load() ?? LibrarySnapshot()
        } catch {
            snapshot = LibrarySnapshot()
            lastError = "Couldn't read your library (\(error))."
            log?.log(.app, "library_load_failed", ["error": String(String(describing: error).prefix(200))])
        }
    }

    // MARK: Queries

    var playlists: [Playlist] { snapshot.playlists }
    var isEmpty: Bool { snapshot.playlists.isEmpty && snapshot.favourites.isEmpty && snapshot.recents.isEmpty }

    func playlist(_ id: UUID) -> Playlist? {
        snapshot.playlists.first { $0.id == id }
    }

    func item(_ trackID: String) -> VideoItem? {
        snapshot.tracks[trackID]?.videoItem
    }

    func rows(in playlist: Playlist) -> [PlaylistRow] {
        playlist.entries.compactMap { entry in
            item(entry.trackID).map { PlaylistRow(entry: entry, item: $0) }
        }
    }

    func items(in playlist: Playlist) -> [VideoItem] {
        rows(in: playlist).map(\.item)
    }

    var likedItems: [VideoItem] {
        snapshot.favourites.sorted { $0.addedAt > $1.addedAt }.compactMap { item($0.trackID) }
    }

    func isFavourite(_ trackID: String) -> Bool {
        snapshot.favourites.contains { $0.trackID == trackID }
    }

    /// Every song in a playlist or liked, once each.
    var allSongs: [VideoItem] {
        var seen = Set<String>()
        var result: [VideoItem] = []
        let ids = snapshot.favourites.map(\.trackID) + snapshot.playlists.flatMap { $0.entries.map(\.trackID) }
        for id in ids where seen.insert(id).inserted {
            if let item = item(id) { result.append(item) }
        }
        return result
    }

    var recentTracks: [VideoItem] {
        snapshot.recents.filter { $0.kind == .track }.compactMap { item($0.id) }
    }

    func totalSeconds(of items: [VideoItem]) -> Int {
        items.reduce(0) { $0 + ($1.durationSeconds ?? 0) }
    }

    /// "Mostly <artist>" when one artist has at least 40% of the songs.
    func dominantArtist(in items: [VideoItem]) -> String? {
        guard items.count >= 3 else { return nil }
        let counts = Dictionary(items.map { ($0.channelTitle, 1) }, uniquingKeysWith: +)
        guard let top = counts.max(by: { $0.value < $1.value }), Double(top.value) / Double(items.count) >= 0.4 else {
            return nil
        }
        return top.key
    }

    func isPinned(_ ref: PinRef) -> Bool { snapshot.pins.contains(ref) }

    func contains(_ trackID: String, inPlaylist id: UUID) -> Bool {
        playlist(id)?.entries.contains { $0.trackID == trackID } ?? false
    }

    func sortedPlaylists(_ sort: PlaylistSort) -> [Playlist] {
        switch sort {
        case .recentlyPlayed:
            return snapshot.playlists.sorted { ($0.lastPlayedAt ?? $0.updatedAt) > ($1.lastPlayedAt ?? $1.updatedAt) }
        case .recentlyAdded:
            return snapshot.playlists.sorted { $0.createdAt > $1.createdAt }
        case .title:
            return snapshot.playlists.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }

    // MARK: Mutations (each one saves)

    private func commit(_ event: String, _ change: (inout LibrarySnapshot) -> Void) {
        var next = snapshot
        change(&next)
        snapshot = next
        do {
            try persistence.save(next)
            lastError = nil
        } catch {
            lastError = "Couldn't save your library."
            log?.log(.app, "library_save_failed", ["change": event, "error": String(String(describing: error).prefix(200))])
        }
    }

    private static func upsert(_ item: VideoItem, into snapshot: inout LibrarySnapshot) {
        var track = LibraryTrack(item)
        if let existing = snapshot.tracks[item.id] {
            // Keep library-only metadata the incoming item may not carry.
            track.album = track.album ?? existing.album
            track.coverSeed = track.coverSeed ?? existing.coverSeed
            track.durationSeconds = track.durationSeconds ?? existing.durationSeconds
            track.thumbnailURL = track.thumbnailURL ?? existing.thumbnailURL
        }
        snapshot.tracks[item.id] = track
    }

    func toggleFavourite(_ item: VideoItem) {
        let wasFavourite = isFavourite(item.id)
        commit("favourite") { snapshot in
            if wasFavourite {
                snapshot.favourites.removeAll { $0.trackID == item.id }
            } else {
                Self.upsert(item, into: &snapshot)
                snapshot.favourites.append(FavouriteEntry(trackID: item.id, addedAt: Date()))
            }
        }
    }

    @discardableResult
    func createPlaylist(name: String, items: [VideoItem] = []) -> UUID {
        let id = UUID()
        let now = Date()
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        commit("create_playlist") { snapshot in
            for item in items { Self.upsert(item, into: &snapshot) }
            snapshot.playlists.append(Playlist(
                id: id,
                name: trimmed.isEmpty ? "New Playlist" : trimmed,
                entries: items.map { PlaylistEntry(id: UUID(), trackID: $0.id, addedAt: now) },
                createdAt: now,
                updatedAt: now
            ))
        }
        return id
    }

    func renamePlaylist(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        commit("rename_playlist") { snapshot in
            guard let index = snapshot.playlists.firstIndex(where: { $0.id == id }) else { return }
            snapshot.playlists[index].name = trimmed
            snapshot.playlists[index].updatedAt = Date()
        }
    }

    func deletePlaylist(_ id: UUID) {
        commit("delete_playlist") { snapshot in
            snapshot.playlists.removeAll { $0.id == id }
            snapshot.pins.removeAll { $0 == .playlist(id) }
            snapshot.recents.removeAll { $0.kind == .playlist && $0.id == id.uuidString }
        }
    }

    /// Adds the items to each playlist, skipping songs a playlist already has.
    func add(_ items: [VideoItem], toPlaylists ids: Set<UUID>) {
        guard !items.isEmpty, !ids.isEmpty else { return }
        let now = Date()
        commit("add_to_playlists") { snapshot in
            for item in items { Self.upsert(item, into: &snapshot) }
            for index in snapshot.playlists.indices where ids.contains(snapshot.playlists[index].id) {
                let existing = Set(snapshot.playlists[index].entries.map(\.trackID))
                let new = items.filter { !existing.contains($0.id) }
                guard !new.isEmpty else { continue }
                snapshot.playlists[index].entries += new.map { PlaylistEntry(id: UUID(), trackID: $0.id, addedAt: now) }
                snapshot.playlists[index].updatedAt = now
            }
        }
    }

    func removeEntries(_ entryIDs: Set<UUID>, fromPlaylist id: UUID) {
        commit("remove_entries") { snapshot in
            guard let index = snapshot.playlists.firstIndex(where: { $0.id == id }) else { return }
            snapshot.playlists[index].entries.removeAll { entryIDs.contains($0.id) }
            snapshot.playlists[index].updatedAt = Date()
        }
    }

    func moveEntries(inPlaylist id: UUID, fromOffsets source: IndexSet, toOffset destination: Int) {
        commit("move_entries") { snapshot in
            guard let index = snapshot.playlists.firstIndex(where: { $0.id == id }) else { return }
            snapshot.playlists[index].entries.moveElements(fromOffsets: source, toOffset: destination)
            snapshot.playlists[index].updatedAt = Date()
        }
    }

    func recordPlay(_ item: VideoItem, playlistID: UUID?) {
        let now = Date()
        commit("record_play") { snapshot in
            Self.upsert(item, into: &snapshot)
            snapshot.recents.removeAll { $0.kind == .track && $0.id == item.id }
            snapshot.recents.insert(RecentEntry(kind: .track, id: item.id, playedAt: now), at: 0)
            if let playlistID, let index = snapshot.playlists.firstIndex(where: { $0.id == playlistID }) {
                snapshot.playlists[index].lastPlayedAt = now
                snapshot.recents.removeAll { $0.kind == .playlist && $0.id == playlistID.uuidString }
                snapshot.recents.insert(RecentEntry(kind: .playlist, id: playlistID.uuidString, playedAt: now), at: 0)
            }
            if snapshot.recents.count > LibrarySnapshot.maxRecents {
                snapshot.recents.removeLast(snapshot.recents.count - LibrarySnapshot.maxRecents)
            }
        }
    }

    func togglePin(_ ref: PinRef) {
        commit("pin") { snapshot in
            if let index = snapshot.pins.firstIndex(of: ref) {
                snapshot.pins.remove(at: index)
            } else {
                snapshot.pins.append(ref)
            }
        }
    }

    /// Undo: puts back a snapshot taken before a change.
    func restore(_ previous: LibrarySnapshot) {
        commit("undo") { snapshot in
            snapshot = previous
        }
    }

    /// Writes the library document to a temporary file for sharing.
    func exportFile() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Library.json")
        try LibraryCodec.encode(snapshot).write(to: url, options: [.atomic])
        return url
    }
}
