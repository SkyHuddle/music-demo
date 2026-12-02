import Testing
@testable import Prototype

@Suite("ISO 8601 duration parsing")
struct ISO8601DurationTests {

    @Test(arguments: [
        ("PT4M13S", 253),
        ("PT1H2M3S", 3_723),
        ("PT45S", 45),
        ("PT10M", 600),
        ("PT2H", 7_200),
        ("P1DT2H", 93_600),
        ("P0D", 0),
        ("PT0S", 0),
        ("PT1.5S", 2),        // fractional seconds round
        ("P1W", 604_800),
        ("pt3m", 180),        // case-insensitive
    ])
    func parsesValidDurations(input: String, expected: Int) {
        #expect(ISO8601Duration.seconds(from: input) == expected)
    }

    @Test(arguments: ["", "P", "PT", "4M13S", "PT4M13", "PTXS", "P1H", "PT1D", "P1DT", "PT1M1M1Q"])
    func rejectsInvalidDurations(input: String) {
        #expect(ISO8601Duration.seconds(from: input) == nil)
    }

    @Test func clockStrings() {
        #expect(ISO8601Duration.clockString(seconds: 253) == "4:13")
        #expect(ISO8601Duration.clockString(seconds: 59) == "0:59")
        #expect(ISO8601Duration.clockString(seconds: 3_723) == "1:02:03")
        #expect(ISO8601Duration.clockString(seconds: 0) == "live")
    }
}
