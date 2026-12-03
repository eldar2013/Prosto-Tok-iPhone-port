import Foundation
import ProstoTokCore

public enum FeedContentKind: Equatable, Sendable {
    case advertisement
    case live
    case photo
    case video
    case story
    case unknown
}

public struct FeedEntry: Sendable {
    public let id: String
    public let authorID: String?
    public let cardType: String?
    public let kind: FeedContentKind
    public let publishedAt: Date?
    public let isCurrentUserPost: Bool

    public init(
        id: String,
        authorID: String? = nil,
        cardType: String? = nil,
        kind: FeedContentKind,
        publishedAt: Date? = nil,
        isCurrentUserPost: Bool = false
    ) {
        self.id = id
        self.authorID = authorID
        self.cardType = cardType
        self.kind = kind
        self.publishedAt = publishedAt
        self.isCurrentUserPost = isCurrentUserPost
    }
}

/// Pure feed filtering. Unknown entries and stories are intentionally preserved,
/// and the current user's own posts are never removed by author/card filters.
public enum FeedFilter {
    public static func includes(
        _ entry: FeedEntry,
        settings: FeedFilterSettings,
        now: Date = .now
    ) -> Bool {
        guard !entry.isCurrentUserPost else { return true }

        switch entry.kind {
        case .advertisement where settings.hideAds: return false
        case .live where settings.hideLive: return false
        case .photo where settings.hidePhotos: return false
        case .video where settings.hideVideos: return false
        default: break
        }

        if let authorID = entry.authorID, settings.blockedAuthorIDs.contains(authorID) {
            return false
        }
        if let cardType = entry.cardType, settings.blockedCardTypes.contains(cardType) {
            return false
        }

        if settings.maximumAgeHours > 0,
           let publishedAt = entry.publishedAt,
           entry.kind != .story {
            let age = now.timeIntervalSince(publishedAt)
            if age > Double(settings.maximumAgeHours) * 3_600 {
                return false
            }
        }
        return true
    }

    public static func filter(
        _ entries: [FeedEntry],
        settings: FeedFilterSettings,
        now: Date = .now
    ) -> [FeedEntry] {
        entries.filter { includes($0, settings: settings, now: now) }
    }
}

public enum ProstoTokFeedModule {}
