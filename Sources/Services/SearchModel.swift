import Foundation
import Observation

/// Search tab state. Queries run ONLY on submit (never per keystroke): search.list costs 100 quota
/// units and the default quota is 10,000/day (= 100 searches). Results are cached in memory per
/// normalized query for the session.
@MainActor
@Observable
final class SearchModel {

    var query = ""
    private(set) var results: [VideoItem] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var lastSubmittedQuery: String?
    /// search.list calls made this session (each = 100 units, + 1 unit for videos.list).
    private(set) var apiSearchesThisSession = 0

    let client: YouTubeAPIClient?
    private let log: EventLog
    @ObservationIgnored private var cache: [String: [VideoItem]] = [:]
    @ObservationIgnored private var searchTask: Task<Void, Never>?

    var hasAPIKey: Bool { client != nil }

    init(client: YouTubeAPIClient?, log: EventLog) {
        self.client = client
        self.log = log
    }

    static func cacheKey(for query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    func submit() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let client else {
            errorMessage = YouTubeAPIError.missingAPIKey.description
            return
        }
        let key = Self.cacheKey(for: trimmed)
        lastSubmittedQuery = trimmed
        if let cached = cache[key] {
            results = cached
            errorMessage = nil
            log.log(.search, "submit", ["query": trimmed, "cache": "hit", "results": String(cached.count), "quota_units": "0"])
            return
        }
        searchTask?.cancel()
        isLoading = true
        errorMessage = nil
        searchTask = Task { [weak self] in
            await self?.runSearch(trimmed, key: key, client: client)
        }
    }

    private func runSearch(_ query: String, key: String, client: YouTubeAPIClient) async {
        defer { isLoading = false }
        let items: [YTSearchListResponse.Item]
        do {
            items = try await client.search(query: query, maxResults: 20)
        } catch {
            // Note: `error` is `any Error` here unless the FullTypedThrows feature is on, so use
            // the helpers that accept `any Error`.
            errorMessage = String(describing: error)
            log.log(.search, "error", ["query": query, "call": "search.list", "error": YouTubeAPIError.logToken(for: error)])
            return
        }
        apiSearchesThisSession += 1
        guard !Task.isCancelled else { return }

        // One videos.list batch for duration + status.embeddable. If it fails, still show results
        // (embeddability unknown) rather than wasting the 100-unit search.
        let ids = items.compactMap { $0.id.videoId }
        var details: [YTVideo] = []
        var detailsError: String?
        do {
            details = try await client.videos(ids: ids)
        } catch {
            detailsError = YouTubeAPIError.logToken(for: error)
            log.log(.search, "error", ["query": query, "call": "videos.list", "error": YouTubeAPIError.logToken(for: error)])
        }
        guard !Task.isCancelled else { return }

        let merged = VideoItem.merge(searchItems: items, details: details)
        results = merged
        if detailsError == nil {
            cache[key] = merged
        } else {
            errorMessage = "Loaded results, but video details failed (\(detailsError ?? "?")); embeddability unknown."
        }
        let notEmbeddable = merged.filter { $0.embeddable == false }.count
        log.log(.search, "submit", [
            "query": query,
            "cache": "miss",
            "results": String(merged.count),
            "not_embeddable": String(notEmbeddable),
            "unknown_embeddable": String(merged.filter { $0.embeddable == nil }.count),
            "quota_units": detailsError == nil ? "101" : "100+",
            "session_searches": String(apiSearchesThisSession),
        ])
    }
}

#if DEBUG
extension SearchModel {
    /// CI screenshots only (`-demoResults`): shows hard-coded sample rows without calling the API.
    func showDemoResults(_ items: [VideoItem]) {
        searchTask?.cancel()
        isLoading = false
        errorMessage = nil
        query = "blender open movie"
        lastSubmittedQuery = query
        results = items
    }

    /// CI screenshots only (`-demoQuery`): puts `text` in the search field and submits it through
    /// the normal `submit()` path (real search.list + videos.list), then waits for it to finish.
    func submitDemoQuery(_ text: String) async {
        query = text
        submit()
        await searchTask?.value
    }
}
#endif
