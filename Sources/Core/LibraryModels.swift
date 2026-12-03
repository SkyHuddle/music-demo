import Foundation

// The user's library as plain Codable values. Persisted as one versioned JSON document by
// LibraryStore through the LibraryPersistence protocol (to be replaced by SQLite later).

struct LibraryTrack: Codable, Hashable, Sendable, Identifiable {
    /// YouTube video id.
    var id: String
    var title: String
    var artist: String
    var album: String?
    var thumbnailURL: URL?
    var durationSeconds: Int?
    var embeddable: Bool?
    /// Procedural cover description for items without a thumbnail (see ProceduralCover).
    var coverSeed: String?

    init(
        id: String,
        title: String,
        artist: String,
        album: String? = nil,
        thumbnailURL: URL? = nil,
        durationSeconds: Int? = nil,
        embeddable: Bool? = nil,
        coverSeed: String? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.thumbnailURL = thumbnailURL
        self.durationSeconds = durationSeconds
        self.embeddable = embeddable
        self.coverSeed = coverSeed
    }

    init(_ item: VideoItem) {
        self.init(
            id: item.id,
            title: item.title,
            artist: item.channelTitle,
            album: item.album,
            thumbnailURL: item.thumbnailURL,
            durationSeconds: item.durationSeconds,
            embeddable: item.embeddable,
            coverSeed: item.coverSeed
        )
    }

    var videoItem: VideoItem {
        VideoItem(
            id: id,
            title: title,
            channelTitle: artist,
            thumbnailURL: thumbnailURL,
            durationSeconds: durationSeconds,
            embeddable: embeddable,
            album: album,
            coverSeed: coverSeed
        )
    }
}

struct PlaylistEntry: Codable, Hashable, Sendable, Identifiable {
    var id: UUID
    var trackID: String
    var addedAt: Date
}

struct Playlist: Codable, Hashable, Sendable, Identifiable {
    var id: UUID
    var name: String
    var entries: [PlaylistEntry]
    var createdAt: Date
    var updatedAt: Date
    var lastPlayedAt: Date?
}

struct FavouriteEntry: Codable, Hashable, Sendable {
    var trackID: String
    var addedAt: Date
}

struct RecentEntry: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable {
        case track, playlist
    }

    var kind: Kind
    /// Track id or playlist UUID string.
    var id: String
    var playedAt: Date
}

enum PinRef: Codable, Hashable, Sendable {
    case liked
    case playlist(UUID)
}

struct LibrarySnapshot: Codable, Equatable, Sendable {
    static let currentVersion = 1

    var version: Int = LibrarySnapshot.currentVersion
    /// Every track referenced by favourites, playlists or recents, by id.
    var tracks: [String: LibraryTrack] = [:]
    var favourites: [FavouriteEntry] = []
    var playlists: [Playlist] = []
    var recents: [RecentEntry] = []
    var pins: [PinRef] = []

    static let maxRecents = 60
}

/// Encodes/decodes the library document and migrates older versions.
///
/// - v0 (pre-release, no `version` key): `{"favourites": ["<videoId>", ...], "tracks": [LibraryTrack]}`.
/// - v1: `LibrarySnapshot`.
enum LibraryCodec {

    enum DecodeError: Error, Equatable {
        case unsupportedVersion(Int)
    }

    private struct Header: Decodable {
        let version: Int?
    }

    private struct LegacyV0: Decodable {
        let favourites: [String]?
        let tracks: [LibraryTrack]?
    }

    static func encode(_ snapshot: LibrarySnapshot) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(snapshot)
    }

    static func decode(_ data: Data) throws -> LibrarySnapshot {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let version = try decoder.decode(Header.self, from: data).version ?? 0
        if version > LibrarySnapshot.currentVersion {
            throw DecodeError.unsupportedVersion(version)
        }
        if version == 0 {
            return migrate(try decoder.decode(LegacyV0.self, from: data))
        }
        return try decoder.decode(LibrarySnapshot.self, from: data)
    }

    private static func migrate(_ legacy: LegacyV0) -> LibrarySnapshot {
        var snapshot = LibrarySnapshot()
        for track in legacy.tracks ?? [] {
            snapshot.tracks[track.id] = track
        }
        var seen = Set<String>()
        for id in legacy.favourites ?? [] where seen.insert(id).inserted {
            snapshot.favourites.append(FavouriteEntry(trackID: id, addedAt: Date(timeIntervalSince1970: 0)))
            if snapshot.tracks[id] == nil {
                snapshot.tracks[id] = LibraryTrack(id: id, title: id, artist: "")
            }
        }
        return snapshot
    }
}

/// Human-readable durations for stats lines.
enum DurationText {
    /// "2 hr 41 min", "45 min", "1 min" (0 -> "0 min").
    static func long(seconds: Int) -> String {
        let minutes = (max(seconds, 0) + 30) / 60
        let hours = minutes / 60
        let rest = minutes % 60
        if hours > 0 {
            return rest > 0 ? "\(hours) hr \(rest) min" : "\(hours) hr"
        }
        return "\(minutes) min"
    }

    /// "3:07", "1:02:03"; "--:--" for unknown.
    static func clock(seconds: Double?) -> String {
        guard let seconds, seconds.isFinite, seconds >= 0 else { return "--:--" }
        let total = Int(seconds.rounded(.down))
        let h = total / 3_600
        let m = (total % 3_600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%d:%02d", m, s)
    }
}
