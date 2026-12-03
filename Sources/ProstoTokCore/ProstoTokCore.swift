import Foundation

/// User-visible Prosto Tok preferences shared by the app's feature modules.
public struct FeedFilterSettings: Codable, Equatable, Sendable {
    public var hideAds: Bool
    public var hideLive: Bool
    public var hidePhotos: Bool
    public var hideVideos: Bool
    public var blockedAuthorIDs: Set<String>
    public var blockedCardTypes: Set<String>
    /// 0 disables age filtering. Supported presets mirror Android: 6, 12, 24, 48, 72, 120, 168 hours.
    public var maximumAgeHours: Int

    public init(
        hideAds: Bool = false,
        hideLive: Bool = false,
        hidePhotos: Bool = false,
        hideVideos: Bool = false,
        blockedAuthorIDs: Set<String> = [],
        blockedCardTypes: Set<String> = [],
        maximumAgeHours: Int = 0
    ) {
        self.hideAds = hideAds
        self.hideLive = hideLive
        self.hidePhotos = hidePhotos
        self.hideVideos = hideVideos
        self.blockedAuthorIDs = Set(blockedAuthorIDs.prefix(50))
        self.blockedCardTypes = Set(blockedCardTypes.prefix(32))
        self.maximumAgeHours = [0, 6, 12, 24, 48, 72, 120, 168].contains(maximumAgeHours)
            ? maximumAgeHours : 0
    }
}

public enum ProstoTokCoreModule {}
