import Foundation

/// Mirror of the IFrame API player states (YT.PlayerState) so pure code and logs don't depend on
/// YouTubePlayerKit types. Raw values match the IFrame API.
enum PlayerPhase: Equatable, Sendable {
    case unstarted   // -1
    case ended       // 0
    case playing     // 1
    case paused      // 2
    case buffering   // 3
    case cued        // 5
    case unknown(Int)

    init(rawValue: Int) {
        switch rawValue {
        case -1: self = .unstarted
        case 0: self = .ended
        case 1: self = .playing
        case 2: self = .paused
        case 3: self = .buffering
        case 5: self = .cued
        default: self = .unknown(rawValue)
        }
    }

    var logName: String {
        switch self {
        case .unstarted: return "unstarted"
        case .ended: return "ended"
        case .playing: return "playing"
        case .paused: return "paused"
        case .buffering: return "buffering"
        case .cued: return "cued"
        case .unknown(let v): return "unknown_\(v)"
        }
    }
}

/// IFrame API `onError` codes. https://developers.google.com/youtube/iframe_api_reference#onError
enum IFrameErrorCode {
    static func name(for code: Int) -> String {
        switch code {
        case 2: return "invalid_parameter"
        case 5: return "html5_player_error"
        case 100: return "not_found_or_private"
        case 101, 150: return "embedding_not_allowed"
        case 153: return "missing_referer_or_client_identity"
        default: return "unknown"
        }
    }
}

/// Mirror of SwiftUI's ScenePhase for pure code and logs.
enum AppScenePhase: String, Sendable {
    case active, inactive, background, unknown

    var isForeground: Bool { self == .active }
}
