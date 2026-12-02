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

    @Test func demoItemFallsBackToGenericSample() {
        #expect(DebugLaunchOptions.demoItem(id: "aqz-KE-bpKQ").channelTitle == "Blender")
        let other = DebugLaunchOptions.demoItem(id: "xyz")
        #expect(other.id == "xyz")
        #expect(other.embeddable == true)
        #expect(DebugLaunchOptions.demoVideos.allSatisfy { $0.embeddable == true && $0.thumbnailURL != nil })
    }
}
#endif
