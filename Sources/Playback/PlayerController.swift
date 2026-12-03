import Combine
import Foundation
import Observation
import WebKit
import YouTubePlayerKit

/// Owns the single YouTube IFrame player (via YouTubePlayerKit) for the lifetime of the app.
///
/// Rules this type follows (see README "Policy note"):
/// - Playback is controlled ONLY through YouTubePlayerKit's public API (`load`, `play`, `pause`,
///   `stop`, `mute`, `unmute`, `reload`; read-only `getCurrentTime`, `getPlaybackMetadata`,
///   `requestMediaPlaybackState`; state/event publishers). No JavaScript is injected (we never
///   call `evaluate(javaScript:)`), no stream URLs are fetched, page visibility is never faked.
/// - Origin/referer: YouTubePlayerKit 2.0.5 defaults `Parameters.originURL` to
///   `https://<bundle id lowercased>` and loads the player HTML with that baseURL, which satisfies
///   the IFrame API's client identification (error 153 otherwise). We rely on that default.
@MainActor
@Observable
final class PlayerController {

    enum Mode: String, Sendable {
        case normal, coverage
    }

    // MARK: Observable state

    private(set) var phase: PlayerPhase = .unstarted
    /// YouTubePlayer.State: "idle" | "ready" | "error:<name>"
    private(set) var lifecycle = "idle"
    private(set) var lastErrorCode: Int?
    private(set) var queue = PlayQueue<VideoItem>()
    private(set) var mode: Mode = .normal
    private(set) var coverageItem: VideoItem?
    /// Our best knowledge of whether the *user* wants audio playing (vs. the system pausing it).
    private(set) var userIntendsToPlay = false
    private(set) var scene: AppScenePhase = .unknown
    /// Seconds played of the current item (polled with the documented getCurrentTime()).
    private(set) var elapsedSeconds: Double = 0
    /// Duration of the current item: Data API value first, then the player's getDuration().
    private(set) var durationSeconds: Double?
    /// The video id last handed to the player with load(source:).
    private(set) var loadedVideoID: String?

    var currentItem: VideoItem? { mode == .coverage ? coverageItem : queue.currentItem }
    var isPlaying: Bool { phase == .playing || phase == .buffering }
    var canGoNext: Bool { mode == .normal && queue.hasNext(skipping: Self.skipInQueue) }
    /// Previous is always possible with something loaded: it restarts or goes back (PreviousRule).
    var canGoPrevious: Bool { mode == .normal && queue.current != nil }
    var progress: Double {
        guard let durationSeconds, durationSeconds > 0 else { return 0 }
        return min(max(elapsedSeconds / durationSeconds, 0), 1)
    }

    /// Called once per item when it first reaches `playing` (feeds Recently Played).
    @ObservationIgnored var onPlaybackStarted: (@MainActor (VideoItem, String?) -> Void)?
    @ObservationIgnored weak var sleepTimer: SleepTimer?
    @ObservationIgnored private var progressTask: Task<Void, Never>?
    @ObservationIgnored private var seekTask: Task<Void, Never>?

    // MARK: Collaborators

    let player: YouTubePlayer
    let backgroundExperiment: BackgroundExperiment
    private let log: EventLog
    private let audio: AudioSessionManager
    private let nowPlaying: NowPlayingManager

    // MARK: Private state

    @ObservationIgnored private var cancellables = Set<AnyCancellable>()
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var pauseIntentTask: Task<Void, Never>?
    @ObservationIgnored private var phaseChangedAt = ContinuousClock.now
    @ObservationIgnored private var probeState = ProbeState()
    @ObservationIgnored private var wasPlayingBeforeInterruption = false
    @ObservationIgnored private var metadataLoggedVideoID: String?

    private struct ProbeState {
        var armed = false
        var sawLoadTransition = false
        var playingAt: ContinuousClock.Instant?
        var errorCode: Int?
    }

    init(log: EventLog, audio: AudioSessionManager, nowPlaying: NowPlayingManager, backgroundExperiment: BackgroundExperiment) {
        self.log = log
        self.audio = audio
        self.nowPlaying = nowPlaying
        self.backgroundExperiment = backgroundExperiment
        self.player = YouTubePlayer(
            source: nil,
            parameters: YouTubePlayer.Parameters(
                autoPlay: false,
                showControls: true,
                showFullscreenButton: true,
                restrictRelatedVideosToSameChannel: true
                // originURL: default = https://<bundle id> (YouTubePlayer.Parameters.defaultOriginURL)
            ),
            configuration: YouTubePlayer.Configuration(
                allowsInlineMediaPlayback: true,
                allowsPictureInPictureMediaPlayback: false
            ),
            isLoggingEnabled: false
        )
        bindPlayer()
        bindServices()
        startProgressPolling()
        log.log(.player, "init", [
            "origin": player.parameters.originURL?.absoluteString ?? "nil",
            "library": "YouTubePlayerKit",
        ])
    }

    /// Queue navigation skips videos the Data API says are not embeddable (they would only error).
    nonisolated static func skipInQueue(_ item: VideoItem) -> Bool {
        item.isKnownNotEmbeddable
    }

    // MARK: - User-facing controls

    /// Plays `items[index]` and queues the rest as "Then from <sourceName>". The user's Up Next
    /// entries are kept (they play before the rest of the new list).
    func play(items: [VideoItem], startAt index: Int, sourceName: String? = nil, sourceID: String? = nil) {
        guard mode == .normal else {
            log.log(.queue, "ignored", ["reason": "coverage_running"])
            return
        }
        queue.start(items: items, at: index, sourceName: sourceName, sourceID: sourceID)
        log.log(.queue, "set", [
            "count": String(items.count),
            "index": String(index),
            "up_next_kept": String(queue.upNext.count),
            "shuffle": LogFormat.flag(queue.isShuffled),
        ])
        guard let item = queue.currentItem else { return }
        load(item, reason: "user_tap")
    }

    func playNext(_ item: VideoItem) {
        queue.playNext(item)
        log.log(.queue, "play_next", ["video": item.id, "up_next": String(queue.upNext.count)])
        refreshRemoteCommands()
    }

    func addToQueue(_ item: VideoItem) {
        queue.addToQueue(item)
        log.log(.queue, "add_to_queue", ["video": item.id, "up_next": String(queue.upNext.count)])
        refreshRemoteCommands()
    }

    func clearUpNext() {
        queue.clearUpNext()
        log.log(.queue, "clear_up_next")
        refreshRemoteCommands()
    }

    func removeUpNext(atOffsets offsets: IndexSet) {
        queue.removeUpNext(atOffsets: offsets)
        refreshRemoteCommands()
    }

    func moveUpNext(fromOffsets source: IndexSet, toOffset destination: Int) {
        queue.moveUpNext(fromOffsets: source, toOffset: destination)
    }

    func removeRemaining(atOffsets offsets: IndexSet) {
        queue.removeRemaining(atOffsets: offsets)
        refreshRemoteCommands()
    }

    func moveRemaining(fromOffsets source: IndexSet, toOffset destination: Int) {
        queue.moveRemaining(fromOffsets: source, toOffset: destination)
    }

    func jump(toEntry id: Int) {
        guard mode == .normal, let item = queue.jump(toEntry: id) else { return }
        load(item, reason: "queue_tap")
    }

    func setShuffle(_ on: Bool) {
        queue.setShuffle(on)
        log.log(.queue, "shuffle", ["on": LogFormat.flag(on)])
    }

    func reshuffle() {
        queue.reshuffle()
        log.log(.queue, "reshuffle")
    }

    func cycleRepeatMode() {
        queue.repeatMode = queue.repeatMode.next
        log.log(.queue, "repeat", ["mode": queue.repeatMode.rawValue])
        refreshRemoteCommands()
    }

    /// Seeks with the documented seek(to:allowSeekAhead:).
    func seek(to seconds: Double, source: String) {
        guard mode == .normal, currentItem != nil else { return }
        let target = max(0, min(seconds, durationSeconds ?? seconds))
        elapsedSeconds = target
        log.log(.player, "seek", ["to_s": LogFormat.seconds(target), "source": source])
        seekTask?.cancel()
        seekTask = Task { [weak self] in
            guard let self, self.playerAcceptsCommands else { return }
            do {
                try await self.player.seek(to: Measurement(value: target, unit: UnitDuration.seconds), allowSeekAhead: true)
            } catch {
                self.logAPIError("seek", error, source: source)
            }
        }
        updateNowPlaying(rate: isPlaying ? 1 : 0)
    }

    func togglePlayPause(source: String) {
        if isPlaying {
            pause(source: source)
        } else {
            resume(source: source)
        }
    }

    func pause(source: String) {
        guard mode == .normal else { return }
        pauseIntentTask?.cancel()
        setIntent(false, source: source)
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.player.pause()
            } catch {
                self.logAPIError("pause", error, source: source)
            }
        }
    }

    func resume(source: String) {
        guard mode == .normal, let item = currentItem else { return }
        // The queue can point at an item the player doesn't have yet (e.g. after a coverage run
        // or a restored queue): load it rather than calling play() on something else.
        if loadedVideoID != item.id {
            load(item, reason: source)
            return
        }
        setIntent(true, source: source)
        audio.activateIfNeeded(reason: source)
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.player.play()
            } catch {
                self.logAPIError("play", error, source: source)
            }
        }
    }

    func next(source: String) {
        guard mode == .normal else { return }
        guard let item = queue.advance(skipping: Self.skipInQueue) else {
            log.log(.queue, "next_unavailable", ["source": source])
            return
        }
        load(item, reason: source)
    }

    /// Restarts the track if more than 3 s have played (or there is nothing before it), otherwise
    /// goes to the previous track (PreviousRule).
    func previous(source: String) {
        guard mode == .normal, queue.current != nil else { return }
        let action = PreviousRule.action(
            elapsedSeconds: elapsedSeconds,
            hasPrevious: queue.hasPrevious(skipping: Self.skipInQueue)
        )
        switch action {
        case .restartCurrent:
            seek(to: 0, source: source)
        case .previousTrack:
            guard let item = queue.retreat(skipping: Self.skipInQueue) else { return }
            load(item, reason: source)
        }
    }

    // MARK: - Scene

    func scenePhaseChanged(to newScene: AppScenePhase) {
        let old = scene
        guard old != newScene else { return }
        scene = newScene
        log.log(.scene, "phase", [
            "from": old.rawValue,
            "to": newScene.rawValue,
            "player_state": phase.logName,
            "intent": userIntendsToPlay ? "play" : "pause",
            "video": currentItem?.id ?? "nil",
            "audio_route": audio.currentRouteDescription(),
        ])
        if newScene == .active {
            // Snapshot what WebKit thinks on return, to compare with the IFrame state.
            logWebKitMediaState(context: "foreground_return")
        }
        // BackgroundExperiment: the only hook into the auto-resume experiment.
        backgroundExperiment.sceneChanged(from: old, to: newScene, controller: self)
    }

    // MARK: - Hooks used only by BackgroundExperiment

    /// The documented `play()` call, nothing else. Logs the JS bridge result.
    func requestAutoResume(attempt: Int, watch: Int) {
        audio.activateIfNeeded(reason: "auto_resume")
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.player.play()
                self.log.log(.resume, "play_call", ["watch": String(watch), "attempt": String(attempt), "js_result": "ok"])
            } catch {
                self.log.log(.resume, "play_call", [
                    "watch": String(watch), "attempt": String(attempt), "js_result": "error",
                    "error": Self.short(error),
                ])
            }
        }
    }

    /// Logs WKWebView's own media playback state (documented YouTubePlayerKit API).
    func logWebKitMediaState(context: String) {
        Task { [weak self] in
            guard let self else { return }
            let state = await self.player.requestMediaPlaybackState()
            self.log.log(.player, "webkit_media_state", ["context": context, "state": Self.name(for: state)])
        }
    }

    // MARK: - Coverage hooks (used only by CoverageRunner)

    func beginCoverageMode() async {
        pauseIntentTask?.cancel()
        loadTask?.cancel()
        setIntent(false, source: "coverage_start")
        mode = .coverage
        nowPlaying.clear()
        if playerAcceptsCommands {
            try? await player.pause()
        }
        log.log(.coverage, "mode", ["mode": "coverage"])
    }

    func endCoverageMode() async {
        probeState = ProbeState()
        if playerAcceptsCommands {
            try? await player.stop()
            try? await player.unmute()
        }
        coverageItem = nil
        queue.clear() // the loaded video no longer matches the old queue
        loadedVideoID = nil
        elapsedSeconds = 0
        durationSeconds = nil
        mode = .normal
        log.log(.coverage, "mode", ["mode": "normal"])
    }

    /// Loads one video muted and waits until it reaches `playing` (then dwells), reports an IFrame
    /// error, or times out.
    func probe(item: VideoItem, timeout: Duration, dwell: Duration) async -> CoverageOutcome {
        precondition(mode == .coverage, "probe() requires coverage mode")
        coverageItem = item
        probeState = ProbeState()
        lastErrorCode = nil
        guard await ensurePlayerReady() else {
            return .loadFailed(reason: "player_not_ready_\(lifecycle)")
        }
        try? await player.mute()
        let clock = ContinuousClock()
        let start = clock.now
        probeState.armed = true
        do {
            try await player.load(source: .video(id: item.id))
        } catch {
            probeState.armed = false
            return .loadFailed(reason: "load_js_error")
        }
        defer { probeState.armed = false }
        var checkedMetadata = false
        while clock.now - start < timeout {
            if Task.isCancelled {
                return .loadFailed(reason: "cancelled")
            }
            if let code = probeState.errorCode {
                return .error(code: code)
            }
            if let playingAt = probeState.playingAt {
                let secondsToPlay = (playingAt - start).inSeconds
                try? await Task.sleep(for: dwell)
                return .playing(secondsToPlay: secondsToPlay)
            }
            // Fallback: the player went straight to `playing` without an unstarted/buffering
            // transition we could attribute to this load. Confirm via the loaded video's id.
            if !checkedMetadata, phase == .playing, clock.now - start > .milliseconds(1500) {
                checkedMetadata = true
                if let metadata = try? await player.getPlaybackMetadata(), metadata.videoId == item.id {
                    let secondsToPlay = (clock.now - start).inSeconds
                    try? await Task.sleep(for: dwell)
                    return .playing(secondsToPlay: secondsToPlay)
                }
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return .timeout(lastState: phase.logName)
    }

    // MARK: - Loading

    private func load(_ item: VideoItem, reason: String) {
        setIntent(true, source: reason)
        audio.activateIfNeeded(reason: reason)
        lastErrorCode = nil
        loadedVideoID = item.id
        elapsedSeconds = 0
        durationSeconds = item.durationSeconds.flatMap { $0 > 0 ? Double($0) : nil }
        log.log(.queue, "load", [
            "video": item.id,
            "played": String(queue.history.count),
            "upcoming": String(queue.upcoming.count),
            "reason": reason,
            "api_embeddable": item.embeddable.map(LogFormat.flag) ?? "nil",
        ])
        updateNowPlaying(rate: 0)
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            guard let self else { return }
            // Generous: right after launch the IFrame API is still loading over the network.
            guard await self.ensurePlayerReady(timeout: .seconds(20)) else { return }
            do {
                try await self.player.load(source: .video(id: item.id))
            } catch {
                self.logAPIError("load", error, source: reason)
            }
        }
    }

    /// True if the JS player object exists and accepts commands. Per-video errors (100/101/150/...)
    /// leave the player usable; only page-level failures need a reload.
    private var playerAcceptsCommands: Bool {
        switch player.state {
        case .ready: return true
        case .idle: return false
        case .error(let error): return Self.isPerVideoError(error)
        }
    }

    private func ensurePlayerReady(timeout: Duration = .seconds(10)) async -> Bool {
        if playerAcceptsCommands { return true }
        if case .error(let error) = player.state {
            // e.g. the WebContent process was killed while backgrounded: reload the player page.
            log.log(.player, "reload", ["reason": Self.name(for: error)])
            do {
                try await player.reload()
            } catch {
                log.log(.playerError, "reload_failed", ["error": Self.short(error)])
                return false
            }
            return playerAcceptsCommands
        }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while clock.now < deadline {
            if playerAcceptsCommands { return true }
            if Task.isCancelled { return false }
            try? await Task.sleep(for: .milliseconds(100))
        }
        log.log(.playerError, "not_ready_timeout", ["lifecycle": lifecycle])
        return false
    }

    // MARK: - Player bindings

    private func bindPlayer() {
        // Publishers deliver on the main queue (receive(on: DispatchQueue.main) inside the library).
        player.statePublisher
            .sink { [weak self] state in
                MainActor.assumeIsolated {
                    self?.handle(state: state)
                }
            }
            .store(in: &cancellables)

        // Raw events: authoritative source for every state change (including repeats) and for the
        // raw `onError` code (the library's Error enum folds 101 and 150 together).
        player.eventPublisher
            .sink { [weak self] event in
                MainActor.assumeIsolated {
                    self?.handle(event: event)
                }
            }
            .store(in: &cancellables)
    }

    private func handle(state: YouTubePlayer.State) {
        switch state {
        case .idle:
            lifecycle = "idle"
            log.log(.player, "lifecycle", ["state": "idle"])
        case .ready:
            lifecycle = "ready"
            log.log(.player, "lifecycle", ["state": "ready"])
        case .error(let error):
            lifecycle = "error:" + Self.name(for: error)
            log.log(.playerError, "lifecycle_error", [
                "error": Self.name(for: error),
                "video": currentItem?.id ?? "nil",
                "mode": mode.rawValue,
            ])
        }
    }

    private func handle(event: YouTubePlayer.Event) {
        switch event.name {
        case .stateChange:
            guard let raw = event.data?.value(as: Int.self) else {
                log.log(.player, "state_unparsed", ["data": event.data?.value ?? "nil"])
                return
            }
            apply(phase: PlayerPhase(rawValue: raw))
        case .error:
            handlePlayerError(code: event.data?.value(as: Int.self), raw: event.data?.value)
        case .videoProgress, .loadProgress:
            break // high-frequency; not useful in the log
        default:
            log.log(.player, "event", [
                "name": event.name.rawValue,
                "data": String((event.data?.value ?? "nil").prefix(200)),
            ])
        }
    }

    private func apply(phase newPhase: PlayerPhase) {
        let old = phase
        let now = ContinuousClock.now
        let previousDuration = (now - phaseChangedAt).inSeconds
        phase = newPhase
        phaseChangedAt = now
        log.log(.player, "state", [
            "state": newPhase.logName,
            "prev": old.logName,
            "prev_dur_s": LogFormat.seconds(previousDuration),
            "video": currentItem?.id ?? "nil",
            "mode": mode.rawValue,
            "intent": userIntendsToPlay ? "play" : "pause",
        ])

        if mode == .coverage {
            guard probeState.armed else { return }
            switch newPhase {
            case .unstarted, .buffering, .cued:
                probeState.sawLoadTransition = true
            case .playing where probeState.sawLoadTransition && probeState.playingAt == nil:
                probeState.playingAt = now
            default:
                break
            }
            return
        }

        switch newPhase {
        case .playing:
            pauseIntentTask?.cancel()
            lastErrorCode = nil
            setIntent(true, source: "player_playing")
            updateNowPlaying(rate: 1)
            logMetadataOnce()
        case .paused:
            updateNowPlaying(rate: 0)
            schedulePauseIntentCheck()
        case .ended:
            updateNowPlaying(rate: 0)
            trackEnded()
        default:
            break
        }
    }

    private func trackEnded() {
        if sleepTimer?.shouldStopAtTrackEnd() == true {
            setIntent(false, source: "sleep_timer_end_of_track")
            log.log(.queue, "stopped", ["reason": "sleep_timer_end_of_track"])
            return
        }
        if queue.repeatMode == .one, queue.current != nil {
            log.log(.queue, "repeat_one")
            seek(to: 0, source: "repeat_one")
            resume(source: "repeat_one")
            return
        }
        autoAdvance()
    }

    private func handlePlayerError(code: Int?, raw: String?) {
        lastErrorCode = code
        log.log(.playerError, "error", [
            "code": code.map { String($0) } ?? "nil",
            "name": code.map(IFrameErrorCode.name(for:)) ?? "unparsed",
            "raw": raw ?? "nil",
            "video": currentItem?.id ?? "nil",
            "mode": mode.rawValue,
        ])
        if mode == .coverage, probeState.armed, probeState.errorCode == nil {
            probeState.errorCode = code ?? -1
        }
    }

    /// A pause seen while foregrounded that is still in place 1 s later (and the scene is still
    /// active) is treated as the user's own pause, e.g. via the controls inside the iframe. A pause
    /// that coincides with leaving the foreground is not, so the background experiment can act.
    private func schedulePauseIntentCheck() {
        pauseIntentTask?.cancel()
        guard scene == .active else { return }
        pauseIntentTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self, !Task.isCancelled else { return }
            if self.scene == .active, self.phase == .paused {
                self.setIntent(false, source: "paused_in_foreground")
            }
        }
    }

    private func autoAdvance() {
        guard let item = queue.advance(skipping: Self.skipInQueue) else {
            setIntent(false, source: "queue_end")
            log.log(.queue, "end_of_queue")
            sleepTimer?.queueDidEnd()
            return
        }
        log.log(.queue, "auto_advance", ["to": item.id])
        load(item, reason: "auto_advance")
    }

    private func setIntent(_ wantsPlay: Bool, source: String) {
        guard userIntendsToPlay != wantsPlay else { return }
        userIntendsToPlay = wantsPlay
        log.log(.player, "intent", ["intent": wantsPlay ? "play" : "pause", "source": source])
    }

    // MARK: - Services

    private func bindServices() {
        nowPlaying.onCommand = { [weak self] command in
            self?.handleRemote(command)
        }
        audio.onInterruption = { [weak self] event in
            self?.handleInterruption(event)
        }
        audio.onOldDeviceUnavailable = { [weak self] in
            // Headphones unplugged: the platform convention is to pause.
            self?.pause(source: "route_old_device_unavailable")
        }
    }

    private func handleRemote(_ command: NowPlayingManager.Command) {
        guard mode == .normal else {
            log.log(.remote, "ignored", ["command": command.rawValue, "reason": "coverage_running"])
            return
        }
        switch command {
        case .play: resume(source: "remote_play")
        case .pause: pause(source: "remote_pause")
        case .togglePlayPause: togglePlayPause(source: "remote_toggle")
        case .next: next(source: "remote_next")
        case .previous: previous(source: "remote_previous")
        }
    }

    private func handleInterruption(_ event: AudioSessionManager.InterruptionEvent) {
        switch event {
        case .began:
            wasPlayingBeforeInterruption = userIntendsToPlay
        case .ended(let shouldResume):
            if shouldResume, wasPlayingBeforeInterruption, mode == .normal {
                resume(source: "interruption_ended")
            } else {
                log.log(.audio, "interruption_no_resume", [
                    "should_resume": LogFormat.flag(shouldResume),
                    "was_playing": LogFormat.flag(wasPlayingBeforeInterruption),
                ])
            }
            wasPlayingBeforeInterruption = false
        }
    }

    private func refreshRemoteCommands() {
        guard mode == .normal else { return }
        nowPlaying.setNextPreviousEnabled(next: canGoNext, previous: canGoPrevious)
    }

    private func updateNowPlaying(rate: Double) {
        guard mode == .normal, let item = queue.currentItem else { return }
        let duration = durationSeconds ?? item.durationSeconds.map { Double($0) }
        nowPlaying.setNextPreviousEnabled(next: canGoNext, previous: canGoPrevious)
        Task { [weak self] in
            guard let self else { return }
            let elapsed = try? await self.player.getCurrentTime().converted(to: .seconds).value
            // Drop stale updates if the item changed while we were waiting on the JS bridge.
            guard self.queue.currentItem?.id == item.id, self.mode == .normal else { return }
            self.nowPlaying.update(
                title: item.title,
                artist: item.channelTitle,
                duration: duration,
                elapsed: elapsed,
                rate: rate
            )
        }
    }

    /// Logs the player's own metadata for the current video once (first `playing`). Includes the
    /// unofficial `backgroundable` flag from the IFrame player's video data - relevant to what
    /// this prototype measures. Read-only; via YouTubePlayerKit's public getPlaybackMetadata().
    private func logMetadataOnce() {
        guard let current = queue.currentItem, metadataLoggedVideoID != current.id else { return }
        let id = current.id
        metadataLoggedVideoID = id
        onPlaybackStarted?(current, queue.sourceID)
        Task { [weak self] in
            guard let self else { return }
            guard let metadata = try? await self.player.getPlaybackMetadata() else {
                self.log.log(.player, "metadata", ["video": id, "available": "false"])
                return
            }
            self.log.log(.player, "metadata", [
                "video": id,
                "available": "true",
                "player_video_id": metadata.videoId ?? "nil",
                "backgroundable": metadata.backgroundable.map(LogFormat.flag) ?? "nil",
                "is_playable": metadata.isPlayable.map(LogFormat.flag) ?? "nil",
                "error_code": metadata.errorCode.map { String($0) } ?? "nil",
                "quality": metadata.videoQuality ?? "nil",
            ])
        }
    }

    // MARK: - Progress

    /// Twice a second while playing: elapsed time via the documented getCurrentTime(), and the
    /// duration via getDuration() if the Data API didn't give one.
    private func startProgressPolling() {
        progressTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard let self else { return }
                await self.pollProgress()
            }
        }
    }

    private func pollProgress() async {
        guard mode == .normal, phase == .playing, playerAcceptsCommands, let id = loadedVideoID else { return }
        if let time = try? await player.getCurrentTime() {
            guard loadedVideoID == id else { return }
            elapsedSeconds = time.converted(to: .seconds).value
        }
        if durationSeconds == nil, let duration = try? await player.getDuration() {
            let seconds = duration.converted(to: .seconds).value
            if loadedVideoID == id, seconds > 0 { durationSeconds = seconds }
        }
    }

    #if DEBUG
    /// CI screenshots only (`-demoLibrary`): puts a queue in place without loading the player, so
    /// Now Playing and the mini-player have something to show offline. Pressing play then loads
    /// the current item through the normal path (see `resume`).
    func debugSeedQueue(items: [VideoItem], startAt index: Int, upNext: [VideoItem], sourceName: String, sourceID: String?, elapsed: Double) {
        queue.start(items: items, at: index, sourceName: sourceName, sourceID: sourceID)
        for item in upNext { queue.addToQueue(item) }
        elapsedSeconds = elapsed
        durationSeconds = queue.currentItem?.durationSeconds.map { Double($0) }
        log.log(.app, "debug_seed_queue", ["items": String(items.count), "up_next": String(upNext.count)])
    }
    #endif

    // MARK: - Helpers

    private func logAPIError(_ call: String, _ error: any Error, source: String) {
        log.log(.playerError, "api_call_failed", ["call": call, "source": source, "error": Self.short(error)])
    }

    private nonisolated static func short(_ error: any Error) -> String {
        if let apiError = error as? YouTubePlayer.APIError {
            return apiError.reason ?? apiError.underlyingError.map { String(describing: $0) } ?? "api_error"
        }
        return String(String(describing: error).prefix(200))
    }

    private nonisolated static func isPerVideoError(_ error: YouTubePlayer.Error) -> Bool {
        switch error {
        case .invalidSource, .html5NotSupported, .notFound, .embeddedVideoPlayingNotAllowed, .missingAPIClientIdentification:
            return true
        default:
            return false
        }
    }

    private nonisolated static func name(for error: YouTubePlayer.Error) -> String {
        switch error {
        case .setupFailed: return "setup_failed"
        case .didFailProvisionalNavigation: return "did_fail_provisional_navigation"
        case .didFailNavigation: return "did_fail_navigation"
        case .webContentProcessDidTerminate: return "webcontent_process_terminated"
        case .iFrameApiFailedToLoad: return "iframe_api_failed_to_load"
        case .invalidSource: return "invalid_source"
        case .html5NotSupported: return "html5_not_supported"
        case .notFound: return "not_found"
        case .embeddedVideoPlayingNotAllowed: return "embedding_not_allowed"
        case .missingAPIClientIdentification: return "missing_api_client_identification"
        @unknown default: return "unknown"
        }
    }

    private nonisolated static func name(for state: WKMediaPlaybackState) -> String {
        switch state {
        case .none: return "none"
        case .playing: return "playing"
        case .paused: return "paused"
        case .suspended: return "suspended"
        @unknown default: return "unknown_\(state.rawValue)"
        }
    }
}
