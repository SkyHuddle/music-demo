import Testing
@testable import Prototype

@Suite("Coverage summary and CSV")
struct CoverageSummaryTests {

    private func result(
        _ index: Int,
        embeddable: Bool?,
        blocked: Bool = false,
        _ outcome: CoverageOutcome
    ) -> CoverageResult {
        CoverageResult(
            index: index,
            videoID: "vid\(index)",
            title: "Title \(index)",
            channel: "Channel",
            apiEmbeddable: embeddable,
            apiRegionBlocked: blocked,
            privacyStatus: "public",
            durationSeconds: 200,
            outcome: outcome
        )
    }

    @Test func emptyResultsGiveZeroPercentages() {
        let s = CoverageSummary.compute([])
        #expect(s.total == 0)
        #expect(s.playablePercent == 0)
        #expect(s.apiEmbeddableButFailedPercent == 0)
        #expect(s.apiEmbeddableFailureRate == 0)
    }

    @Test func computesTallies() {
        let results = [
            result(1, embeddable: true, .playing(secondsToPlay: 1.2)),
            result(2, embeddable: true, .playing(secondsToPlay: 0.8)),
            result(3, embeddable: true, .error(code: 150)),
            result(4, embeddable: true, .timeout(lastState: "buffering")),
            result(5, embeddable: false, .error(code: 101)),
            result(6, embeddable: false, .playing(secondsToPlay: 2.0)),
            result(7, embeddable: nil, blocked: true, .error(code: 150)),
            result(8, embeddable: true, .loadFailed(reason: "load_js_error")),
        ]
        let s = CoverageSummary.compute(results)
        #expect(s.total == 8)
        #expect(s.playable == 3)
        #expect(s.failed == 5)
        #expect(s.errors == 3)
        #expect(s.timeouts == 1)
        #expect(s.loadFailures == 1)
        #expect(s.apiEmbeddable == 5)
        #expect(s.apiNotEmbeddable == 2)
        #expect(s.apiEmbeddableButFailed == 3) // #3, #4, #8
        #expect(s.apiNotEmbeddableButPlayed == 1) // #6
        #expect(s.apiRegionBlocked == 1)
        #expect(s.errorCodeCounts == [150: 2, 101: 1])
        #expect(s.sortedErrorCodes.map(\.code) == [101, 150])
        #expect(s.playablePercent == 37.5)
        #expect(s.apiEmbeddableButFailedPercent == 37.5)
        #expect(s.apiEmbeddableFailureRate == 60)
    }

    @Test func percentHelper() {
        #expect(CoverageSummary.percent(1, of: 3) > 33.33)
        #expect(CoverageSummary.percent(1, of: 3) < 33.34)
        #expect(CoverageSummary.percent(5, of: 0) == 0)
    }

    @Test func csvEscapesAndHasOneRowPerResult() {
        let tricky = CoverageResult(
            index: 1,
            videoID: "abc",
            title: "Hello, \"World\"",
            channel: "Line\nBreak",
            apiEmbeddable: true,
            apiRegionBlocked: false,
            privacyStatus: nil,
            durationSeconds: nil,
            outcome: .error(code: 150)
        )
        let csv = CoverageCSV.make(results: [tricky, result(2, embeddable: false, .playing(secondsToPlay: 1.5))])
        let lines = csv.split(separator: "\n", omittingEmptySubsequences: true)
        #expect(lines.first == Substring(CoverageCSV.header.joined(separator: ",")))
        #expect(csv.contains("\"Hello, \"\"World\"\"\""))
        #expect(csv.contains("\"Line\nBreak\""))
        #expect(csv.contains(",error_150,150,,embedding_not_allowed"))
        #expect(csv.contains(",playing,,1.50,"))
    }

    @Test func csvFieldEscaping() {
        #expect(CoverageCSV.escape("plain") == "plain")
        #expect(CoverageCSV.escape("a,b") == "\"a,b\"")
        #expect(CoverageCSV.escape("say \"hi\"") == "\"say \"\"hi\"\"\"")
        #expect(CoverageCSV.escape("crlf\r\nline") == "\"crlf\r\nline\"")
    }
}
