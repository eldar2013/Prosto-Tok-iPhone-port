import Foundation
import ZIPFoundation

public enum DownloadedIPAValidator {
    public enum ValidationError: LocalizedError {
        case tooSmall(Int64)
        case notZip
        case unreadableArchive
        case emptyArchive
        case missingTikTokApp

        public var errorDescription: String? {
            switch self {
            case .tooSmall(let size):
                return "Скачанный файл слишком мал для IPA: \(size) байт."
            case .notZip:
                return "Сервер вернул не ZIP/IPA. Возможно, скачалась HTML-страница."
            case .unreadableArchive:
                return "Файл похож на ZIP, но архив не удалось открыть."
            case .emptyArchive:
                return "ZIP открылся, но в нём нет записей. Исходный файл сохранён для диагностики."
            case .missingTikTokApp:
                return "В архиве нет Payload/*.app/Info.plist. Это не похоже на IPA TikTok."
            }
        }
    }

    public static func validate(at url: URL) throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
        guard size >= 22 else { throw ValidationError.tooSmall(size) }

        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let signature = try handle.read(upToCount: 4) ?? Data()
        let validSignatures: Set<[UInt8]> = [
            [0x50, 0x4B, 0x03, 0x04],
            [0x50, 0x4B, 0x05, 0x06],
            [0x50, 0x4B, 0x07, 0x08]
        ]
        guard validSignatures.contains(Array(signature)) else { throw ValidationError.notZip }
        guard let archive = Archive(url: url, accessMode: .read) else {
            throw ValidationError.unreadableArchive
        }

        var count = 0
        var hasAppInfo = false
        for entry in archive {
            count += 1
            if entry.path.hasPrefix("Payload/"), entry.path.hasSuffix(".app/Info.plist") {
                hasAppInfo = true
            }
        }
        guard count > 0 else { throw ValidationError.emptyArchive }
        guard hasAppInfo else { throw ValidationError.missingTikTokApp }
    }
}
