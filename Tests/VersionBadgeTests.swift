import Testing
@testable import Prototype

@Suite("Version badges and ranking")
struct VersionBadgeTests {

    @Test func topicChannelIsOfficialAudio() {
        #expect(VersionBadge.badges(title: "Get Lucky", channel: "Daft Punk - Topic") == [.official])
    }

    @Test func vevoAndOfficialVideo() {
        #expect(VersionBadge.badges(title: "Halflight (Official Video)", channel: "Aurelia Dunn") == [.official, .video])
        #expect(VersionBadge.badges(title: "Song Name", channel: "ArtistVEVO") == [.official, .video])
        #expect(VersionBadge.badges(title: "Song Name (Official Audio)", channel: "ArtistVEVO") == [.official])
        #expect(VersionBadge.badges(title: "Song (Official Music Video)", channel: "Label") == [.official, .video])
    }

    @Test func liveIsAlsoVideoUnlessAudio() {
        #expect(VersionBadge.badges(title: "Halflight — Live at the Old Mill", channel: "Old Mill Sessions") == [.video, .live])
        #expect(VersionBadge.badges(title: "Song (Live)", channel: "Someone") == [.video, .live])
        #expect(VersionBadge.badges(title: "Song (Live) [Audio]", channel: "Someone") == [.live])
        #expect(VersionBadge.badges(title: "Live Forever", channel: "Oasis - Topic") == [.official])
    }

    @Test func coverAndSpedUpAreNeverOfficial() {
        #expect(VersionBadge.badges(title: "Halflight (Acoustic Cover)", channel: "Mira & the Lanterns") == [.cover])
        #expect(VersionBadge.badges(title: "Halflight (sped up)", channel: "nightdrive edits") == [.spedUp])
        #expect(VersionBadge.badges(title: "Song - Nightcore", channel: "nc") == [.spedUp])
        #expect(VersionBadge.badges(title: "Song (Official Video) cover", channel: "ArtistVEVO") == [.video, .cover])
    }

    @Test func wordBoundaryForCover() {
        // "Discover" / "covered" are not covers.
        #expect(VersionBadge.badges(title: "Discover Weekly Mix", channel: "x").isEmpty)
        #expect(VersionBadge.badges(title: "We got you covered", channel: "x").isEmpty)
    }

    @Test func plainUploadHasNoBadges() {
        #expect(VersionBadge.badges(title: "Aurelia Dunn – Halflight (Lyrics)", channel: "Lyric Harbour").isEmpty)
    }

    @Test func rankingIsStableOfficialFirst() {
        let items = ["live", "topic", "video", "cover", "official2", "lyrics"]
        let official: Set<String> = ["topic", "video", "official2"]
        let ranked = VersionBadge.rankOfficialFirst(items) { official.contains($0) ? [.official] : [] }
        #expect(ranked == ["topic", "video", "official2", "live", "cover", "lyrics"])
    }

    @Test func rankingRealItems() {
        let items = [
            VideoItem(id: "a", title: "Song — Live at X", channelTitle: "Sessions"),
            VideoItem(id: "b", title: "Song", channelTitle: "Artist - Topic"),
            VideoItem(id: "c", title: "Song (cover)", channelTitle: "Fan"),
            VideoItem(id: "d", title: "Song (Official Video)", channelTitle: "Artist"),
        ]
        let ranked = VersionBadge.rankOfficialFirst(items) { $0.versionBadges }
        #expect(ranked.map(\.id) == ["b", "d", "a", "c"])
    }

    @Test func displayArtistDropsTopicSuffix() {
        #expect(VideoItem(id: "a", title: "", channelTitle: "Aurelia Dunn - Topic").displayArtist == "Aurelia Dunn")
        #expect(VideoItem(id: "a", title: "", channelTitle: "Old Mill Sessions").displayArtist == "Old Mill Sessions")
    }

    @Test func unavailableReason() {
        #expect(VideoItem(id: "a", title: "", channelTitle: "", embeddable: false).unavailableReason != nil)
        #expect(VideoItem(id: "a", title: "", channelTitle: "", embeddable: true).unavailableReason == nil)
        #expect(VideoItem(id: "a", title: "", channelTitle: "", embeddable: nil).unavailableReason == nil)
    }
}
