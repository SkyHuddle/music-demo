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

    @Test func demoItemFallsBackToGenericSample() {
        #expect(DebugLaunchOptions.demoItem(id: "aqz-KE-bpKQ").channelTitle == "Blender")
        let other = DebugLaunchOptions.demoItem(id: "xyz")
        #expect(other.id == "xyz")
        #expect(other.embeddable == true)
        #expect(DebugLaunchOptions.demoVideos.allSatisfy { $0.embeddable == true && $0.thumbnailURL != nil })
    }
}
#endif
