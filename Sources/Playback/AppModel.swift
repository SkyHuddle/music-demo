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
    }

    func scenePhaseChanged(to phase: AppScenePhase) {
        guard phase != scene else { return }
        scene = phase
        log.scene = phase
        player.scenePhaseChanged(to: phase)
        coverage.scenePhaseChanged(to: phase)
    }
}
