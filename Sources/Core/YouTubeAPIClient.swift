import Foundation

enum YouTubeAPIError: Error, Sendable, CustomStringConvertible {
    case missingAPIKey
    case http(status: Int, reason: String?, message: String?)
    case decoding(String)
    case transport(String)

    var description: String {
        switch self {
        case .missingAPIKey:
            return "No YouTube API key configured."
        case let .http(status, reason, message):
            return "HTTP \(status)\(reason.map { " \($0)" } ?? "")\(message.map { ": \($0)" } ?? "")"
        case let .decoding(detail):
            return "Could not decode the API response: \(detail)"
        case let .transport(detail):
            return "Network error: \(detail)"
        }
    }

    /// Short machine-greppable token for the log.
    var logToken: String {
        switch self {
        case .missingAPIKey: return "missing_api_key"
        case let .http(status, reason, _): return "http_\(status)_\(reason ?? "unknown")"
        case .decoding: return "decoding"
        case .transport: return "transport"
        }
    }

    /// Log token for any error (non-API errors map to "other").
    static func logToken(for error: any Error) -> String {
        (error as? YouTubeAPIError)?.logToken ?? "other"
    }
}

/// Minimal YouTube Data API v3 client. Only official, documented endpoints:
/// `search.list` (100 quota units per call) and `videos.list` (1 unit per call).
struct YouTubeAPIClient: Sendable {

    static let baseURL = URL(string: "https://www.googleapis.com/youtube/v3/")!
    static let musicCategoryID = "10"

    let apiKey: String
    /// If the key is restricted to iOS apps in Google Cloud, requests must carry this header.
    let bundleIdentifier: String?
    let session: URLSession

    init(apiKey: String, bundleIdentifier: String?, session: URLSession = .shared) {
        self.apiKey = apiKey
        self.bundleIdentifier = bundleIdentifier
        self.session = session
    }

    // MARK: URL builders (pure; unit-tested)

    func searchURL(query: String, maxResults: Int = 20) -> URL {
        makeURL(endpoint: "search", items: [
            URLQueryItem(name: "part", value: "snippet"),
            URLQueryItem(name: "type", value: "video"),
            URLQueryItem(name: "videoCategoryId", value: Self.musicCategoryID),
            URLQueryItem(name: "maxResults", value: String(maxResults)),
            URLQueryItem(name: "q", value: query),
        ])
    }

    func videosURL(ids: [String]) -> URL {
        makeURL(endpoint: "videos", items: [
            URLQueryItem(name: "part", value: "snippet,contentDetails,status"),
            URLQueryItem(name: "id", value: ids.joined(separator: ",")),
            URLQueryItem(name: "maxResults", value: "50"),
        ])
    }

    func mostPopularURL(regionCode: String, pageToken: String?, maxResults: Int = 50) -> URL {
        var items = [
            URLQueryItem(name: "part", value: "snippet,contentDetails,status"),
            URLQueryItem(name: "chart", value: "mostPopular"),
            URLQueryItem(name: "videoCategoryId", value: Self.musicCategoryID),
            URLQueryItem(name: "regionCode", value: regionCode),
            URLQueryItem(name: "maxResults", value: String(maxResults)),
        ]
        if let pageToken {
            items.append(URLQueryItem(name: "pageToken", value: pageToken))
        }
        return makeURL(endpoint: "videos", items: items)
    }

    private func makeURL(endpoint: String, items: [URLQueryItem]) -> URL {
        var components = URLComponents(
            url: Self.baseURL.appendingPathComponent(endpoint),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = items + [URLQueryItem(name: "key", value: apiKey)]
        return components.url!
    }

    // MARK: Calls

    /// search.list (100 units). Returns raw items so the caller can merge them with videos.list.
    func search(query: String, maxResults: Int = 20) async throws(YouTubeAPIError) -> [YTSearchListResponse.Item] {
        let response: YTSearchListResponse = try await get(searchURL(query: query, maxResults: maxResults))
        return response.items
    }

    /// videos.list by id (1 unit per call, up to 50 ids).
    func videos(ids: [String]) async throws(YouTubeAPIError) -> [YTVideo] {
        guard !ids.isEmpty else { return [] }
        let response: YTVideoListResponse = try await get(videosURL(ids: Array(ids.prefix(50))))
        return response.items
    }

    /// videos.list chart=mostPopular in the Music category (1 unit per page).
    func mostPopularMusic(regionCode: String, pageToken: String?) async throws(YouTubeAPIError) -> YTVideoListResponse {
        try await get(mostPopularURL(regionCode: regionCode, pageToken: pageToken))
    }

    private func get<T: Decodable & Sendable>(_ url: URL) async throws(YouTubeAPIError) -> T {
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let bundleIdentifier {
            request.setValue(bundleIdentifier, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
        }
        let result: (Data, URLResponse)
        do {
            result = try await session.data(for: request)
        } catch {
            throw YouTubeAPIError.transport(redacted(error.localizedDescription))
        }
        let data = result.0
        let status = (result.1 as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let envelope = try? JSONDecoder().decode(YTErrorEnvelope.self, from: data)
            throw YouTubeAPIError.http(
                status: status,
                reason: envelope?.firstReason.map(redacted),
                message: envelope?.error.message.map(redacted)
            )
        }
        do {
            return try Self.decode(T.self, from: data)
        } catch {
            // `error` may be typed `any Error` here (FullTypedThrows is not enabled).
            throw ((error as? YouTubeAPIError) ?? .decoding(String(describing: error))).redacting(apiKey)
        }
    }

    /// Error text is shown in the UI and written to the event log, so it must never carry the key
    /// (or a request URL containing it).
    func redacted(_ text: String) -> String {
        Self.redact(text, apiKey: apiKey)
    }

    static func redact(_ text: String, apiKey: String) -> String {
        guard !apiKey.isEmpty else { return text }
        return text.replacingOccurrences(of: apiKey, with: "<redacted>")
    }
}

extension YouTubeAPIError {
    func redacting(_ apiKey: String) -> YouTubeAPIError {
        let redact = { (text: String) in YouTubeAPIClient.redact(text, apiKey: apiKey) }
        switch self {
        case .missingAPIKey: return self
        case let .http(status, reason, message): return .http(status: status, reason: reason.map(redact), message: message.map(redact))
        case let .decoding(detail): return .decoding(redact(detail))
        case let .transport(detail): return .transport(redact(detail))
        }
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws(YouTubeAPIError) -> T {
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw YouTubeAPIError.decoding(String(describing: error))
        }
    }
}
