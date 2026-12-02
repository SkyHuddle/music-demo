import Foundation
import MediaPlayer

/// Lock-screen / Control Center integration via MPRemoteCommandCenter + MPNowPlayingInfoCenter.
///
/// MEASUREMENT NOTE: WebKit may publish its *own* Now Playing session for the <video> element in
/// the YouTube iframe (with its own metadata and its own handling of the remote commands). Which
/// session the system shows, and whether our handlers or WebKit's receive play/pause/next, is one
/// of the things this prototype measures - every command we receive is logged with `cat=remote`.
@MainActor
final class NowPlayingManager {

    enum Command: String, Sendable {
        case play, pause, togglePlayPause = "toggle_play_pause", next, previous
    }

    var onCommand: (@MainActor (Command) -> Void)?

    private let log: EventLog
    private var targets: [(MPRemoteCommand, Any)] = []

    init(log: EventLog) {
        self.log = log
        registerCommands()
    }

    private func registerCommands() {
        let center = MPRemoteCommandCenter.shared()
        register(center.playCommand, as: .play)
        register(center.pauseCommand, as: .pause)
        register(center.togglePlayPauseCommand, as: .togglePlayPause)
        register(center.nextTrackCommand, as: .next)
        register(center.previousTrackCommand, as: .previous)
        // Not supported by this prototype; disabled so the system doesn't show them.
        center.skipForwardCommand.isEnabled = false
        center.skipBackwardCommand.isEnabled = false
        center.changePlaybackPositionCommand.isEnabled = false
        log.log(.remote, "commands_registered", ["commands": "play,pause,toggle,next,previous"])
    }

    private func register(_ command: MPRemoteCommand, as name: Command) {
        command.isEnabled = true
        // Explicitly @Sendable (=> nonisolated): MediaPlayer may invoke handlers off the main
        // thread, and an implicitly main-actor-isolated closure would trap at runtime under
        // Swift 6. We hop to the main actor and report success immediately; whether playback
        // actually changed is visible in the log via the following player state events.
        let token = command.addTarget { @Sendable [weak self] _ in
            Task { @MainActor in
                self?.receive(name)
            }
            return .success
        }
        targets.append((command, token))
    }

    private func receive(_ command: Command) {
        log.log(.remote, "command", ["command": command.rawValue])
        onCommand?(command)
    }

    func setNextPreviousEnabled(next: Bool, previous: Bool) {
        let center = MPRemoteCommandCenter.shared()
        center.nextTrackCommand.isEnabled = next
        center.previousTrackCommand.isEnabled = previous
    }

    /// Publishes metadata. `rate` 1 = playing, 0 = paused; the system extrapolates elapsed time.
    func update(title: String, artist: String, duration: Double?, elapsed: Double?, rate: Double) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: artist,
            MPNowPlayingInfoPropertyPlaybackRate: rate,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.video.rawValue,
        ]
        if let duration, duration > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = duration
        }
        if let elapsed {
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = elapsed
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        log.log(.nowPlaying, "info_set", [
            "title": title,
            "duration": duration.map(LogFormat.seconds) ?? "nil",
            "elapsed": elapsed.map(LogFormat.seconds) ?? "nil",
            "rate": String(format: "%.1f", rate),
        ])
    }

    func clear() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        log.log(.nowPlaying, "info_cleared")
    }
}
