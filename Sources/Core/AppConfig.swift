import Foundation

/// Static configuration read from Info.plist. The codename itself lives in Config/Base.xcconfig
/// (APP_DISPLAY_NAME -> CFBundleDisplayName); code only ever reads it from the bundle.
enum AppConfig {

    /// User-visible name, e.g. "MusicProto".
    static var displayName: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            .flatMap { $0.isEmpty ? nil : $0 } ?? "Prototype"
    }

    /// A filesystem-safe slug of the display name, used for log/CSV file names.
    static var fileSlug: String {
        let allowed = displayName.lowercased().filter { $0.isLetter || $0.isNumber }
        return allowed.isEmpty ? "prototype" : allowed
    }

    static var appVersion: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(short)(\(build))"
    }

    static var bundleIdentifier: String? { Bundle.main.bundleIdentifier }

    /// The YouTube Data API key, or nil if it was not configured at build time.
    static var youTubeAPIKey: String? {
        normalizedAPIKey(Bundle.main.object(forInfoDictionaryKey: "YouTubeAPIKey") as? String)
    }

    /// Treats empty values, unexpanded build variables and the example placeholder as "missing".
    static func normalizedAPIKey(_ raw: String?) -> String? {
        guard var key = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty else { return nil }
        // Quotes copied into an xcconfig become part of the value; strip them defensively.
        if key.count >= 2, key.hasPrefix("\""), key.hasSuffix("\"") {
            key = String(key.dropFirst().dropLast())
        }
        if key.isEmpty || key.hasPrefix("$(") || key.contains("your-key-here") { return nil }
        return key
    }

    /// Region used by the coverage test (videos.list chart=mostPopular).
    static let coverageRegionCode = "US"
}
