import Foundation
import Observation

/// Composition root. Created once by the App struct and kept for the app's lifetime, so the single
/// PlayerController (and its web view) is never recreated.
@MainActor
@Observable
final class AppModel {

    let log: EventLog
    let backgroundExperiment: BackgroundExperiment // BackgroundExperiment
    let audio: AudioSessionManager
    let nowPlaying: NowPlayingManager
    let player: PlayerController
    let search: SearchModel
    let coverage: CoverageRunner
    let hasAPIKey: Bool

    private(set) var scene: AppScenePhase = .unknown

    init() {
        let log = EventLog()
        let apiKey = AppConfig.youTubeAPIKey
        log.log(.app, "launch", [
            "app": AppConfig.displayName,
            "version": AppConfig.appVersion,
            "os": ProcessInfo.processInfo.operatingSystemVersionString,
            "bundle": AppConfig.bundleIdentifier ?? "nil",
            "api_key": apiKey == nil ? "missing" : "present",
            "log_file": log.fileURL.lastPathComponent,
        ])

        let experiment = BackgroundExperiment(log: log) // BackgroundExperiment
        let audio = AudioSessionManager(log: log)
        let nowPlaying = NowPlayingManager(log: log)
        let player = PlayerController(log: log, audio: audio, nowPlaying: nowPlaying, backgroundExperiment: experiment)
        let client = apiKey.map { YouTubeAPIClient(apiKey: $0, bundleIdentifier: AppConfig.bundleIdentifier) }

        self.log = log
        self.backgroundExperiment = experiment
        self.audio = audio
        self.nowPlaying = nowPlaying
        self.player = player
        self.search = SearchModel(client: client, log: log)
        self.coverage = CoverageRunner(client: client, player: player, log: log)
        self.hasAPIKey = client != nil

        log.log(.settings, "keep_playing_in_background", ["enabled": LogFormat.flag(experiment.isEnabled), "at": "launch"])

        #if DEBUG
        applyDebugLaunchOptions(.current)
        #endif
    }

    #if DEBUG
    /// CI screenshots only (see DebugLaunchOptions). Uses the same code paths as the UI: sample rows
    /// in the Search list, and a normal queue load through PlayerController (YouTubePlayerKit
    /// `load(source:)` on the official IFrame player).
    func applyDebugLaunchOptions(_ options: DebugLaunchOptions) {
        guard options != DebugLaunchOptions() else { return }
        log.log(.app, "debug_launch_options", [
            "initial_tab": options.initialTab ?? "nil",
            "demo_video": options.demoVideoID ?? "nil",
            "demo_results": LogFormat.flag(options.demoResults),
            "demo_query": options.demoQuery ?? "nil",
            "demo_play_first": LogFormat.flag(options.demoPlayFirst),
        ])
        if let query = options.demoQuery {
            // Real search through the normal submit path; then, optionally, the same call a tap on
            // the first embeddable row makes (PlayerController.play -> YouTubePlayerKit load(source:)).
            Task { [search, player, log] in
                await search.submitDemoQuery(query)
                guard options.demoPlayFirst else { return }
                let results = search.results
                guard let index = results.firstIndex(where: { $0.embeddable == true }) else {
                    log.log(.app, "debug_play_first", ["result": "no_embeddable_result", "results": String(results.count)])
                    return
                }
                log.log(.app, "debug_play_first", ["result": "play", "index": String(index), "video": results[index].id])
                player.play(items: results, startAt: index)
            }
        }
        if options.demoResults {
            search.showDemoResults(DebugLaunchOptions.demoVideos)
        }
        if let id = options.demoVideoID {
            let item = DebugLaunchOptions.demoItem(id: id)
            let samples = DebugLaunchOptions.demoVideos
            if options.demoResults, let index = samples.firstIndex(of: item) {
                player.play(items: samples, startAt: index)
            } else {
                player.play(items: [item], startAt: 0)
            }
        }
    }
    #endif

    func scenePhaseChanged(to phase: AppScenePhase) {
        guard phase != scene else { return }
        scene = phase
        log.scene = phase
        player.scenePhaseChanged(to: phase)
        coverage.scenePhaseChanged(to: phase)
    }
}
