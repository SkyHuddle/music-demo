import Foundation
import Testing
@testable import Prototype

@Suite("Library document: encode, decode, migrate")
struct LibraryCodecTests {

    private static func sample() -> LibrarySnapshot {
        let date = Date(timeIntervalSince1970: 1_764_000_000) // whole seconds survive ISO 8601
        var snapshot = LibrarySnapshot()
        snapshot.tracks["a"] = LibraryTrack(id: "a", title: "Amber Line", artist: "Ren Hoshida", album: "Sodium Hour", durationSeconds: 238, embeddable: true, coverSeed: "bridge:night:X")
        snapshot.tracks["b"] = LibraryTrack(id: "b", title: "Halflight", artist: "Aurelia Dunn", thumbnailURL: URL(string: "https://i.ytimg.com/vi/b/mqdefault.jpg"))
        let id = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        snapshot.playlists = [Playlist(
            id: id,
            name: "Late Drives",
            entries: [PlaylistEntry(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!, trackID: "a", addedAt: date)],
            createdAt: date,
            updatedAt: date,
            lastPlayedAt: nil
        )]
        snapshot.favourites = [FavouriteEntry(trackID: "b", addedAt: date)]
        snapshot.recents = [RecentEntry(kind: .track, id: "a", playedAt: date), RecentEntry(kind: .playlist, id: id.uuidString, playedAt: date)]
        snapshot.pins = [.liked, .playlist(id)]
        return snapshot
    }

    @Test func roundTrip() throws {
        let snapshot = Self.sample()
        let data = try LibraryCodec.encode(snapshot)
        #expect(try LibraryCodec.decode(data) == snapshot)
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("\"version\" : 1"))
    }

    @Test func newerVersionIsRejected() {
        let data = Data(#"{"version": 99, "tracks": {}}"#.utf8)
        #expect(throws: LibraryCodec.DecodeError.unsupportedVersion(99)) {
            try LibraryCodec.decode(data)
        }
    }

    @Test func versionZeroIsMigrated() throws {
        let data = Data(#"""
        {"favourites": ["x", "y", "x"],
         "tracks": [{"id": "x", "title": "Song X", "artist": "Artist"}]}
        """#.utf8)
        let snapshot = try LibraryCodec.decode(data)
        #expect(snapshot.version == LibrarySnapshot.currentVersion)
        #expect(snapshot.favourites.map(\.trackID) == ["x", "y"])
        #expect(snapshot.tracks["x"]?.title == "Song X")
        #expect(snapshot.tracks["y"] != nil) // placeholder for a favourite with no stored track
        #expect(snapshot.playlists.isEmpty)
    }

    @Test func durationText() {
        #expect(DurationText.long(seconds: 0) == "0 min")
        #expect(DurationText.long(seconds: 45 * 60) == "45 min")
        #expect(DurationText.long(seconds: 2 * 3_600 + 41 * 60) == "2 hr 41 min")
        #expect(DurationText.long(seconds: 3_600) == "1 hr")
        #expect(DurationText.clock(seconds: 102) == "1:42")
        #expect(DurationText.clock(seconds: 3_723) == "1:02:03")
        #expect(DurationText.clock(seconds: nil) == "--:--")
    }
}

@Suite("Library store")
@MainActor
struct LibraryStoreTests {

    private func makeStore(_ initial: LibrarySnapshot? = nil) -> LibraryStore {
        LibraryStore(persistence: EphemeralLibraryPersistence(initial: initial))
    }

    private let song = VideoItem(id: "s1", title: "Song", channelTitle: "Artist", durationSeconds: 200)
    private let other = VideoItem(id: "s2", title: "Other", channelTitle: "Artist", durationSeconds: 100)

    @Test func favouritesToggle() {
        let store = makeStore()
        #expect(store.isEmpty)
        store.toggleFavourite(song)
        #expect(store.isFavourite("s1"))
        #expect(store.likedItems.map(\.id) == ["s1"])
        store.toggleFavourite(song)
        #expect(!store.isFavourite("s1"))
    }

    @Test func playlistsAddSkipDuplicatesRemoveMoveUndo() {
        let store = makeStore()
        let id = store.createPlaylist(name: "  Mix  ", items: [song])
        #expect(store.playlist(id)?.name == "Mix")
        let before = store.snapshot
        store.add([song, other], toPlaylists: [id])
        #expect(store.items(in: store.playlist(id)!).map(\.id) == ["s1", "s2"]) // s1 not added twice
        #expect(store.contains("s2", inPlaylist: id))
        store.moveEntries(inPlaylist: id, fromOffsets: IndexSet(integer: 1), toOffset: 0)
        #expect(store.items(in: store.playlist(id)!).map(\.id) == ["s2", "s1"])
        let entryID = store.playlist(id)!.entries[0].id
        store.removeEntries([entryID], fromPlaylist: id)
        #expect(store.items(in: store.playlist(id)!).map(\.id) == ["s1"])
        store.restore(before)
        #expect(store.items(in: store.playlist(id)!).map(\.id) == ["s1"])
        #expect(store.totalSeconds(of: [song, other]) == 300)
    }

    @Test func recentsAndPins() {
        let store = makeStore()
        let id = store.createPlaylist(name: "P", items: [song])
        store.recordPlay(song, playlistID: id)
        store.recordPlay(other, playlistID: nil)
        store.recordPlay(song, playlistID: id)
        #expect(store.recentTracks.map(\.id) == ["s1", "s2"])
        #expect(store.playlist(id)?.lastPlayedAt != nil)
        store.togglePin(.playlist(id))
        #expect(store.isPinned(.playlist(id)))
        store.deletePlaylist(id)
        #expect(!store.isPinned(.playlist(id)))
        #expect(store.playlist(id) == nil)
    }

    @Test func fileRoundTrip() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent("library.json")
        let persistence = JSONFileLibraryPersistence(url: url)
        #expect(try persistence.load() == nil)
        let store = LibraryStore(persistence: persistence)
        store.toggleFavourite(song)
        let reloaded = LibraryStore(persistence: persistence)
        #expect(reloaded.isFavourite("s1"))
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}
