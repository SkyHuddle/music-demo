import Foundation
import Testing
@testable import Prototype

@Suite("YouTube Data API decoding")
struct YouTubeDecodingTests {

    // Trimmed from a real search.list response shape (type=video).
    static let searchJSON = """
    {
      "kind": "youtube#searchListResponse",
      "etag": "abc",
      "nextPageToken": "CBQQAA",
      "regionCode": "US",
      "pageInfo": { "totalResults": 1000000, "resultsPerPage": 2 },
      "items": [
        {
          "kind": "youtube#searchResult",
          "etag": "e1",
          "id": { "kind": "youtube#video", "videoId": "dQw4w9WgXcQ" },
          "snippet": {
            "publishedAt": "2009-10-25T06:57:33Z",
            "channelId": "UCuAXFkgsw1L7xaCfnd5JJOw",
            "title": "Rick Astley - Never Gonna Give You Up (Official Music Video)",
            "description": "...",
            "thumbnails": {
              "default": { "url": "https://i.ytimg.com/vi/dQw4w9WgXcQ/default.jpg", "width": 120, "height": 90 },
              "medium": { "url": "https://i.ytimg.com/vi/dQw4w9WgXcQ/mqdefault.jpg", "width": 320, "height": 180 }
            },
            "channelTitle": "Rick Astley",
            "liveBroadcastContent": "none"
          }
        },
        {
          "kind": "youtube#searchResult",
          "etag": "e2",
          "id": { "kind": "youtube#video", "videoId": "abcdefghijk" },
          "snippet": {
            "title": "Guns N&#39; Roses &amp; Friends",
            "channelTitle": "Some &quot;Channel&quot;"
          }
        }
      ]
    }
    """

    // Trimmed videos.list response with part=snippet,contentDetails,status.
    static let videosJSON = """
    {
      "kind": "youtube#videoListResponse",
      "etag": "xyz",
      "nextPageToken": "CDIQAA",
      "pageInfo": { "totalResults": 200, "resultsPerPage": 50 },
      "items": [
        {
          "kind": "youtube#video",
          "etag": "v1",
          "id": "dQw4w9WgXcQ",
          "snippet": {
            "title": "Rick Astley - Never Gonna Give You Up (Official Music Video)",
            "channelTitle": "Rick Astley",
            "categoryId": "10",
            "thumbnails": { "high": { "url": "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg" } }
          },
          "contentDetails": {
            "duration": "PT3M33S",
            "dimension": "2d",
            "definition": "hd",
            "caption": "false",
            "licensedContent": true,
            "regionRestriction": { "blocked": ["DE", "RU"] },
            "contentRating": {},
            "projection": "rectangular"
          },
          "status": {
            "uploadStatus": "processed",
            "privacyStatus": "public",
            "license": "youtube",
            "embeddable": true,
            "publicStatsViewable": true,
            "madeForKids": false
          }
        },
        {
          "kind": "youtube#video",
          "etag": "v2",
          "id": "zzzzzzzzzzz",
          "contentDetails": {
            "duration": "PT1H0M5S",
            "regionRestriction": { "allowed": ["JP"] }
          },
          "status": { "embeddable": false, "privacyStatus": "public" }
        }
      ]
    }
    """

    static let errorJSON = """
    {
      "error": {
        "code": 403,
        "message": "The request cannot be completed because you have exceeded your quota.",
        "errors": [
          { "message": "The request cannot be completed because you have exceeded your quota.", "domain": "youtube.quota", "reason": "quotaExceeded" }
        ]
      }
    }
    """

    @Test func decodesSearchList() throws {
        let response = try YouTubeAPIClient.decode(YTSearchListResponse.self, from: Data(Self.searchJSON.utf8))
        #expect(response.nextPageToken == "CBQQAA")
        #expect(response.items.count == 2)
        #expect(response.items[0].id.videoId == "dQw4w9WgXcQ")
        #expect(response.items[0].snippet?.thumbnails?.best?.url == "https://i.ytimg.com/vi/dQw4w9WgXcQ/mqdefault.jpg")
    }

    @Test func decodesVideosList() throws {
        let response = try YouTubeAPIClient.decode(YTVideoListResponse.self, from: Data(Self.videosJSON.utf8))
        #expect(response.items.count == 2)
        #expect(response.pageInfo?.totalResults == 200)

        let first = VideoItem(video: response.items[0])
        #expect(first.durationSeconds == 213)
        #expect(first.embeddable == true)
        #expect(first.privacyStatus == "public")
        #expect(first.regionRestriction?.isBlocked(in: "US") == false)
        #expect(first.regionRestriction?.isBlocked(in: "de") == true)

        let second = VideoItem(video: response.items[1])
        #expect(second.durationSeconds == 3_605)
        #expect(second.isKnownNotEmbeddable)
        #expect(second.title == "zzzzzzzzzzz") // no snippet: falls back to id
        #expect(second.regionRestriction?.isBlocked(in: "US") == true) // allow-list without US
    }

    @Test func mergeKeepsSearchOrderAndDecodesEntities() throws {
        let search = try YouTubeAPIClient.decode(YTSearchListResponse.self, from: Data(Self.searchJSON.utf8))
        let videos = try YouTubeAPIClient.decode(YTVideoListResponse.self, from: Data(Self.videosJSON.utf8))
        let merged = VideoItem.merge(searchItems: search.items, details: videos.items)
        #expect(merged.map(\.id) == ["dQw4w9WgXcQ", "abcdefghijk"])
        #expect(merged[0].embeddable == true)
        #expect(merged[1].embeddable == nil) // not returned by videos.list => unknown
        #expect(merged[1].title == "Guns N' Roses & Friends")
        #expect(merged[1].channelTitle == "Some \"Channel\"")
    }

    @Test func decodesErrorEnvelope() throws {
        let envelope = try YouTubeAPIClient.decode(YTErrorEnvelope.self, from: Data(Self.errorJSON.utf8))
        #expect(envelope.error.code == 403)
        #expect(envelope.firstReason == "quotaExceeded")
    }

    @Test func malformedJSONThrowsDecodingError() {
        #expect(throws: YouTubeAPIError.self) {
            _ = try YouTubeAPIClient.decode(YTVideoListResponse.self, from: Data("{\"items\": 3}".utf8))
        }
    }

    @Test func buildsSearchURLWithRequiredParameters() throws {
        let client = YouTubeAPIClient(apiKey: "KEY", bundleIdentifier: nil)
        let url = client.searchURL(query: "daft punk")
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        let dict = Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        #expect(url.path.hasSuffix("/youtube/v3/search"))
        #expect(dict["type"] == "video")
        #expect(dict["videoCategoryId"] == "10")
        #expect(dict["maxResults"] == "20")
        #expect(dict["q"] == "daft punk")
        #expect(dict["key"] == "KEY")
    }

    @Test func buildsMostPopularURL() throws {
        let client = YouTubeAPIClient(apiKey: "KEY", bundleIdentifier: nil)
        let url = client.mostPopularURL(regionCode: "US", pageToken: "TOKEN")
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        let dict = Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        #expect(url.path.hasSuffix("/youtube/v3/videos"))
        #expect(dict["chart"] == "mostPopular")
        #expect(dict["videoCategoryId"] == "10")
        #expect(dict["regionCode"] == "US")
        #expect(dict["maxResults"] == "50")
        #expect(dict["pageToken"] == "TOKEN")
        #expect(dict["part"] == "snippet,contentDetails,status")
    }

    @Test(arguments: [
        (nil as String?, nil as String?),
        ("", nil),
        ("   ", nil),
        ("$(YOUTUBE_API_KEY)", nil),
        ("AIzaSy-your-key-here", nil),
        ("\"AIzaReal\"", "AIzaReal"),
        (" AIzaReal ", "AIzaReal"),
    ])
    func apiKeyNormalization(raw: String?, expected: String?) {
        #expect(AppConfig.normalizedAPIKey(raw) == expected)
    }

    @Test func errorTextNeverCarriesTheAPIKey() {
        let key = "AIzaTestKey123"
        let url = YouTubeAPIClient(apiKey: key, bundleIdentifier: nil).searchURL(query: "x").absoluteString
        let redacted = YouTubeAPIClient.redact("failed: \(url)", apiKey: key)
        #expect(!redacted.contains(key))
        #expect(redacted.contains("key=<redacted>"))
        let error = YouTubeAPIError.transport("bad \(url)").redacting(key)
        #expect(!error.description.contains(key))
        let http = YouTubeAPIError.http(status: 400, reason: key, message: "x \(key)").redacting(key)
        #expect(!http.description.contains(key))
        #expect(YouTubeAPIClient.redact("text", apiKey: "") == "text")
    }
}
