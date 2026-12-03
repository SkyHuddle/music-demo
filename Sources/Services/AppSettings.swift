import Foundation
import Observation

/// User preferences shown in Settings > Appearance (persisted in UserDefaults).
@MainActor
@Observable
final class AppSettings {

    private static let tintKey = "tintNowPlayingFromArtwork"
    private static let reduceGlassKey = "reduceGlass"

    var tintNowPlayingFromArtwork: Bool {
        didSet { defaults.set(tintNowPlayingFromArtwork, forKey: Self.tintKey) }
    }

    var reduceGlass: Bool {
        didSet {
            guard !reduceGlassForcedByLaunchArgument else { return }
            defaults.set(reduceGlass, forKey: Self.reduceGlassKey)
        }
    }

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let reduceGlassForcedByLaunchArgument: Bool

    /// `forceReduceGlass` (DEBUG `-reduceTransparency`) turns it on for this launch without saving.
    init(defaults: UserDefaults = .standard, forceReduceGlass: Bool = false) {
        self.defaults = defaults
        self.reduceGlassForcedByLaunchArgument = forceReduceGlass
        self.tintNowPlayingFromArtwork = defaults.object(forKey: Self.tintKey) as? Bool ?? true
        self.reduceGlass = forceReduceGlass || (defaults.object(forKey: Self.reduceGlassKey) as? Bool ?? false)
    }
}
