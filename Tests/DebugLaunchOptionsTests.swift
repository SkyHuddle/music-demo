#if DEBUG
import Testing
@testable import Prototype

@Suite("Debug launch arguments (CI screenshots)")
struct DebugLaunchOptionsTests {

    @Test func noArgumentsMeansDefaults() {
        #expect(DebugLaunchOptions(arguments: ["/path/to/Prototype"]) == DebugLaunchOptions())
    }

    @Test func parsesAllOptions() {
        let options = DebugLaunchOptions(arguments: [
            "/path/to/Prototype", "-initialTab", "Coverage", "-demoResults", "-demoVideoID", "aqz-KE-bpKQ",
        ])
        #expect(options.initialTab == "coverage")
        #expect(options.demoResults)
        #expect(options.demoVideoID == "aqz-KE-bpKQ")
    }

    @Test func valueMayStartWithDashButNotBeAnotherOption() {
        #expect(DebugLaunchOptions(arguments: ["-demoVideoID", "-abcdefghij"]).demoVideoID == "-abcdefghij")
        let missing = DebugLaunchOptions(arguments: ["-demoVideoID", "-demoResults"])
        #expect(missing.demoVideoID == nil)
        #expect(missing.demoResults)
        #expect(DebugLaunchOptions(arguments: ["-initialTab"]).initialTab == nil)
    }

    @Test func parsesDemoQueryAndPlayFirst() {
        let options = DebugLaunchOptions(arguments: [
            "/path/to/Prototype", "-demoQuery", "Daft Punk Get Lucky", "-demoPlayFirst",
        ])
        #expect(options.demoQuery == "Daft Punk Get Lucky")
        #expect(options.demoPlayFirst)
        #expect(options.initialTab == nil)
        #expect(options.launchTab == "search")
        #expect(options != DebugLaunchOptions())
    }

    @Test func demoQueryEdgeCases() {
        // Trimmed; whitespace-only or missing values are absent; another option is not a value.
        #expect(DebugLaunchOptions(arguments: ["-demoQuery", "  get lucky \n"]).demoQuery == "get lucky")
        #expect(DebugLaunchOptions(arguments: ["-demoQuery", "   "]).demoQuery == nil)
        #expect(DebugLaunchOptions(arguments: ["-demoQuery"]).demoQuery == nil)
        let missing = DebugLaunchOptions(arguments: ["-demoQuery", "-demoPlayFirst"])
        #expect(missing.demoQuery == nil)
        #expect(missing.demoPlayFirst)
        #expect(missing.launchTab == nil)
        // A query may start with "-".
        #expect(DebugLaunchOptions(arguments: ["-demoQuery", "-Lucky"]).demoQuery == "-Lucky")
        // An explicit -initialTab wins over the implied Search tab.
        #expect(DebugLaunchOptions(arguments: ["-demoQuery", "x", "-initialTab", "log"]).launchTab == "log")
        #expect(DebugLaunchOptions(arguments: ["-initialTab", "coverage"]).launchTab == "coverage")
    }

    @Test func parsesScreenshotStateOptions() {
        let options = DebugLaunchOptions(arguments: [
            "/path/to/Prototype", "-demoLibrary", "-openNowPlaying", "Video", "-openQueue", "-openSleepTimer",
            "-openPlaylist", "-playlistEdit", "-libraryGrid", "-openAddToPlaylist", "-openSettings",
            "-reduceTransparency", "-scrollToBottom", "-emptyLibrary",
        ])
        #expect(options.demoLibrary)
        #expect(options.openNowPlaying == "video")
        #expect(options.openQueue && options.openSleepTimer)
        #expect(options.openPlaylist && options.playlistEdit && options.libraryGrid)
        #expect(options.openAddToPlaylist && options.openSettings)
        #expect(options.reduceTransparency && options.scrollToBottom && options.emptyLibrary)
        #expect(options != DebugLaunchOptions())
    }

    @Test func openNowPlayingModeIsOptional() {
        #expect(DebugLaunchOptions(arguments: ["-openNowPlaying"]).openNowPlaying == "song")
        let next = DebugLaunchOptions(arguments: ["-openNowPlaying", "-openQueue"])
        #expect(next.openNowPlaying == "song")
        #expect(next.openQueue)
        #expect(DebugLaunchOptions(arguments: ["-openNowPlaying", "song"]).openNowPlaying == "song")
    }

    @Test func demoLibraryIsFictionalAndConsistent() {
        let snapshot = DemoLibrary.snapshot()
        #expect(snapshot.playlists.count >= 5)
        #expect(snapshot.tracks.count >= 14)
        // Every referenced track exists, and no demo track pretends to be a real video id.
        let referenced = snapshot.playlists.flatMap { $0.entries.map(\.trackID) } + snapshot.favourites.map(\.trackID)
        #expect(referenced.allSatisfy { snapshot.tracks[$0] != nil })
        #expect(snapshot.tracks.keys.allSatisfy { $0.hasPrefix("demo-") })
        #expect(snapshot.tracks.values.allSatisfy { $0.thumbnailURL == nil && $0.coverSeed != nil })
        let ranked = VersionBadge.rankOfficialFirst(DemoLibrary.searchResults) { $0.versionBadges }
        #expect(ranked.first?.channelTitle == "Aurelia Dunn - Topic")
    }

    @Test func demoItemFallsBackToGenericSample() {
        #expect(DebugLaunchOptions.demoItem(id: "aqz-KE-bpKQ").channelTitle == "Blender")
        let other = DebugLaunchOptions.demoItem(id: "xyz")
        #expect(other.id == "xyz")
        #expect(other.embeddable == true)
        #expect(DebugLaunchOptions.demoVideos.allSatisfy { $0.embeddable == true && $0.thumbnailURL != nil })
    }
}
#endif
