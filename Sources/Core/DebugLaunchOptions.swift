#if DEBUG
import Foundation

/// DEBUG-only launch arguments, used by CI (`.github/workflows/build.yml`, Screenshots step) to put
/// the app into a known state for simulator screenshots without UI tests or an API key:
///
///     -initialTab home|library|search   tab selected at launch; `coverage` / `log` open
///                                       Settings > Developer on that screen instead
///     -demoVideoID <id>                 loads that video (official IFrame player via
///                                       YouTubePlayerKit `load(source:)`, exactly like a tapped result)
///     -demoResults                      fills Search with fictional sample rows (no API call)
///     -demoQuery "<text>"               opens Search, types <text> into the field and submits it
///                                       through the normal path (real search.list + videos.list;
///                                       costs 101 quota units unless cached)
///     -demoPlayFirst                    with -demoQuery: then plays the first embeddable result
///                                       through the normal player path (like tapping that row)
///     -demoLibrary                      fictional in-memory library (never written to disk) plus a
///                                       now-playing item and queue (not loaded into the player)
///     -emptyLibrary                     an empty in-memory library
///     -openNowPlaying song|video        Now Playing open at launch in that mode
///     -openQueue                        with -openNowPlaying: the queue pane
///     -openSleepTimer                   with -openNowPlaying: the sleep timer sheet
///     -openPlaylist                     pushes the first demo playlist (Home/Library tab)
///     -playlistEdit                     with -openPlaylist: edit mode with three rows selected
///     -libraryGrid                      Library in grid layout
///     -openAddToPlaylist                the Add to Playlist sheet for the now-playing item
///     -openSettings                     the Settings sheet
///     -reduceTransparency               the app's "Reduce glass" on for this launch (not saved)
///     -scrollToBottom                   Home scrolls to its end after launch
///
/// Not compiled into Release builds.
struct DebugLaunchOptions: Equatable, Sendable {

    static let optionNames: Set<String> = [
        "-initialTab", "-demoVideoID", "-demoResults", "-demoQuery", "-demoPlayFirst",
        "-demoLibrary", "-emptyLibrary", "-openNowPlaying", "-openQueue", "-openSleepTimer",
        "-openPlaylist", "-playlistEdit", "-libraryGrid", "-openAddToPlaylist", "-openSettings",
        "-reduceTransparency", "-scrollToBottom",
    ]

    var initialTab: String?
    var demoVideoID: String?
    var demoResults = false
    var demoQuery: String?
    var demoPlayFirst = false
    var demoLibrary = false
    var emptyLibrary = false
    /// "song" or "video".
    var openNowPlaying: String?
    var openQueue = false
    var openSleepTimer = false
    var openPlaylist = false
    var playlistEdit = false
    var libraryGrid = false
    var openAddToPlaylist = false
    var openSettings = false
    var reduceTransparency = false
    var scrollToBottom = false

    init(
        initialTab: String? = nil,
        demoVideoID: String? = nil,
        demoResults: Bool = false,
        demoQuery: String? = nil,
        demoPlayFirst: Bool = false
    ) {
        self.initialTab = initialTab
        self.demoVideoID = demoVideoID
        self.demoResults = demoResults
        self.demoQuery = demoQuery
        self.demoPlayFirst = demoPlayFirst
    }

    /// The tab to select at launch: `-initialTab` if given, else Search when `-demoQuery` is set.
    var launchTab: String? {
        initialTab ?? (demoQuery != nil ? "search" : nil)
    }

    /// Parses `ProcessInfo.arguments`-style input. Unknown arguments are ignored. A value-taking
    /// option followed by one of our option names (or by nothing) is treated as absent. Values may
    /// start with "-" because YouTube video ids can.
    init(arguments: [String]) {
        self.init()
        var index = 0
        while index < arguments.count {
            let next = index + 1 < arguments.count ? arguments[index + 1] : nil
            let value = next.flatMap { !$0.isEmpty && !Self.optionNames.contains($0) ? $0 : nil }
            switch arguments[index] {
            case "-initialTab":
                if let value {
                    initialTab = value.lowercased()
                    index += 1
                }
            case "-demoVideoID":
                if let value {
                    demoVideoID = value
                    index += 1
                }
            case "-demoResults":
                demoResults = true
            case "-demoQuery":
                // Whitespace-only queries are ignored (the search field would not submit them).
                if let value {
                    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                    demoQuery = trimmed.isEmpty ? nil : trimmed
                    index += 1
                }
            case "-demoPlayFirst":
                demoPlayFirst = true
            case "-demoLibrary":
                demoLibrary = true
            case "-emptyLibrary":
                emptyLibrary = true
            case "-openNowPlaying":
                // The mode is optional: "-openNowPlaying" alone means song.
                if let value, ["song", "video"].contains(value.lowercased()) {
                    openNowPlaying = value.lowercased()
                    index += 1
                } else {
                    openNowPlaying = "song"
                }
            case "-openQueue":
                openQueue = true
            case "-openSleepTimer":
                openSleepTimer = true
            case "-openPlaylist":
                openPlaylist = true
            case "-playlistEdit":
                playlistEdit = true
            case "-libraryGrid":
                libraryGrid = true
            case "-openAddToPlaylist":
                openAddToPlaylist = true
            case "-openSettings":
                openSettings = true
            case "-reduceTransparency":
                reduceTransparency = true
            case "-scrollToBottom":
                scrollToBottom = true
            default:
                break
            }
            index += 1
        }
    }

    static var current: DebugLaunchOptions {
        DebugLaunchOptions(arguments: ProcessInfo.processInfo.arguments)
    }

    /// Real, embeddable sample videos for `-demoVideoID` (Blender open movies: public, not
    /// music-label content). Durations are left unknown on purpose rather than guessed.
    static let demoVideos: [VideoItem] = {
        let samples: [(id: String, title: String, channel: String)] = [
            ("aqz-KE-bpKQ", "Big Buck Bunny 60fps 4K - Official Blender Foundation Short Film", "Blender"),
            ("eRsGyueVLvQ", "Sintel - Open Movie by Blender Foundation", "Blender"),
            ("R6MlUcmOul8", "Tears of Steel - Blender VFX Open Movie", "Blender"),
            ("WhWc3b3KhnY", "Spring - Blender Open Movie", "Blender Studio"),
            ("PVGeM40dABA", "Coffee Run - Blender Open Movie", "Blender Studio"),
            ("_cMxraX_5RE", "Sprite Fright - Blender Open Movie", "Blender Studio"),
        ]
        return samples.map { sample in
            VideoItem(
                id: sample.id,
                title: sample.title,
                channelTitle: sample.channel,
                thumbnailURL: URL(string: "https://i.ytimg.com/vi/\(sample.id)/mqdefault.jpg"),
                embeddable: true,
                privacyStatus: "public"
            )
        }
    }()

    /// The item shown for `-demoVideoID`: the matching sample if there is one, else a generic one.
    static func demoItem(id: String) -> VideoItem {
        demoVideos.first { $0.id == id }
            ?? VideoItem(id: id, title: "Demo video", channelTitle: "Sample artist", embeddable: true)
    }
}
#endif
