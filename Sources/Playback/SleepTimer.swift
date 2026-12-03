import Foundation
import Observation

/// Sleep timer: pause after N minutes, at the end of the current track, or at the end of the queue.
@MainActor
@Observable
final class SleepTimer {

    enum Mode: Equatable, Sendable {
        case off
        case until(Date, minutes: Int)
        case endOfTrack
        case endOfQueue
    }

    static let presetMinutes = [15, 30, 45, 60]

    private(set) var mode: Mode = .off

    /// Called when a timed sleep fires (the player pauses).
    @ObservationIgnored var onFire: (@MainActor () -> Void)?
    @ObservationIgnored private var task: Task<Void, Never>?
    private let log: EventLog

    init(log: EventLog) {
        self.log = log
    }

    var isActive: Bool { mode != .off }

    func set(minutes: Int, now: Date = Date()) {
        let end = now.addingTimeInterval(TimeInterval(minutes * 60))
        mode = .until(end, minutes: minutes)
        log.log(.settings, "sleep_timer", ["mode": "minutes", "minutes": String(minutes)])
        task?.cancel()
        task = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Double(minutes * 60)))
            guard !Task.isCancelled else { return }
            self?.fire(reason: "minutes")
        }
    }

    func setEndOfTrack() {
        task?.cancel()
        mode = .endOfTrack
        log.log(.settings, "sleep_timer", ["mode": "end_of_track"])
    }

    func setEndOfQueue() {
        task?.cancel()
        mode = .endOfQueue
        log.log(.settings, "sleep_timer", ["mode": "end_of_queue"])
    }

    func cancel() {
        task?.cancel()
        guard mode != .off else { return }
        mode = .off
        log.log(.settings, "sleep_timer", ["mode": "off"])
    }

    /// Seconds left for a timed sleep, nil otherwise.
    func remaining(at now: Date) -> TimeInterval? {
        guard case .until(let end, _) = mode else { return nil }
        return max(0, end.timeIntervalSince(now))
    }

    /// The player calls this when a track ends. True means: stop here instead of advancing.
    func shouldStopAtTrackEnd() -> Bool {
        guard mode == .endOfTrack else { return false }
        mode = .off
        log.log(.settings, "sleep_timer_fired", ["mode": "end_of_track"])
        return true
    }

    /// The player calls this when the queue runs out.
    func queueDidEnd() {
        guard mode == .endOfQueue else { return }
        mode = .off
        log.log(.settings, "sleep_timer_fired", ["mode": "end_of_queue"])
    }

    private func fire(reason: String) {
        guard case .until = mode else { return }
        mode = .off
        log.log(.settings, "sleep_timer_fired", ["mode": reason])
        onFire?()
    }

    /// Compact label for buttons: "24m", "1:05", "Track", "Queue".
    static func compactLabel(mode: Mode, remaining: TimeInterval?) -> String? {
        switch mode {
        case .off:
            return nil
        case .until:
            let minutes = Int(((remaining ?? 0) / 60).rounded(.up))
            if minutes >= 60 { return String(format: "%d:%02d", minutes / 60, minutes % 60) }
            return "\(max(minutes, 1))m"
        case .endOfTrack:
            return "Track"
        case .endOfQueue:
            return "Queue"
        }
    }
}
