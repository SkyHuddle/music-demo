import Foundation
import Observation

/// Coverage test: what share of currently popular music videos actually play in the embedded player?
///
/// 1. `videos.list?chart=mostPopular&videoCategoryId=10&regionCode=US&maxResults=50`, paginated up
///    to 200 videos (1 quota unit per page; search.list is deliberately NOT used here).
/// 2. Records `status.embeddable` and the region restriction for US from the API.
/// 3. Loads each video, muted, in the (visible) player and records whether it reached `playing`
///    or produced an IFrame error code, with a per-video timeout.
///
/// Cancellable, and only runs while the app is in the foreground (leaving `.active` cancels it).
@MainActor
@Observable
final class CoverageRunner {

    enum Status: Equatable {
        case idle
        case fetching(page: Int)
        case testing(index: Int, total: Int)
        case finished
        case cancelled(reason: String)
        case failed(message: String)
    }

    private(set) var status: Status = .idle
    private(set) var results: [CoverageResult] = []
    private(set) var summary = CoverageSummary()
    private(set) var plannedTotal = 0
    private(set) var quotaUnitsUsed = 0
    private(set) var csvURL: URL?

    let maxVideos = 200
    let perVideoTimeout: Duration = .seconds(12)
    /// How long a video keeps playing after reaching `playing` before moving on.
    let dwell: Duration = .seconds(3)

    var isRunning: Bool {
        switch status {
        case .fetching, .testing: return true
        default: return false
        }
    }

    var hasAPIKey: Bool { client != nil }

    private let client: YouTubeAPIClient?
    private let player: PlayerController
    private let log: EventLog
    @ObservationIgnored private var runTask: Task<Void, Never>?
    @ObservationIgnored private var cancelReason: String?
    @ObservationIgnored private var scene: AppScenePhase = .unknown

    init(client: YouTubeAPIClient?, player: PlayerController, log: EventLog) {
        self.client = client
        self.player = player
        self.log = log
    }

    func start() {
        guard !isRunning else { return }
        guard let client else {
            status = .failed(message: YouTubeAPIError.missingAPIKey.description)
            return
        }
        guard scene == .active else {
            status = .failed(message: "The coverage test only runs while the app is in the foreground.")
            return
        }
        results = []
        summary = CoverageSummary()
        plannedTotal = 0
        quotaUnitsUsed = 0
        csvURL = nil
        cancelReason = nil
        status = .fetching(page: 1)
        runTask = Task { [weak self] in
            await self?.run(client: client)
        }
    }

    func cancel(reason: String) {
        guard isRunning, cancelReason == nil else { return }
        cancelReason = reason
        log.log(.coverage, "cancel_requested", ["reason": reason])
        runTask?.cancel()
    }

    func scenePhaseChanged(to phase: AppScenePhase) {
        scene = phase
        if phase != .active, isRunning {
            cancel(reason: "left_foreground_\(phase.rawValue)")
        }
    }

    // MARK: - Run

    private func run(client: YouTubeAPIClient) async {
        let region = AppConfig.coverageRegionCode
        log.log(.coverage, "start", [
            "region": region,
            "max_videos": String(maxVideos),
            "timeout_s": LogFormat.seconds(perVideoTimeout.inSeconds),
            "dwell_s": LogFormat.seconds(dwell.inSeconds),
        ])

        // 1. Fetch the chart.
        var videos: [YTVideo] = []
        var seen = Set<String>()
        var pageToken: String?
        var page = 0
        repeat {
            page += 1
            status = .fetching(page: page)
            let response: YTVideoListResponse
            do {
                response = try await client.mostPopularMusic(regionCode: region, pageToken: pageToken)
            } catch {
                log.log(.coverage, "fetch_error", ["page": String(page), "error": YouTubeAPIError.logToken(for: error)])
                if videos.isEmpty {
                    status = .failed(message: String(describing: error))
                    return
                }
                break // test what we have
            }
            quotaUnitsUsed += 1
            for video in response.items where !seen.contains(video.id) {
                seen.insert(video.id)
                videos.append(video)
            }
            pageToken = response.nextPageToken
            log.log(.coverage, "page", [
                "page": String(page),
                "items": String(response.items.count),
                "total": String(videos.count),
                "has_next": LogFormat.flag(pageToken != nil),
                "quota_units": "1",
            ])
            if Task.isCancelled { break }
        } while pageToken != nil && videos.count < maxVideos

        videos = Array(videos.prefix(maxVideos))
        plannedTotal = videos.count

        // 2. Probe each video in the player.
        if !Task.isCancelled {
            await player.beginCoverageMode()
            for (offset, video) in videos.enumerated() {
                if Task.isCancelled { break }
                let index = offset + 1
                status = .testing(index: index, total: videos.count)
                let item = VideoItem(video: video)
                let outcome = await player.probe(item: item, timeout: perVideoTimeout, dwell: dwell)
                if Task.isCancelled { break } // discard the interrupted probe
                let result = CoverageResult(
                    index: index,
                    videoID: item.id,
                    title: item.title,
                    channel: item.channelTitle,
                    apiEmbeddable: item.embeddable,
                    apiRegionBlocked: item.regionRestriction?.isBlocked(in: region) ?? false,
                    privacyStatus: item.privacyStatus,
                    durationSeconds: item.durationSeconds,
                    outcome: outcome
                )
                results.append(result)
                summary = CoverageSummary.compute(results)
                var fields: [LogField] = [
                    LogField(key: "index", value: String(index)),
                    LogField(key: "video", value: item.id),
                    LogField(key: "outcome", value: outcome.logToken),
                    LogField(key: "api_embeddable", value: item.embeddable.map(LogFormat.flag) ?? "nil"),
                    LogField(key: "api_region_blocked", value: LogFormat.flag(result.apiRegionBlocked)),
                ]
                switch outcome {
                case .playing(let s): fields.append(LogField(key: "seconds_to_play", value: LogFormat.seconds(s)))
                case .error(let code): fields.append(LogField(key: "code", value: String(code)))
                case .timeout(let last): fields.append(LogField(key: "last_state", value: last))
                case .loadFailed(let reason): fields.append(LogField(key: "reason", value: reason))
                }
                log.log(.coverage, "result", fields: fields)
            }
            await player.endCoverageMode()
        }

        // 3. Summarize + export.
        writeCSV()
        log.log(.coverage, "summary", fields: summary.logFields + [
            LogField(key: "planned", value: String(plannedTotal)),
            LogField(key: "quota_units", value: String(quotaUnitsUsed)),
            LogField(key: "completed", value: LogFormat.flag(!Task.isCancelled)),
        ])
        if Task.isCancelled || cancelReason != nil {
            status = .cancelled(reason: cancelReason ?? "cancelled")
        } else {
            status = .finished
        }
    }

    private func writeCSV() {
        guard !results.isEmpty else { return }
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let url = documents.appendingPathComponent(
            "\(AppConfig.fileSlug)-coverage-\(Int(Date().timeIntervalSince1970)).csv"
        )
        do {
            try CoverageCSV.make(results: results).write(to: url, atomically: true, encoding: .utf8)
            csvURL = url
            log.log(.coverage, "csv_written", ["file": url.lastPathComponent, "rows": String(results.count)])
        } catch {
            log.log(.coverage, "csv_error", ["error": String(describing: error)])
        }
    }
}
