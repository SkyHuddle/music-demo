import Foundation

/// What happened when one video was loaded in the embedded player during the coverage test.
enum CoverageOutcome: Sendable, Equatable {
    /// Reached `playing`; value is seconds from load call to first `playing`.
    case playing(secondsToPlay: Double)
    /// Player reported an IFrame `onError` code (2, 5, 100, 101, 150, 153, ...).
    case error(code: Int)
    /// Neither playing nor an error before the timeout; carries the last observed state.
    case timeout(lastState: String)
    /// The load call itself failed (JavaScript bridge error, player never became ready, ...).
    case loadFailed(reason: String)

    var isPlayable: Bool {
        if case .playing = self { return true }
        return false
    }

    var logToken: String {
        switch self {
        case .playing: return "playing"
        case .error(let code): return "error_\(code)"
        case .timeout: return "timeout"
        case .loadFailed: return "load_failed"
        }
    }
}

struct CoverageResult: Identifiable, Sendable, Equatable {
    var id: String { videoID }
    let index: Int
    let videoID: String
    let title: String
    let channel: String
    /// `status.embeddable` from videos.list (nil if missing).
    let apiEmbeddable: Bool?
    /// Region restriction from `contentDetails.regionRestriction` for the tested region.
    let apiRegionBlocked: Bool
    let privacyStatus: String?
    let durationSeconds: Int?
    let outcome: CoverageOutcome
}

struct CoverageSummary: Sendable, Equatable {
    var total = 0
    var playable = 0
    var errors = 0
    var timeouts = 0
    var loadFailures = 0
    /// Count of results whose API status said embeddable == true.
    var apiEmbeddable = 0
    var apiNotEmbeddable = 0
    var apiRegionBlocked = 0
    /// API said embeddable == true, but the player did not reach `playing`.
    var apiEmbeddableButFailed = 0
    /// API said embeddable == false, yet the player played it anyway.
    var apiNotEmbeddableButPlayed = 0
    var errorCodeCounts: [Int: Int] = [:]

    var failed: Int { total - playable }

    var playablePercent: Double { Self.percent(playable, of: total) }
    /// Share of ALL tested videos where the API said embeddable but playback failed.
    var apiEmbeddableButFailedPercent: Double { Self.percent(apiEmbeddableButFailed, of: total) }
    /// Conditional rate: of the videos the API said were embeddable, how many failed.
    var apiEmbeddableFailureRate: Double { Self.percent(apiEmbeddableButFailed, of: apiEmbeddable) }

    struct ErrorCodeCount: Identifiable, Hashable, Sendable {
        let code: Int
        let count: Int
        var id: Int { code }
    }

    /// Error codes sorted ascending, for stable display/export.
    var sortedErrorCodes: [ErrorCodeCount] {
        errorCodeCounts.keys.sorted().map { ErrorCodeCount(code: $0, count: errorCodeCounts[$0] ?? 0) }
    }

    static func percent(_ part: Int, of whole: Int) -> Double {
        guard whole > 0 else { return 0 }
        return Double(part) * 100 / Double(whole)
    }

    static func compute(_ results: [CoverageResult]) -> CoverageSummary {
        var s = CoverageSummary()
        for r in results {
            s.total += 1
            switch r.outcome {
            case .playing: s.playable += 1
            case .error(let code):
                s.errors += 1
                s.errorCodeCounts[code, default: 0] += 1
            case .timeout: s.timeouts += 1
            case .loadFailed: s.loadFailures += 1
            }
            if r.apiEmbeddable == true {
                s.apiEmbeddable += 1
                if !r.outcome.isPlayable { s.apiEmbeddableButFailed += 1 }
            } else if r.apiEmbeddable == false {
                s.apiNotEmbeddable += 1
                if r.outcome.isPlayable { s.apiNotEmbeddableButPlayed += 1 }
            }
            if r.apiRegionBlocked { s.apiRegionBlocked += 1 }
        }
        return s
    }

    /// One-line machine-greppable summary for the log.
    var logFields: [LogField] {
        [
            LogField(key: "total", value: String(total)),
            LogField(key: "playable", value: String(playable)),
            LogField(key: "playable_pct", value: String(format: "%.1f", playablePercent)),
            LogField(key: "api_embeddable", value: String(apiEmbeddable)),
            LogField(key: "api_embeddable_but_failed", value: String(apiEmbeddableButFailed)),
            LogField(key: "api_embeddable_but_failed_pct", value: String(format: "%.1f", apiEmbeddableButFailedPercent)),
            LogField(key: "api_not_embeddable", value: String(apiNotEmbeddable)),
            LogField(key: "api_not_embeddable_but_played", value: String(apiNotEmbeddableButPlayed)),
            LogField(key: "timeouts", value: String(timeouts)),
            LogField(key: "load_failures", value: String(loadFailures)),
            LogField(key: "error_codes", value: sortedErrorCodes.map { "\($0.code):\($0.count)" }.joined(separator: ",")),
        ]
    }
}

enum CoverageCSV {

    static let header = [
        "index", "video_id", "title", "channel", "api_embeddable", "api_region_blocked",
        "privacy_status", "duration_s", "outcome", "error_code", "seconds_to_play", "detail",
    ]

    static func make(results: [CoverageResult]) -> String {
        var lines = [header.joined(separator: ",")]
        for r in results {
            var errorCode = ""
            var secondsToPlay = ""
            var detail = ""
            switch r.outcome {
            case .playing(let s): secondsToPlay = String(format: "%.2f", s)
            case .error(let code):
                errorCode = String(code)
                detail = IFrameErrorCode.name(for: code)
            case .timeout(let last): detail = "last_state=\(last)"
            case .loadFailed(let reason): detail = reason
            }
            let fields: [String] = [
                String(r.index),
                r.videoID,
                r.title,
                r.channel,
                r.apiEmbeddable.map { $0 ? "true" : "false" } ?? "",
                r.apiRegionBlocked ? "true" : "false",
                r.privacyStatus ?? "",
                r.durationSeconds.map { String($0) } ?? "",
                r.outcome.logToken,
                errorCode,
                secondsToPlay,
                detail,
            ]
            lines.append(fields.map(escape).joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// RFC 4180: quote fields containing comma, quote, CR or LF; double embedded quotes.
    static func escape(_ field: String) -> String {
        // Character.isNewline also covers "\r\n", which Swift treats as a single Character.
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
