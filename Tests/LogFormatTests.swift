import Foundation
import Testing
@testable import Prototype

@Suite("Log line formatting")
struct LogFormatTests {

    @Test func formatsKeyValueLine() {
        // .25 is exactly representable, so the millisecond digits don't depend on rounding mode.
        let date = Date(timeIntervalSince1970: 1_764_670_272.25) // 2025-12-02T10:11:12.250Z
        let line = LogFormat.line(
            date: date,
            uptime: 1234.5678,
            category: .player,
            event: "state",
            fields: [
                LogField(key: "state", value: "paused"),
                LogField(key: "title", value: "Hello World"),
                LogField(key: "empty", value: ""),
            ]
        )
        #expect(line == "2025-12-02T10:11:12.250Z up=1234.568 cat=player ev=state state=paused title=\"Hello World\" empty=\"\"")
    }

    @Test func quotesAndEscapes() {
        #expect(LogFormat.quoteIfNeeded("simple") == "simple")
        #expect(LogFormat.quoteIfNeeded("a b") == "\"a b\"")
        #expect(LogFormat.quoteIfNeeded("k=v") == "\"k=v\"")
        #expect(LogFormat.quoteIfNeeded("say \"x\"") == "\"say \\\"x\\\"\"")
        #expect(LogFormat.quoteIfNeeded("line\nbreak") == "\"line\\nbreak\"")
    }

    @Test func sanitizesKeys() {
        #expect(LogFormat.sanitizeKey("player_state") == "player_state")
        #expect(LogFormat.sanitizeKey("bad key=") == "bad_key_")
        #expect(LogFormat.sanitizeKey("") == "_")
    }

    @Test func phaseMapping() {
        #expect(PlayerPhase(rawValue: -1) == .unstarted)
        #expect(PlayerPhase(rawValue: 1) == .playing)
        #expect(PlayerPhase(rawValue: 5) == .cued)
        #expect(PlayerPhase(rawValue: 4).logName == "unknown_4")
        #expect(IFrameErrorCode.name(for: 150) == "embedding_not_allowed")
        #expect(IFrameErrorCode.name(for: 153) == "missing_referer_or_client_identity")
    }
}
