import Foundation
import Observation

// =====================================================================================
// EXPERIMENT: background auto-resume of the embedded YouTube player.
//
// YouTube's API Developer Policies do not permit background playback of the embedded player
// (nor hiding it). This file exists only to MEASURE how the official IFrame player behaves on a
// real iPhone when the app is switched away from or the device is locked, on the owner's own
// devices via TestFlight internal testing. It must not ship to the public.
//
// Everything experiment-specific lives here. To remove the experiment:
//   1. delete this file,
//   2. delete the lines marked "BackgroundExperiment" in PlayerController.swift, AppModel.swift,
//      SettingsView.swift and LogView.swift,
//   3. remove `UIBackgroundModes: [audio]` from project.yml.
//
// What it does (only when the "Keep playing in background" toggle is ON, default ON):
//   When the scene leaves `.active`, watch the player for ~3 s. If it reports `paused` and the
//   user had not paused it themselves, call the documented YouTubePlayerKit `play()` once, then
//   retry at most 2 more times, 0.5 s apart, logging whether the state returned to `playing`.
//   When OFF: log that it was skipped and do nothing (the system pauses as it likes).
// =====================================================================================

@MainActor
@Observable
final class BackgroundExperiment {

    static let defaultsKey = "keepPlayingInBackground"
    static let watchWindow: Duration = .seconds(3)
    static let retryDelay: Duration = .milliseconds(500)
    /// First attempt + at most 2 retries.
    static let maxAttempts = 3

    /// Settings toggle "Keep playing in background". Persisted in UserDefaults; default ON.
    var isEnabled: Bool {
        get { enabledStorage }
        set {
            guard newValue != enabledStorage else { return }
            enabledStorage = newValue
            UserDefaults.standard.set(newValue, forKey: Self.defaultsKey)
            log.log(.settings, "keep_playing_in_background", ["enabled": LogFormat.flag(newValue)])
        }
    }

    /// Human-readable result of the most recent watch, shown under the toggle.
    private(set) var lastOutcome: String?

    private var enabledStorage: Bool
    private let log: EventLog
    @ObservationIgnored private var watchTask: Task<Void, Never>?
    @ObservationIgnored private var watchCounter = 0

    init(log: EventLog) {
        self.log = log
        self.enabledStorage = UserDefaults.standard.object(forKey: Self.defaultsKey) as? Bool ?? true
    }

    /// Called by PlayerController on every scene phase change.
    func sceneChanged(from old: AppScenePhase, to new: AppScenePhase, controller: PlayerController) {
        if new == .active {
            if let task = watchTask {
                task.cancel()
                watchTask = nil
                log.log(.resume, "watch_cancel", ["watch": String(watchCounter), "reason": "returned_to_foreground"])
            }
            return
        }
        // active -> inactive -> background is one departure; the window starts at the first step.
        guard old == .active else { return }

        let state = controller.phase.logName
        guard isEnabled else {
            log.log(.resume, "skipped", ["reason": "toggle_off", "player_state": state])
            return
        }
        guard controller.mode == .normal else {
            log.log(.resume, "skipped", ["reason": "coverage_mode", "player_state": state])
            return
        }
        guard controller.userIntendsToPlay else {
            log.log(.resume, "skipped", ["reason": "user_not_playing", "player_state": state])
            return
        }

        watchTask?.cancel()
        watchCounter += 1
        let watch = watchCounter
        log.log(.resume, "watch_start", [
            "watch": String(watch),
            "window_s": LogFormat.seconds(Self.watchWindow.inSeconds),
            "player_state": state,
            "to": new.rawValue,
        ])
        watchTask = Task { [weak self, weak controller] in
            guard let self, let controller else { return }
            await self.watch(watch, controller: controller)
        }
    }

    private func watch(_ watch: Int, controller: PlayerController) async {
        let w = String(watch)
        let clock = ContinuousClock()
        let start = clock.now

        // 1. Wait (up to the window) for the player to report `paused`.
        var pauseSeen = false
        while clock.now - start < Self.watchWindow {
            if Task.isCancelled { return }
            if controller.phase == .paused {
                pauseSeen = true
                break
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        let afterSeconds = LogFormat.seconds((clock.now - start).inSeconds)
        guard pauseSeen else {
            log.log(.resume, "watch_end", ["watch": w, "pause_seen": "false", "player_state": controller.phase.logName, "elapsed_s": afterSeconds])
            lastOutcome = "No pause within \(Self.watchWindow.inSeconds)s (state \(controller.phase.logName))"
            return
        }
        guard controller.userIntendsToPlay, controller.mode == .normal else {
            log.log(.resume, "skipped", ["watch": w, "reason": "user_paused", "after_s": afterSeconds])
            lastOutcome = "Paused by user; not resumed"
            return
        }
        log.log(.resume, "pause_detected", ["watch": w, "after_s": afterSeconds])

        // 2. Documented play() once, then at most 2 retries, 0.5 s apart.
        var success = false
        var attempts = 0
        for attempt in 1...Self.maxAttempts {
            if Task.isCancelled { break }
            attempts = attempt
            log.log(.resume, "attempt", ["watch": w, "attempt": String(attempt), "player_state_before": controller.phase.logName])
            controller.requestAutoResume(attempt: attempt, watch: watch)
            try? await Task.sleep(for: Self.retryDelay)
            let after = controller.phase
            log.log(.resume, "check", [
                "watch": w,
                "attempt": String(attempt),
                "player_state_after": after.logName,
                "returned_to_playing": LogFormat.flag(after == .playing),
            ])
            controller.logWebKitMediaState(context: "resume_w\(watch)_a\(attempt)")
            if after == .playing {
                success = true
                break
            }
        }
        log.log(.resume, "result", ["watch": w, "success": LogFormat.flag(success), "attempts": String(attempts)])
        lastOutcome = success
            ? "Resumed after \(attempts) attempt(s)"
            : "Not resumed after \(attempts) attempt(s) (state \(controller.phase.logName))"

        // 3. Did it stay playing? (The system may pause again a moment later.)
        try? await Task.sleep(for: .seconds(3))
        if !Task.isCancelled {
            log.log(.resume, "followup", ["watch": w, "after_s": "3.000", "player_state": controller.phase.logName])
        }
    }
}
