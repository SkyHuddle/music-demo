import Foundation

/// Which kind of upload a search result is, guessed from its title and channel. Pure and
/// heuristic: the Data API has no field for "official audio" vs. "fan cover", so this only reads
/// the conventions labels and uploaders use ("- Topic" channels, VEVO, "(Official Video)", ...).
enum VersionBadge: String, CaseIterable, Sendable, Hashable {
    case official, video, live, cover, spedUp

    var label: String {
        switch self {
        case .official: return "Official"
        case .video: return "Video"
        case .live: return "Live"
        case .cover: return "Cover"
        case .spedUp: return "Sped-up"
        }
    }

    /// Badges in display order (Official, Video, Live, Cover, Sped-up).
    static func badges(title: String, channel: String) -> [VersionBadge] {
        let t = title.lowercased()
        let c = channel.lowercased().trimmingCharacters(in: .whitespaces)
        let words = Set(t.split { !$0.isLetter && !$0.isNumber }.map(String.init))

        let isSpedUp = ["sped up", "sped-up", "speed up", "speedup", "nightcore"].contains { t.contains($0) }
            || words.contains("nightcore")
        let isCover = words.contains("cover")
        let isLive = ["(live", "[live", "live at ", "live from ", "live in ", "- live", "– live", "— live",
                      "live session", "live performance", "live version"].contains { t.contains($0) }
            || t.hasSuffix(" live")
        let isTopic = c.hasSuffix("- topic")
        let isVevo = c.contains("vevo")
        let officialPhrase = ["official audio", "official video", "official music video", "official lyric video",
                              "official visualizer", "official visualiser", "(official)", "[official]",
                              "official mv", "official live"].contains { t.contains($0) }
        let isOfficial = (isTopic || isVevo || officialPhrase) && !isCover && !isSpedUp
        let isAudio = isTopic || words.contains("audio")
        let videoPhrase = ["official video", "music video", "(video)", "[video]", "official mv", "(mv)", "[mv]",
                           "m/v", "visualizer", "visualiser", "lyric video"].contains { t.contains($0) }
        let isVideo = !isTopic && (videoPhrase || (isLive && !isAudio) || (isVevo && !isAudio))

        var result: [VersionBadge] = []
        if isOfficial { result.append(.official) }
        if isVideo { result.append(.video) }
        if isLive { result.append(.live) }
        if isCover { result.append(.cover) }
        if isSpedUp { result.append(.spedUp) }
        return result
    }

    /// Stable re-ordering: everything badged Official first, then the rest, each group keeping its
    /// original (API relevance) order.
    static func rankOfficialFirst<T>(_ items: [T], badges: (T) -> [VersionBadge]) -> [T] {
        items.enumerated()
            .map { (offset: $0.offset, element: $0.element, official: badges($0.element).contains(.official)) }
            .sorted { lhs, rhs in
                if lhs.official != rhs.official { return lhs.official }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }
}

extension VideoItem {
    var versionBadges: [VersionBadge] {
        VersionBadge.badges(title: title, channel: channelTitle)
    }

    /// The channel as an artist name: YouTube's auto-generated "<Artist> - Topic" channels lose
    /// the suffix (the Official badge already says what it means).
    var displayArtist: String {
        let suffix = " - Topic"
        if channelTitle.hasSuffix(suffix) { return String(channelTitle.dropLast(suffix.count)) }
        return channelTitle
    }

    /// Why this item can't be played here, if the Data API told us. Nil when playable or unknown.
    var unavailableReason: String? {
        if isKnownNotEmbeddable { return "Can't play here · embedding is off" }
        if regionRestriction?.isBlocked(in: AppConfig.coverageRegionCode) == true {
            return "Not available in \(AppConfig.coverageRegionCode)"
        }
        return nil
    }
}
