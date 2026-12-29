import Foundation
import CryptoKit

struct TikTokReleaseAsset: Sendable {
    let version: String
    let downloadURL: URL
    let fileName: String
    let expectedSHA256: String?
    let fileSize: Int64?

    func verifySHA256(at fileURL: URL) throws {
        if let fileSize {
            let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
            let actualSize = (attributes[.size] as? NSNumber)?.int64Value ?? -1
            guard actualSize == fileSize else {
                throw ReleaseCatalogError.fileSizeMismatch(expected: fileSize, actual: actualSize)
            }
        }
        guard let expectedSHA256 else { return }
        let actual = try Self.sha256(of: fileURL)
        guard actual.caseInsensitiveCompare(expectedSHA256) == .orderedSame else {
            throw ReleaseCatalogError.checksumMismatch(expected: expectedSHA256, actual: actual)
        }
    }

    private static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 4 * 1024 * 1024) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

enum ReleaseCatalogError: LocalizedError {
    case invalidURL
    case invalidResponse
    case noCompatibleAsset
    case missingChecksum(String)
    case fileSizeMismatch(expected: Int64, actual: Int64)
    case checksumMismatch(expected: String, actual: String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Укажи HTTPS-ссылку на каталог релизов или IPA."
        case .invalidResponse:
            return "Каталог релизов имеет неизвестный формат или сервер вернул ошибку."
        case .noCompatibleAsset:
            return "В каталоге нет опубликованного TikTok IPA с именем TikTok-<версия>.ipa."
        case .missingChecksum(let name):
            return "Для файла \(name) в каталоге не указан SHA-256. Загрузка отменена."
        case .fileSizeMismatch(let expected, let actual):
            return "Размер IPA не совпадает с каталогом. Ожидалось \(expected) байт, получено \(actual)."
        case .checksumMismatch(let expected, let actual):
            return "Проверка SHA-256 не пройдена. Ожидалось \(expected), получено \(actual). Файл удалён."
        }
    }
}

enum ReleaseCatalogClient {
    private struct Release: Decodable {
        let tagName: String?
        let name: String?
        let body: String?
        let publishedAt: String?
        let draft: Bool?
        let prerelease: Bool?
        let assets: [Asset]?

        enum CodingKeys: String, CodingKey {
            case name, body, assets, draft, prerelease
            case tagName = "tag_name"
            case publishedAt = "published_at"
        }
    }

    private struct Asset: Decodable {
        let name: String
        let browserDownloadURL: URL
        let digest: String?
        let size: Int64?

        var isSkyTokModPackage: Bool {
            let lower = name.lowercased()
            return lower.hasPrefix("skytok-mod") && lower.hasSuffix(".zip")
        }

        enum CodingKeys: String, CodingKey {
            case name, digest, size
            case browserDownloadURL = "browser_download_url"
        }
    }

    static func latestTikTokAsset(from feedURL: URL) async throws -> TikTokReleaseAsset {
        guard feedURL.scheme?.lowercased() == "https", feedURL.host != nil else {
            throw ReleaseCatalogError.invalidURL
        }

        var request = URLRequest(url: feedURL)
        request.timeoutInterval = 30
        request.setValue("application/vnd.github+json, application/json", forHTTPHeaderField: "Accept")
        request.setValue("ProstoInstaller-iOS", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw ReleaseCatalogError.invalidResponse
        }

        let releases: [Release]
        do {
            releases = try JSONDecoder().decode([Release].self, from: data)
        } catch {
            throw ReleaseCatalogError.invalidResponse
        }

        // Match SkyTok ReleaseFeed.fetch(): a release is selectable only when it
        // contains the mod ZIP as well as a TikTok IPA. This keeps the base IPA
        // paired with the corresponding published mod build.
        let eligible = releases
            .filter {
                $0.draft != true &&
                $0.prerelease != true &&
                ($0.assets ?? []).contains(where: \.isSkyTokModPackage)
            }
            .sorted {
                let left = ISO8601DateFormatter().date(from: $0.publishedAt ?? "") ?? .distantPast
                let right = ISO8601DateFormatter().date(from: $1.publishedAt ?? "") ?? .distantPast
                return left > right
            }

        for release in eligible {
            guard let asset = release.assets?.first(where: {
                let name = $0.name.lowercased()
                return name.hasPrefix("tiktok-") && name.hasSuffix(".ipa")
            }), asset.browserDownloadURL.scheme?.lowercased() == "https" else {
                continue
            }

            let version = asset.name
                .replacingOccurrences(of: "TikTok-", with: "", options: [.caseInsensitive])
                .replacingOccurrences(of: ".ipa", with: "", options: [.caseInsensitive])
            guard let digest = normalizedDigest(asset.digest)
                ?? checksumFromNotes(release.body, fileName: asset.name) else {
                throw ReleaseCatalogError.missingChecksum(asset.name)
            }

            return TikTokReleaseAsset(
                version: version.isEmpty ? (release.tagName ?? release.name ?? "unknown") : version,
                downloadURL: asset.browserDownloadURL,
                fileName: asset.name,
                expectedSHA256: digest,
                fileSize: asset.size
            )
        }

        throw ReleaseCatalogError.noCompatibleAsset
    }

    private static func normalizedDigest(_ value: String?) -> String? {
        guard let value else { return nil }
        let parts = value.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, parts[0].lowercased() == "sha256",
              parts[1].count == 64,
              parts[1].allSatisfy({ $0.isHexDigit }) else { return nil }
        return parts[1].lowercased()
    }

    private static func checksumFromNotes(_ body: String?, fileName: String) -> String? {
        guard let body else { return nil }
        let escapedName = NSRegularExpression.escapedPattern(for: fileName)
        let pattern = "(?im)^\\s*sha256\\s+\(escapedName)\\s*:\\s*([a-f0-9]{64})\\s*$"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: body, range: NSRange(body.startIndex..., in: body)),
              let range = Range(match.range(at: 1), in: body) else { return nil }
        return String(body[range]).lowercased()
    }
}
