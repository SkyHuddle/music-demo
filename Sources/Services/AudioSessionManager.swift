import AVFoundation
import Foundation

/// Owns the app's AVAudioSession: category `.playback` (required for audio to be eligible to
/// continue in the background), activation on first play, and logging of interruptions and route
/// changes. Callbacks let the PlayerController react (pause on headphones unplugged, etc.).
///
/// Note: the audio itself is produced by WebKit's media stack inside the YouTube iframe; this
/// session only sets the app-level policy. Whether WebKit honours it for the embedded player is
/// exactly what the prototype measures.
@MainActor
final class AudioSessionManager {

    enum InterruptionEvent {
        case began
        case ended(shouldResume: Bool)
    }

    var onInterruption: (@MainActor (InterruptionEvent) -> Void)?
    /// Fired when the previous output device went away (e.g. headphones unplugged).
    var onOldDeviceUnavailable: (@MainActor () -> Void)?

    private(set) var isActive = false
    private let log: EventLog
    private var observers: [any NSObjectProtocol] = []

    init(log: EventLog) {
        self.log = log
        configureCategory()
        observeNotifications()
    }

    private func configureCategory() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [])
            log.log(.audio, "category_set", ["category": "playback", "mode": "default", "ok": "true"])
        } catch {
            log.log(.audio, "category_set", ["category": "playback", "ok": "false", "error": String(describing: error)])
        }
    }

    /// Called right before the first play request (and harmlessly on later ones).
    func activateIfNeeded(reason: String) {
        guard !isActive else { return }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            isActive = true
            log.log(.audio, "session_activate", ["ok": "true", "reason": reason, "route": currentRouteDescription()])
        } catch {
            log.log(.audio, "session_activate", ["ok": "false", "reason": reason, "error": String(describing: error)])
        }
    }

    func currentRouteDescription() -> String {
        AVAudioSession.sharedInstance().currentRoute.outputs
            .map { $0.portType.rawValue }
            .joined(separator: "+")
    }

    // MARK: Notifications

    private func observeNotifications() {
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()

        // The block is @Sendable and may run off the main actor in principle; extract plain values
        // first, then hop to the main actor. (queue: .main makes delivery main-thread anyway.)
        observers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: session, queue: .main
        ) { [weak self] note in
            let typeRaw = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? NSNumber)?.uintValue
            let optionsRaw = (note.userInfo?[AVAudioSessionInterruptionOptionKey] as? NSNumber)?.uintValue
            let reasonRaw = (note.userInfo?[AVAudioSessionInterruptionReasonKey] as? NSNumber)?.uintValue
            Task { @MainActor in
                self?.handleInterruption(typeRaw: typeRaw, optionsRaw: optionsRaw, reasonRaw: reasonRaw)
            }
        })

        observers.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: session, queue: .main
        ) { [weak self] note in
            let reasonRaw = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? NSNumber)?.uintValue
            let previous = (note.userInfo?[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription)?
                .outputs.map { $0.portType.rawValue }.joined(separator: "+")
            Task { @MainActor in
                self?.handleRouteChange(reasonRaw: reasonRaw, previousRoute: previous)
            }
        })

        observers.append(center.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification, object: session, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.log.log(.audio, "media_services_reset")
                self.isActive = false
                self.configureCategory()
            }
        })
    }

    private func handleInterruption(typeRaw: UInt?, optionsRaw: UInt?, reasonRaw: UInt?) {
        guard let typeRaw, let type = AVAudioSession.InterruptionType(rawValue: typeRaw) else {
            log.log(.audio, "interruption", ["type": "unparsed"])
            return
        }
        switch type {
        case .began:
            // Interruption ends our activation; we re-activate on the next play.
            isActive = false
            log.log(.audio, "interruption", [
                "type": "began",
                "reason_raw": reasonRaw.map { String($0) } ?? "nil",
            ])
            onInterruption?(.began)
        case .ended:
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw ?? 0)
            let shouldResume = options.contains(.shouldResume)
            log.log(.audio, "interruption", ["type": "ended", "should_resume": LogFormat.flag(shouldResume)])
            onInterruption?(.ended(shouldResume: shouldResume))
        @unknown default:
            log.log(.audio, "interruption", ["type": "unknown_\(typeRaw)"])
        }
    }

    private func handleRouteChange(reasonRaw: UInt?, previousRoute: String?) {
        let reason = reasonRaw.flatMap { AVAudioSession.RouteChangeReason(rawValue: $0) }
        log.log(.audio, "route_change", [
            "reason": reason.map(Self.name(for:)) ?? "unparsed",
            "reason_raw": reasonRaw.map { String($0) } ?? "nil",
            "previous": previousRoute ?? "nil",
            "current": currentRouteDescription(),
        ])
        if reason == .oldDeviceUnavailable {
            onOldDeviceUnavailable?()
        }
    }

    private nonisolated static func name(for reason: AVAudioSession.RouteChangeReason) -> String {
        switch reason {
        case .unknown: return "unknown"
        case .newDeviceAvailable: return "new_device_available"
        case .oldDeviceUnavailable: return "old_device_unavailable"
        case .categoryChange: return "category_change"
        case .override: return "override"
        case .wakeFromSleep: return "wake_from_sleep"
        case .noSuitableRouteForCategory: return "no_suitable_route"
        case .routeConfigurationChange: return "route_configuration_change"
        @unknown default: return "unknown_\(reason.rawValue)"
        }
    }
}
