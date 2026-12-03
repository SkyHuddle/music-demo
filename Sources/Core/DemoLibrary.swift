#if DEBUG
import Foundation

/// Fictional artists, songs and playlists (names from the approved mockups) for `-demoLibrary`
/// screenshots. Covers are procedural (see ProceduralCover); ids are not real videos.
enum DemoLibrary {

    private static func track(_ key: String, _ title: String, _ artist: String, _ album: String, _ seconds: Int, _ cover: String, embeddable: Bool = true) -> LibraryTrack {
        LibraryTrack(
            id: "demo-\(key)",
            title: title,
            artist: artist,
            album: album,
            durationSeconds: seconds,
            embeddable: embeddable,
            coverSeed: cover
        )
    }

    static let tracks: [LibraryTrack] = [
        track("overpass", "Overpass", "Ren Hoshida", "Sodium Hour", 252, "bridge:night:SODIUM HOUR"),
        track("amber-line", "Amber Line", "Ren Hoshida", "Sodium Hour", 238, "bridge:night:SODIUM HOUR"),
        track("night-shift", "Night Shift Radio", "Ren Hoshida", "Sodium Hour", 274, "bridge:night:SODIUM HOUR"),
        track("contour", "Contour (Live)", "Velvet Atlas", "Cartography", 227, "rings:atlas:VELVET ATLAS"),
        track("true-north", "True North", "Velvet Atlas", "Cartography", 245, "rings:atlas:VELVET ATLAS"),
        track("isobar", "Isobar", "Velvet Atlas", "Cartography", 201, "rings:atlas:VELVET ATLAS"),
        track("undertow", "Undertow", "The Quiet Ferns", "Low Tide", 303, "waves:ocean:THE QUIET FERNS", embeddable: false),
        track("lowpass", "Lowpass", "Nova Arc", "Parallax", 219, "gridCube:void:NOVA ARC"),
        track("ferry-lights", "Ferry Lights", "Halcyon Static", "Low Season", 266, "horizon:dusk:LOW SEASON"),
        track("riptide-waltz", "Riptide Waltz", "Cass Okafor & the Tides", "Brass Weather", 198, "stripes:rust:BRASS WEATHER"),
        track("harmattan", "Harmattan", "Okon Ade", "Saltwater Hymns", 284, "sun:ember:SALTWATER HYMNS"),
        track("halflight", "Halflight", "Aurelia Dunn", "Halflight", 261, "portrait:rose:HALFLIGHT"),
        track("candlewick", "Candlewick", "Lowlight Choir", "Vesper", 312, "candle:forest:VESPER"),
        track("cardigan", "Cardigan Weather", "Juniper Hale", "Paper Moons", 214, "circles:paper:PAPER MOONS"),
        track("rebar", "Rebar", "Tomas Brink", "Concrete Garden", 233, "blocks:concrete:CONCRETE GARDEN"),
        track("moss", "Moss", "Tomas Brink", "Concrete Garden", 189, "blocks:concrete:CONCRETE GARDEN"),
        track("field-notes", "Field Notes", "Ilse Marrow", "Field Notes", 241, "stillLife:linen:FIELD NOTES"),
    ]

    static func item(_ key: String) -> VideoItem {
        (tracks.first { $0.id == "demo-\(key)" } ?? tracks[0]).videoItem
    }

    static let lateDrivesID = UUID(uuidString: "6B8E3C9A-1D2F-4E5A-9B7C-0D1E2F3A4B5C")!

    /// The demo library, with dates relative to `now`.
    static func snapshot(now: Date = Date()) -> LibrarySnapshot {
        func daysAgo(_ days: Double) -> Date { now.addingTimeInterval(-days * 86_400) }
        func playlist(_ id: UUID, _ name: String, _ keys: [String], created: Double, updated: Double, played: Double?) -> Playlist {
            Playlist(
                id: id,
                name: name,
                entries: keys.enumerated().map { index, key in
                    PlaylistEntry(id: UUID(), trackID: "demo-\(key)", addedAt: daysAgo(created - Double(index) * 0.1))
                },
                createdAt: daysAgo(created),
                updatedAt: daysAgo(updated),
                lastPlayedAt: played.map(daysAgo)
            )
        }
        let sundaySlow = UUID()
        let focus = UUID()
        let kitchen = UUID()
        let heavy = UUID()
        let rain = UUID()

        var snapshot = LibrarySnapshot()
        for track in tracks { snapshot.tracks[track.id] = track }
        snapshot.playlists = [
            playlist(lateDrivesID, "Late Drives",
                     ["overpass", "amber-line", "contour", "undertow", "lowpass", "ferry-lights", "night-shift", "true-north", "isobar", "riptide-waltz", "halflight", "rebar"],
                     created: 40, updated: 2, played: 0.01),
            playlist(sundaySlow, "Sunday Slow", ["ferry-lights", "cardigan", "harmattan", "field-notes", "candlewick", "moss"], created: 60, updated: 6, played: 1),
            playlist(focus, "Focus, Deep End", ["contour", "lowpass", "isobar", "rebar", "true-north", "candlewick", "night-shift"], created: 30, updated: 9, played: 3),
            playlist(kitchen, "Kitchen Radio", ["cardigan", "riptide-waltz", "harmattan", "halflight", "moss"], created: 20, updated: 4, played: 5),
            playlist(heavy, "Heavy Rotation", ["amber-line", "halflight", "riptide-waltz", "rebar"], created: 12, updated: 1, played: 8),
            playlist(rain, "Rain Tapes", ["undertow", "ferry-lights", "candlewick", "field-notes"], created: 8, updated: 8, played: nil),
        ]
        snapshot.favourites = ["amber-line", "halflight", "contour", "cardigan", "harmattan", "ferry-lights", "candlewick", "lowpass"]
            .enumerated()
            .map { FavouriteEntry(trackID: "demo-\($0.element)", addedAt: daysAgo(Double($0.offset) + 1)) }
        snapshot.recents = [
            RecentEntry(kind: .playlist, id: lateDrivesID.uuidString, playedAt: daysAgo(0.01)),
            RecentEntry(kind: .track, id: "demo-amber-line", playedAt: daysAgo(0.01)),
            RecentEntry(kind: .playlist, id: sundaySlow.uuidString, playedAt: daysAgo(1)),
            RecentEntry(kind: .track, id: "demo-halflight", playedAt: daysAgo(1.2)),
            RecentEntry(kind: .track, id: "demo-field-notes", playedAt: daysAgo(1.5)),
            RecentEntry(kind: .track, id: "demo-harmattan", playedAt: daysAgo(2)),
            RecentEntry(kind: .track, id: "demo-riptide-waltz", playedAt: daysAgo(2.5)),
            RecentEntry(kind: .track, id: "demo-ferry-lights", playedAt: daysAgo(3)),
            RecentEntry(kind: .track, id: "demo-rebar", playedAt: daysAgo(3.5)),
            RecentEntry(kind: .playlist, id: focus.uuidString, playedAt: daysAgo(3)),
        ]
        snapshot.pins = [.liked, .playlist(lateDrivesID), .playlist(sundaySlow), .playlist(focus)]
        return snapshot
    }

    /// Now playing: "Amber Line" from Late Drives, 1:42 in, with two songs added to Up Next.
    static let nowPlayingIndex = 1
    static let nowPlayingElapsed: Double = 102
    static var upNext: [VideoItem] { [item("halflight"), item("riptide-waltz")] }

    /// Search rows for `-demoResults`: versions of "Halflight", in API (relevance) order; the
    /// official ones are ranked first by VersionBadge.rankOfficialFirst.
    static let searchResults: [VideoItem] = {
        func result(_ key: String, _ title: String, _ channel: String, _ seconds: Int, _ cover: String, embeddable: Bool = true) -> VideoItem {
            VideoItem(id: "demo-search-\(key)", title: title, channelTitle: channel, durationSeconds: seconds, embeddable: embeddable, coverSeed: cover)
        }
        return [
            result("live", "Halflight — Live at the Old Mill", "Old Mill Sessions", 362, "candle:forest:OLD MILL"),
            result("topic", "Halflight", "Aurelia Dunn - Topic", 261, "portrait:rose:HALFLIGHT"),
            result("video", "Halflight (Official Video)", "Aurelia Dunn", 273, "portrait:rose:"),
            result("cover", "Halflight (Acoustic Cover)", "Mira & the Lanterns", 228, "circles:paper:MIRA"),
            result("sped", "Halflight (sped up)", "nightdrive edits", 192, "portrait:rose:"),
            result("rain", "Halflight but it's raining and you're on a night bus", "rainroom", 3_600, "waves:ocean:", embeddable: false),
            result("lyrics", "Aurelia Dunn – Halflight (Lyrics)", "Lyric Harbour", 262, "rings:atlas:"),
        ]
    }()
}
#endif
