import XCTest
@testable import ProstoTokCore
@testable import ProstoTokFeed

final class ProstoTokCoreTests: XCTestCase {
    func testDefaultFeedSettingsDoNotHideContent() {
        let settings = FeedFilterSettings()
        let entry = FeedEntry(id: "video-1", kind: .video)
        XCTAssertTrue(FeedFilter.includes(entry, settings: settings))
    }

    func testContentKindFilters() {
        let settings = FeedFilterSettings(hideAds: true, hideLive: true, hidePhotos: true, hideVideos: true)
        XCTAssertFalse(FeedFilter.includes(FeedEntry(id: "ad", kind: .advertisement), settings: settings))
        XCTAssertFalse(FeedFilter.includes(FeedEntry(id: "live", kind: .live), settings: settings))
        XCTAssertFalse(FeedFilter.includes(FeedEntry(id: "photo", kind: .photo), settings: settings))
        XCTAssertFalse(FeedFilter.includes(FeedEntry(id: "video", kind: .video), settings: settings))
    }

    func testOwnPostsAndStoriesArePreserved() {
        let settings = FeedFilterSettings(hideVideos: true, maximumAgeHours: 6)
        let oldDate = Date(timeIntervalSince1970: 1)
        let ownPost = FeedEntry(id: "mine", kind: .video, publishedAt: oldDate, isCurrentUserPost: true)
        let story = FeedEntry(id: "story", kind: .video, publishedAt: oldDate)
        XCTAssertTrue(FeedFilter.includes(ownPost, settings: settings))
        XCTAssertFalse(FeedFilter.includes(story, settings: settings))
    }

    func testAgeFilterUsesInjectedClock() {
        let now = Date(timeIntervalSince1970: 100_000)
        let recent = FeedEntry(id: "recent", kind: .video, publishedAt: now.addingTimeInterval(-3_600))
        let old = FeedEntry(id: "old", kind: .video, publishedAt: now.addingTimeInterval(-25 * 3_600))
        let settings = FeedFilterSettings(maximumAgeHours: 24)
        XCTAssertTrue(FeedFilter.includes(recent, settings: settings, now: now))
        XCTAssertFalse(FeedFilter.includes(old, settings: settings, now: now))
    }

    func testUnknownAndUndatedEntriesPassThrough() {
        let settings = FeedFilterSettings(maximumAgeHours: 6)
        XCTAssertTrue(FeedFilter.includes(FeedEntry(id: "unknown", kind: .unknown), settings: settings))
        XCTAssertTrue(FeedFilter.includes(FeedEntry(id: "undated", kind: .video), settings: settings))
    }

    func testFilterListsAreBounded() {
        let authors = Set((0..<60).map(String.init))
        let types = Set((0..<40).map(String.init))
        let settings = FeedFilterSettings(blockedAuthorIDs: authors, blockedCardTypes: types)
        XCTAssertEqual(settings.blockedAuthorIDs.count, 50)
        XCTAssertEqual(settings.blockedCardTypes.count, 32)
    }
}
