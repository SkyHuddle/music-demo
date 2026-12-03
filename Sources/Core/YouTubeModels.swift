import Foundation

// Codable models for the parts of the YouTube Data API v3 responses this app reads.
// Reference: https://developers.google.com/youtube/v3/docs/search/list
//            https://developers.google.com/youtube/v3/docs/videos/list
// Every field is optional unless the API guarantees it, so partial responses still decode.

struct YTSearchListResponse: Decodable, Sendable {
    let nextPageToken: String?
    let items: [Item]

    struct Item: Decodable, Sendable {
        let id: ResourceID
        let snippet: YTSnippet?
    }

    struct ResourceID: Decodable, Sendable {
        let kind: String?
        let videoId: String?
    }
}

struct YTVideoListResponse: Decodable, Sendable {
    let nextPageToken: String?
    let pageInfo: PageInfo?
    let items: [YTVideo]

    struct PageInfo: Decodable, Sendable {
        let totalResults: Int?
        let resultsPerPage: Int?
    }
}

struct YTVideo: Decodable, Sendable {
    let id: String
    let snippet: YTSnippet?
    let contentDetails: ContentDetails?
    let status: Status?

    struct ContentDetails: Decodable, Sendable {
        let duration: String?
        let regionRestriction: RegionRestriction?
    }

    struct RegionRestriction: Decodable, Sendable, Equatable {
        let allowed: [String]?
        let blocked: [String]?

        /// API semantics: if `allowed` is present, only those regions may view; if `blocked` is
        /// present, those regions may not. (Both absent = no restriction.)
        func isBlocked(in region: String) -> Bool {
            let r = region.uppercased()
            if let allowed, !allowed.map({ $0.uppercased() }).contains(r) { return true }
            if let blocked, blocked.map({ $0.uppercased() }).contains(r) { return true }
            return false
        }
    }

    struct Status: Decodable, Sendable {
        let embeddable: Bool?
        let privacyStatus: String?
        let uploadStatus: String?
    }
}

struct YTSnippet: Decodable, Sendable {
    let title: String?
    let channelTitle: String?
    let thumbnails: YTThumbnails?
    let liveBroadcastContent: String?
}

struct YTThumbnails: Decodable, Sendable {
    let `default`: YTThumbnail?
    let medium: YTThumbnail?
    let high: YTThumbnail?

    var best: YTThumbnail? { medium ?? high ?? `default` }
}

struct YTThumbnail: Decodable, Sendable {
    let url: String
    let width: Int?
    let height: Int?
}

/// Google API error envelope: {"error": {"code": 403, "message": "...", "errors": [{"reason": "quotaExceeded"}]}}
struct YTErrorEnvelope: Decodable, Sendable {
    let error: Body

    struct Body: Decodable, Sendable {
        let code: Int?
        let message: String?
        let errors: [Detail]?
    }

    struct Detail: Decodable, Sendable {
        let reason: String?
        let domain: String?
        let message: String?
    }

    var firstReason: String? { error.errors?.first?.reason }
}

// MARK: - App-level model

/// One playable item as the app sees it (merged from search.list + videos.list).
struct VideoItem: Identifiable, Hashable, Sendable {
    let id: String
    var title: String
    var channelTitle: String
    var thumbnailURL: URL?
    var durationSeconds: Int?
    /// `status.embeddable` from the Data API; nil if unknown (videos.list didn't return the item).
    var embeddable: Bool?
    var privacyStatus: String?
    var regionRestriction: YTVideo.RegionRestriction?
    /// Library-only metadata (never from the Data API): album name and a procedural cover seed
    /// for items without a thumbnail.
    var album: String?
    var coverSeed: String?

    var isKnownNotEmbeddable: Bool { embeddable == false }

    init(
        id: String,
        title: String,
        channelTitle: String,
        thumbnailURL: URL? = nil,
        durationSeconds: Int? = nil,
        embeddable: Bool? = nil,
        privacyStatus: String? = nil,
        regionRestriction: YTVideo.RegionRestriction? = nil,
        album: String? = nil,
        coverSeed: String? = nil
    ) {
        self.id = id
        self.title = title
        self.channelTitle = channelTitle
        self.thumbnailURL = thumbnailURL
        self.durationSeconds = durationSeconds
        self.embeddable = embeddable
        self.privacyStatus = privacyStatus
        self.regionRestriction = regionRestriction
        self.album = album
        self.coverSeed = coverSeed
    }

    init(video: YTVideo) {
        self.init(
            id: video.id,
            title: HTMLEntities.decode(video.snippet?.title ?? video.id),
            channelTitle: HTMLEntities.decode(video.snippet?.channelTitle ?? ""),
            thumbnailURL: video.snippet?.thumbnails?.best.flatMap { URL(string: $0.url) },
            durationSeconds: video.contentDetails?.duration.flatMap(ISO8601Duration.seconds(from:)),
            embeddable: video.status?.embeddable,
            privacyStatus: video.status?.privacyStatus,
            regionRestriction: video.contentDetails?.regionRestriction
        )
    }

    // Hashable/Equatable by id only: the same video is the same queue entry.
    static func == (lhs: VideoItem, rhs: VideoItem) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

extension YTVideo.RegionRestriction: Hashable {}

/// search.list returns HTML-escaped titles (e.g. `Guns N&#39; Roses`). videos.list does not, but
/// decoding is harmless there too.
enum HTMLEntities {
    static func decode(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = s
        let table: [(String, String)] = [
            ("&quot;", "\""), ("&#39;", "'"), ("&#039;", "'"), ("&apos;", "'"),
            ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&"), // &amp; last
        ]
        for (entity, replacement) in table {
            out = out.replacingOccurrences(of: entity, with: replacement)
        }
        return out
    }
}

extension VideoItem {
    /// Merges search.list results with the videos.list details, keeping search order. Items that
    /// videos.list did not return keep their search snippet and unknown (`nil`) embeddability.
    static func merge(searchItems: [YTSearchListResponse.Item], details: [YTVideo]) -> [VideoItem] {
        let byID = Dictionary(details.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return searchItems.compactMap { item -> VideoItem? in
            guard let id = item.id.videoId else { return nil }
            if let video = byID[id] {
                return VideoItem(video: video)
            }
            return VideoItem(
                id: id,
                title: HTMLEntities.decode(item.snippet?.title ?? id),
                channelTitle: HTMLEntities.decode(item.snippet?.channelTitle ?? ""),
                thumbnailURL: item.snippet?.thumbnails?.best.flatMap { URL(string: $0.url) }
            )
        }
    }
}
