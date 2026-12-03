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
    let library: LibraryStore
    let sleepTimer: SleepTimer
    let settings: AppSettings
    let ui: UIState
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

        var persistence: any LibraryPersistence = JSONFileLibraryPersistence(url: JSONFileLibraryPersistence.defaultURL)
        var forceReduceGlass = false
        #if DEBUG
        let debug = DebugLaunchOptions.current
        if debug.demoLibrary {
            persistence = EphemeralLibraryPersistence(initial: DemoLibrary.snapshot())
        } else if debug.emptyLibrary {
            persistence = EphemeralLibraryPersistence(initial: LibrarySnapshot())
        }
        forceReduceGlass = debug.reduceTransparency
        #endif

        let experiment = BackgroundExperiment(log: log) // BackgroundExperiment
        let audio = AudioSessionManager(log: log)
        let nowPlaying = NowPlayingManager(log: log)
        let player = PlayerController(log: log, audio: audio, nowPlaying: nowPlaying, backgroundExperiment: experiment)
        let client = apiKey.map { YouTubeAPIClient(apiKey: $0, bundleIdentifier: AppConfig.bundleIdentifier) }
        let library = LibraryStore(persistence: persistence, log: log)
        let sleepTimer = SleepTimer(log: log)

        self.log = log
        self.backgroundExperiment = experiment
        self.audio = audio
        self.nowPlaying = nowPlaying
        self.player = player
        self.search = SearchModel(client: client, log: log)
        self.coverage = CoverageRunner(client: client, player: player, log: log)
        self.library = library
        self.sleepTimer = sleepTimer
        self.settings = AppSettings(forceReduceGlass: forceReduceGlass)
        self.ui = UIState()
        self.hasAPIKey = client != nil

        player.sleepTimer = sleepTimer
        player.onPlaybackStarted = { [weak library] item, sourceID in
            library?.recordPlay(item, playlistID: sourceID.flatMap { UUID(uuidString: $0) })
        }
        sleepTimer.onFire = { [weak player] in
            player?.pause(source: "sleep_timer")
        }

        log.log(.settings, "keep_playing_in_background", ["enabled": LogFormat.flag(experiment.isEnabled), "at": "launch"])

        #if DEBUG
        applyDebugLaunchOptions(debug)
        #endif
    }

    // MARK: - Actions shared by screens (menus, swipe actions, buttons)

    func play(_ items: [VideoItem], startAt index: Int, sourceName: String?, sourceID: String? = nil) {
        player.play(items: items, startAt: index, sourceName: sourceName, sourceID: sourceID)
    }

    func shufflePlay(_ items: [VideoItem], sourceName: String?, sourceID: String? = nil) {
        guard !items.isEmpty else { return }
        player.setShuffle(true)
        player.play(items: items, startAt: Int.random(in: 0..<items.count), sourceName: sourceName, sourceID: sourceID)
    }

    func playNext(_ item: VideoItem) {
        player.playNext(item)
        ui.showToast("Playing next", systemImage: "text.line.first.and.arrowtriangle.forward")
    }

    func addToQueue(_ item: VideoItem) {
        player.addToQueue(item)
        ui.showToast("Added to queue", systemImage: "text.line.last.and.arrowtriangle.forward")
    }

    func toggleFavourite(_ item: VideoItem) {
        let wasFavourite = library.isFavourite(item.id)
        library.toggleFavourite(item)
        ui.showToast(wasFavourite ? "Removed from Liked Songs" : "Added to Liked Songs",
                     systemImage: wasFavourite ? "heart.slash" : "heart.fill")
    }

    func requestAddToPlaylist(_ items: [VideoItem]) {
        guard !items.isEmpty else { return }
        ui.addToPlaylist = AddToPlaylistRequest(items: items)
    }

    #if DEBUG
    /// CI screenshots only (see DebugLaunchOptions). Uses the same code paths as the UI: sample rows
    /// in Search, a normal queue load through PlayerController (YouTubePlayerKit `load(source:)` on
    /// the official IFrame player), and in-memory library data.
    func applyDebugLaunchOptions(_ options: DebugLaunchOptions) {
        guard options != DebugLaunchOptions() else { return }
        log.log(.app, "debug_launch_options", [
            "initial_tab": options.initialTab ?? "nil",
            "demo_video": options.demoVideoID ?? "nil",
            "demo_results": LogFormat.flag(options.demoResults),
            "demo_query": options.demoQuery ?? "nil",
            "demo_play_first": LogFormat.flag(options.demoPlayFirst),
            "demo_library": LogFormat.flag(options.demoLibrary),
            "now_playing": options.openNowPlaying ?? "nil",
        ])

        switch options.launchTab {
        case "library": ui.selectedTab = .library
        case "search": ui.selectedTab = .search
        case "coverage":
            ui.isSettingsPresented = true
            ui.settingsPath = [.coverage]
        case "log":
            ui.isSettingsPresented = true
            ui.settingsPath = [.log]
        default: ui.selectedTab = .home
        }

        if options.demoLibrary {
            if let lateDrives = library.playlist(DemoLibrary.lateDrivesID) {
                player.debugSeedQueue(
                    items: library.items(in: lateDrives),
                    startAt: DemoLibrary.nowPlayingIndex,
                    upNext: DemoLibrary.upNext,
                    sourceName: lateDrives.name,
                    sourceID: lateDrives.id.uuidString,
                    elapsed: DemoLibrary.nowPlayingElapsed
                )
            }
            if options.openPlaylist {
                let route = LibraryRoute.playlist(DemoLibrary.lateDrivesID)
                if ui.selectedTab == .home { ui.homePath = [route] } else { ui.libraryPath = [route] }
                ui.debugPlaylistEditing = options.playlistEdit
            }
            if options.openAddToPlaylist, let item = player.currentItem {
                requestAddToPlaylist([item])
            }
        }
        if options.libraryGrid { ui.libraryLayout = .grid }
        if options.openSettings { ui.isSettingsPresented = true }
        ui.debugScrollToBottom = options.scrollToBottom

        if let query = options.demoQuery {
            // Real search through the normal submit path; then, optionally, the same call a tap on
            // the first embeddable row makes (PlayerController.play -> YouTubePlayerKit load(source:)).
            Task { [search, player, log] in
                await search.submitDemoQuery(query)
                guard options.demoPlayFirst else { return }
                let results = VersionBadge.rankOfficialFirst(search.results) { $0.versionBadges }
                guard let index = results.firstIndex(where: { $0.embeddable == true }) else {
                    log.log(.app, "debug_play_first", ["result": "no_embeddable_result", "results": String(results.count)])
                    return
                }
                log.log(.app, "debug_play_first", ["result": "play", "index": String(index), "video": results[index].id])
                player.play(items: results, startAt: index, sourceName: "Search")
            }
        }
        if options.demoResults {
            search.showDemoResults(DemoLibrary.searchResults)
        }
        if let id = options.demoVideoID {
            player.play(items: [DebugLaunchOptions.demoItem(id: id)], startAt: 0, sourceName: "Blender open movies")
        }

        if let mode = options.openNowPlaying {
            ui.openNowPlaying(mode: mode == "video" ? .video : .song, animated: false)
            if options.openQueue { ui.nowPlayingPane = .queue }
            if options.openSleepTimer { ui.isSleepTimerPresented = true }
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
