import Foundation
import ZIPFoundation
import UIKit

struct ProstoPatchReport: Sendable {
    let bundleIdentifier: String
    let tiktokVersion: String
    let outputURL: URL
    let outputBytes: Int64
}

enum ProstoPatchError: LocalizedError {
    case invalidArchive(String)
    case invalidDownloadedIPA(String)
    case unsafeArchivePath(String)
    case symbolicLink(String)
    case appBundleCount(Int)
    case missingValue(String)
    case wrongBundleIdentifier(String)
    case unsupportedVersion(String)
    case invalidManifest(String)
    case existingMod(String)
    case unsupportedMachO(String)
    case malformedMachO(String)
    case insufficientMachOSpace(required: Int, available: Int)
    case destinationExists(String)

    var errorDescription: String? {
        switch self {
        case .invalidArchive(let value): return "Некорректный ZIP/IPA: \(value)"
        case .invalidDownloadedIPA(let value): return "Скачанный файл не является корректным IPA: \(value)"
        case .unsafeArchivePath(let value): return "Небезопасный путь в архиве: \(value)"
        case .symbolicLink(let value): return "Символические ссылки не поддерживаются: \(value)"
        case .appBundleCount(let count): return "Ожидался один Payload/*.app, найдено: \(count)"
        case .missingValue(let value): return "В файле отсутствует обязательное значение: \(value)"
        case .wrongBundleIdentifier(let value): return "Это не официальный TikTok. Bundle ID: \(value)"
        case .unsupportedVersion(let value): return "Версия TikTok \(value) не указана в манифесте мода."
        case .invalidManifest(let value): return "Манифест мода некорректен: \(value)"
        case .existingMod(let value): return "В TikTok уже есть отдельный модуль: \(value). Нужен чистый IPA."
        case .unsupportedMachO(let value): return "Неподдерживаемый Mach-O: \(value)"
        case .malformedMachO(let value): return "Повреждённая структура Mach-O: \(value)"
        case .insufficientMachOSpace(let required, let available):
            return "Недостаточно свободного места в таблице Mach-O: нужно \(required), доступно \(available)."
        case .destinationExists(let value): return "Файл уже существует: \(value)"
        }
    }
}

enum ProstoIPAPatcher {
    private static let bundleID = "com.zhiliaoapp.musically"
    private static let machoMagic: UInt32 = 0xFEEDFACF
    private static let arm64CPU: UInt32 = 0x0100000C
    private static let lcSegment64: UInt32 = 0x19
    private static let lcLoadDylib: UInt32 = 0x0C
    private static let lcLoadWeakDylib: UInt32 = 0x80000018
    private static let headerSize = 32
    private static let dylibCommandSize = 24

    /// Rejects HTML/error pages and truncated or empty archives before enabling the Build button.
    static func validateDownloadedIPA(at url: URL) throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
        guard size >= 1_000_000 else {
            throw ProstoPatchError.invalidDownloadedIPA("размер \(size) байт, ожидается IPA размером не менее 1 МБ.")
        }

        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let header = Array(try handle.read(upToCount: 8) ?? Data())
        let signature = header.prefix(4).map { String(format: "%02X", $0) }.joined(separator: " ")
        guard header.count >= 4,
              header[0] == 0x50, header[1] == 0x4B,
              [UInt8(0x03), 0x05, 0x07].contains(header[2]) else {
            throw ProstoPatchError.invalidDownloadedIPA("нет ZIP-сигнатуры PK. Размер: \(size) байт; первые байты: \(signature.isEmpty ? "пусто" : signature). Вероятно, сервер отдал HTML-страницу или другой файл.")
        }

        guard let archive = Archive(url: url, accessMode: .read) else {
            throw ProstoPatchError.invalidDownloadedIPA("ZIPFoundation не смог открыть архив. Размер: \(size) байт; сигнатура: \(signature).")
        }
        var entries = 0
        var files = 0
        for entry in archive {
            entries += 1
            if entry.type != .directory { files += 1 }
        }
        guard entries > 0, files > 0 else {
            throw ProstoPatchError.invalidDownloadedIPA("ZIP открыт, но записей: \(entries), файлов: \(files). Размер: \(size) байт; сигнатура: \(signature).")
        }
    }

    static func patch(inputIPA: URL, modZIP: URL, outputIPA: URL, appDisplayName: String? = nil, outputBundleIdentifier: String? = nil, customIconData: Data? = nil) throws -> ProstoPatchReport {
        try validateDownloadedIPA(at: inputIPA)
        let fm = FileManager.default
        guard inputIPA.standardizedFileURL != outputIPA.standardizedFileURL,
              modZIP.standardizedFileURL != outputIPA.standardizedFileURL else {
            throw ProstoPatchError.invalidArchive("Выходной файл должен отличаться от исходных файлов.")
        }

        let work = fm.temporaryDirectory.appendingPathComponent("ProstoPatch-\(UUID().uuidString)", isDirectory: true)
        let inputRoot = work.appendingPathComponent("input", isDirectory: true)
        let modRoot = work.appendingPathComponent("mod", isDirectory: true)
        let outputRoot = work.appendingPathComponent("output", isDirectory: true)
        try fm.createDirectory(at: inputRoot, withIntermediateDirectories: true)
        try fm.createDirectory(at: modRoot, withIntermediateDirectories: true)
        try fm.createDirectory(at: outputRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }

        try extractArchive(at: inputIPA, to: inputRoot)
        try extractArchive(at: modZIP, to: modRoot)

        let appURLs = try fm.contentsOfDirectory(at: inputRoot.appendingPathComponent("Payload", isDirectory: true),
                                                 includingPropertiesForKeys: [.isDirectoryKey])
            .filter { $0.pathExtension == "app" }
        guard appURLs.count == 1, let appURL = appURLs.first else {
            throw ProstoPatchError.appBundleCount(appURLs.count)
        }

        let infoURL = appURL.appendingPathComponent("Info.plist")
        let infoData = try Data(contentsOf: infoURL)
        guard let info = try PropertyListSerialization.propertyList(from: infoData, format: nil) as? [String: Any] else {
            throw ProstoPatchError.invalidArchive("Info.plist не является словарём.")
        }
        guard let executable = info["CFBundleExecutable"] as? String, !executable.isEmpty else {
            throw ProstoPatchError.missingValue("CFBundleExecutable")
        }
        let actualBundle = info["CFBundleIdentifier"] as? String ?? ""
        guard actualBundle == bundleID else {
            throw ProstoPatchError.wrongBundleIdentifier(actualBundle)
        }
        let version = info["CFBundleShortVersionString"] as? String ?? ""
        guard !version.isEmpty else { throw ProstoPatchError.missingValue("CFBundleShortVersionString") }

        let manifestURL = modRoot.appendingPathComponent("mod.json")
        guard fm.fileExists(atPath: manifestURL.path) else {
            throw ProstoPatchError.invalidManifest("не найден mod.json")
        }
        let manifestData = try Data(contentsOf: manifestURL)
        guard let manifest = try JSONSerialization.jsonObject(with: manifestData) as? [String: Any] else {
            throw ProstoPatchError.invalidManifest("корень должен быть JSON-объектом")
        }
        try validateManifest(manifest)
        guard let supportedVersions = manifest["tiktok_versions"] as? [String], supportedVersions.contains(version) else {
            throw ProstoPatchError.unsupportedVersion(version)
        }
        guard let dylibRelative = manifest["dylib"] as? String else {
            throw ProstoPatchError.invalidManifest("не задан dylib")
        }
        let dylibURL = try safeURL(root: modRoot, relativePath: dylibRelative)
        guard fm.fileExists(atPath: dylibURL.path) else {
            throw ProstoPatchError.invalidManifest("не найден файл \(dylibRelative)")
        }

        let executableURL = appURL.appendingPathComponent(executable)
        var binary = [UInt8](try Data(contentsOf: executableURL, options: .mappedIfSafe))
        let modBytes = [UInt8](try Data(contentsOf: dylibURL, options: .mappedIfSafe))
        _ = try parseMachO(modBytes, label: "ProstoTok.dylib")

        let appFrameworks = appURL.appendingPathComponent("Frameworks", isDirectory: true)
        let linked = try linkedDylibs(binary)
        for name in linked where name.hasPrefix("@rpath/") && name.hasSuffix(".dylib") {
            let existing = appFrameworks.appendingPathComponent(URL(fileURLWithPath: name).lastPathComponent)
            if fm.fileExists(atPath: existing.path) {
                throw ProstoPatchError.existingMod(existing.lastPathComponent)
            }
        }

        let dylibName = URL(fileURLWithPath: dylibRelative).lastPathComponent
        let destinationDylib = appFrameworks.appendingPathComponent(dylibName)
        guard !fm.fileExists(atPath: destinationDylib.path) else {
            throw ProstoPatchError.destinationExists(destinationDylib.lastPathComponent)
        }
        let installName = "@executable_path/Frameworks/" + dylibName
        binary = try injectLoadCommand(binary, installName: installName)
        try fm.createDirectory(at: appFrameworks, withIntermediateDirectories: true)
        try Data(binary).write(to: executableURL, options: .atomic)
        try fm.copyItem(at: dylibURL, to: destinationDylib)

        if let frameworks = manifest["frameworks"] as? [String] {
            for framework in frameworks {
                let source = try safeURL(root: modRoot, relativePath: framework)
                var isDirectory: ObjCBool = false
                guard fm.fileExists(atPath: source.path, isDirectory: &isDirectory), isDirectory.boolValue else {
                    throw ProstoPatchError.invalidManifest("framework отсутствует: \(framework)")
                }
                let destination = appFrameworks.appendingPathComponent(URL(fileURLWithPath: framework).lastPathComponent)
                guard !fm.fileExists(atPath: destination.path) else {
                    throw ProstoPatchError.destinationExists(destination.lastPathComponent)
                }
                try fm.copyItem(at: source, to: destination)
            }
        }

        var changed = info
        if let appDisplayName, !appDisplayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let name = String(appDisplayName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
            changed["CFBundleDisplayName"] = name
            changed["CFBundleName"] = name
        }
        let requestedBundleID = outputBundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !requestedBundleID.isEmpty {
            let valid = requestedBundleID.range(of: "^[A-Za-z0-9-]+(\\.[A-Za-z0-9-]+)+$", options: .regularExpression) != nil
            guard valid else { throw ProstoPatchError.invalidManifest("Bundle ID должен быть в формате com.example.app") }
            changed["CFBundleIdentifier"] = requestedBundleID
        }
        if let customIconData {
            guard let sourceImage = UIImage(data: customIconData), sourceImage.size.width > 0, sourceImage.size.height > 0 else {
                throw ProstoPatchError.invalidManifest("не удалось прочитать выбранное изображение иконки")
            }
            let canvas = CGSize(width: 1024, height: 1024)
            let renderer = UIGraphicsImageRenderer(size: canvas)
            let iconImage = renderer.image { context in
                UIColor.black.setFill()
                context.fill(CGRect(origin: .zero, size: canvas))
                let sourceSize = sourceImage.size
                let scale = max(canvas.width / sourceSize.width, canvas.height / sourceSize.height)
                let drawSize = CGSize(width: sourceSize.width * scale, height: sourceSize.height * scale)
                let drawRect = CGRect(x: (canvas.width - drawSize.width) / 2,
                                      y: (canvas.height - drawSize.height) / 2,
                                      width: drawSize.width, height: drawSize.height)
                sourceImage.draw(in: drawRect)
            }
            guard let png = iconImage.pngData() else {
                throw ProstoPatchError.invalidManifest("не удалось преобразовать иконку в PNG")
            }
            let iconFileName = "ProstoTokCustomIcon.png"
            try png.write(to: appURL.appendingPathComponent(iconFileName), options: .atomic)
            changed["CFBundleIconFiles"] = ["ProstoTokCustomIcon"]
            changed["CFBundleIcons"] = [
                "CFBundlePrimaryIcon": [
                    "CFBundleIconFiles": ["ProstoTokCustomIcon"],
                    "UIPrerenderedIcon": true
                ]
            ]
            changed.removeValue(forKey: "CFBundleIconName")
        }
        if let additions = manifest["info_plist_additions"] as? [String: Any] {
            for (key, value) in additions {
                guard !["CFBundleIdentifier", "CFBundleExecutable", "CFBundlePackageType"].contains(key) else {
                    throw ProstoPatchError.invalidManifest("запрещено менять ключ Info.plist: " + key)
                }
                changed[key] = value
            }
        }
        if let schemes = manifest["url_schemes"] as? [String], !schemes.isEmpty {
            var urlTypes = changed["CFBundleURLTypes"] as? [[String: Any]] ?? []
            urlTypes.append(["CFBundleURLSchemes": schemes])
            changed["CFBundleURLTypes"] = urlTypes
        }
        if changed as NSDictionary != info as NSDictionary {
            let plist = try PropertyListSerialization.data(fromPropertyList: changed, format: .xml, options: 0)
            try plist.write(to: infoURL, options: .atomic)
        }

        let outputURL = outputRoot.appendingPathComponent("ProstoTok-unsigned.ipa")
        try createArchive(from: inputRoot, at: outputURL)
        let attributes = try fm.attributesOfItem(atPath: outputURL.path)
        let size = (attributes[.size] as? NSNumber)?.int64Value ?? 0
        try fm.createDirectory(at: outputIPA.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: outputIPA.path) { try fm.removeItem(at: outputIPA) }
        try fm.copyItem(at: outputURL, to: outputIPA)

        return ProstoPatchReport(bundleIdentifier: changed["CFBundleIdentifier"] as? String ?? actualBundle, tiktokVersion: version,
                                 outputURL: outputIPA, outputBytes: size)
    }

    private static func validateManifest(_ value: [String: Any]) throws {
        let allowed: Set<String> = ["schema_version", "bundle_id", "tiktok_versions", "dylib",
                                    "frameworks", "url_schemes", "info_plist_additions"]
        let unknown = Set(value.keys).subtracting(allowed)
        guard unknown.isEmpty else { throw ProstoPatchError.invalidManifest("неизвестные поля: \(unknown.sorted().joined(separator: ", "))") }
        guard (value["schema_version"] as? Int) == 1 else { throw ProstoPatchError.invalidManifest("schema_version должен быть 1") }
        guard (value["bundle_id"] as? String) == bundleID else { throw ProstoPatchError.invalidManifest("bundle_id должен быть \(bundleID)") }
        guard let versions = value["tiktok_versions"] as? [String], !versions.isEmpty else {
            throw ProstoPatchError.invalidManifest("tiktok_versions должен содержать точные версии")
        }
        guard let dylib = value["dylib"] as? String, dylib.hasSuffix(".dylib") else {
            throw ProstoPatchError.invalidManifest("dylib должен указывать на .dylib")
        }
        _ = try safeRelativePath(dylib)
        if let frameworks = value["frameworks"] as? [String] {
            for path in frameworks {
                guard path.hasSuffix(".framework") else { throw ProstoPatchError.invalidManifest("некорректный framework: \(path)") }
                _ = try safeRelativePath(path)
            }
        }
        if let schemes = value["url_schemes"] as? [String], schemes.contains(where: { $0.isEmpty }) {
            throw ProstoPatchError.invalidManifest("url_schemes содержит пустое значение")
        }
        if value["info_plist_additions"] != nil && !(value["info_plist_additions"] is [String: Any]) {
            throw ProstoPatchError.invalidManifest("info_plist_additions должен быть объектом")
        }
    }

    private static func safeRelativePath(_ path: String) throws -> String {
        guard !path.isEmpty, !path.hasPrefix("/"), !path.contains("\\"), !path.contains("\0") else {
            throw ProstoPatchError.unsafeArchivePath(path)
        }
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard !parts.isEmpty, parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            throw ProstoPatchError.unsafeArchivePath(path)
        }
        return parts.joined(separator: "/")
    }

    private static func safeURL(root: URL, relativePath: String) throws -> URL {
        let safe = try safeRelativePath(relativePath)

        // Canonicalize only the existing extraction root. Resolving symlinks on
        // a not-yet-created destination file is unreliable on iOS and can make
        // a harmless entry such as "mod.json" appear to escape the root.
        let canonicalRoot = root.standardizedFileURL.resolvingSymlinksInPath()
        // Build the relative path one validated component at a time.
        let result = safe.split(separator: "/").reduce(canonicalRoot) { partial, component in
            partial.appendingPathComponent(String(component), isDirectory: false)
        }.standardizedFileURL
        let rootComponents = canonicalRoot.pathComponents
        let resultComponents = result.pathComponents

        guard resultComponents.count > rootComponents.count,
              Array(resultComponents.prefix(rootComponents.count)) == rootComponents else {
            throw ProstoPatchError.unsafeArchivePath(relativePath)
        }
        return result
    }

    private static func extractArchive(at archiveURL: URL, to destination: URL) throws {
        guard let archive = Archive(url: archiveURL, accessMode: .read) else {
            throw ProstoPatchError.invalidArchive("\(archiveURL.lastPathComponent): не удалось открыть ZIP")
        }

        let fm = FileManager.default
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)

        var entryCount = 0
        var fileCount = 0

        // Extract entries individually so the patcher controls every destination
        // path. Directory ZIP entries conventionally end in "/", so remove only
        // that final delimiter before validating the relative path.
        for entry in archive {
            entryCount += 1
            let rawPath = entry.path
            let normalizedPath = entry.type == .directory && rawPath.hasSuffix("/")
                ? String(rawPath.dropLast())
                : rawPath
            let safePath = try safeRelativePath(normalizedPath)

            guard entry.type != .symlink else {
                throw ProstoPatchError.symbolicLink(safePath)
            }

            let target = try safeURL(root: destination, relativePath: safePath)
            if entry.type == .directory {
                try fm.createDirectory(at: target, withIntermediateDirectories: true)
            } else {
                try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                _ = try archive.extract(entry, to: target)
                fileCount += 1
            }
        }

        guard entryCount > 0, fileCount > 0 else {
            throw ProstoPatchError.invalidArchive(
                "\(archiveURL.lastPathComponent): записей ZIP: \(entryCount), извлечённых файлов: \(fileCount)"
            )
        }

        let extractedItems = try fm.contentsOfDirectory(atPath: destination.path)
        guard !extractedItems.isEmpty else {
            throw ProstoPatchError.invalidArchive(
                "\(archiveURL.lastPathComponent): после извлечения папка пуста (файлов: \(fileCount))"
            )
        }
    }

    private static func createArchive(from folder: URL, at output: URL) throws {
        guard let archive = Archive(url: output, accessMode: .create) else {
            throw ProstoPatchError.invalidArchive("не удалось создать выходной ZIP")
        }
        guard let enumerator = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey], options: [.skipsHiddenFiles]) else {
            throw ProstoPatchError.invalidArchive("не удалось прочитать временную папку")
        }
        for case let fileURL as URL in enumerator {
            let values = try fileURL.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey])
            let relative = String(fileURL.path.dropFirst(folder.path.count + 1))
            _ = try safeRelativePath(relative)
            if values.isDirectory == true {
                try archive.addEntry(with: relative.hasSuffix("/") ? relative : relative + "/", type: .directory, uncompressedSize: Int64(0), compressionMethod: .none) { _, _ in Data() }
            } else if values.isRegularFile == true {
                try archive.addEntry(with: relative, relativeTo: folder, compressionMethod: .deflate)
            }
        }
    }

    private static func read32(_ bytes: [UInt8], _ offset: Int) throws -> UInt32 {
        guard offset >= 0, offset + 4 <= bytes.count else { throw ProstoPatchError.malformedMachO("чтение за пределами файла") }
        return UInt32(bytes[offset]) | UInt32(bytes[offset + 1]) << 8 | UInt32(bytes[offset + 2]) << 16 | UInt32(bytes[offset + 3]) << 24
    }

    private static func read64(_ bytes: [UInt8], _ offset: Int) throws -> UInt64 {
        let low = UInt64(try read32(bytes, offset))
        let high = UInt64(try read32(bytes, offset + 4))
        return low | (high << 32)
    }

    private static func write32(_ bytes: inout [UInt8], _ offset: Int, _ value: UInt32) throws {
        guard offset >= 0, offset + 4 <= bytes.count else { throw ProstoPatchError.malformedMachO("запись за пределами файла") }
        for index in 0..<4 { bytes[offset + index] = UInt8((value >> (index * 8)) & 0xFF) }
    }

    private static func parseMachO(_ bytes: [UInt8], label: String) throws -> (count: UInt32, commandBytes: UInt32, end: Int) {
        guard bytes.count >= headerSize else { throw ProstoPatchError.unsupportedMachO("\(label): файл слишком мал") }
        guard try read32(bytes, 0) == machoMagic else { throw ProstoPatchError.unsupportedMachO("\(label): нужен thin little-endian 64-bit Mach-O") }
        guard try read32(bytes, 4) == arm64CPU else { throw ProstoPatchError.unsupportedMachO("\(label): нужен arm64") }
        let count = try read32(bytes, 16)
        let commandBytes = try read32(bytes, 20)
        let end = headerSize + Int(commandBytes)
        guard end <= bytes.count else { throw ProstoPatchError.malformedMachO("таблица команд выходит за границы файла") }
        return (count, commandBytes, end)
    }

    private static func linkedDylibs(_ bytes: [UInt8]) throws -> [String] {
        let parsed = try parseMachO(bytes, label: "TikTok executable")
        var offset = headerSize
        var names: [String] = []
        for _ in 0..<parsed.count {
            guard offset + 8 <= parsed.end else { throw ProstoPatchError.malformedMachO("неполная команда") }
            let command = try read32(bytes, offset)
            let size = Int(try read32(bytes, offset + 4))
            guard size >= 8, offset + size <= parsed.end else { throw ProstoPatchError.malformedMachO("неверный размер команды") }
            if (command == lcLoadDylib || command == lcLoadWeakDylib) && size >= dylibCommandSize {
                let nameOffset = Int(try read32(bytes, offset + 8))
                if nameOffset >= dylibCommandSize && nameOffset < size {
                    let slice = bytes[(offset + nameOffset)..<(offset + size)]
                    let nameBytes = slice.prefix { $0 != 0 }
                    if let name = String(bytes: nameBytes, encoding: .utf8) { names.append(name) }
                }
            }
            offset += size
        }
        return names
    }

    private static func injectLoadCommand(_ bytes: [UInt8], installName: String) throws -> [UInt8] {
        let parsed = try parseMachO(bytes, label: "TikTok executable")
        if try linkedDylibs(bytes).contains(installName) { return bytes }
        var offset = headerSize
        var firstFileOffset: UInt64?
        for _ in 0..<parsed.count {
            guard offset + 8 <= parsed.end else { throw ProstoPatchError.malformedMachO("неполная команда") }
            let command = try read32(bytes, offset)
            let size = Int(try read32(bytes, offset + 4))
            guard size >= 8, offset + size <= parsed.end else { throw ProstoPatchError.malformedMachO("неверный размер команды") }
            if command == lcSegment64 {
                guard size >= 72 else { throw ProstoPatchError.malformedMachO("неверный LC_SEGMENT_64") }
                let fileOffset = try read64(bytes, offset + 40)
                let fileSize = try read64(bytes, offset + 48)
                if fileOffset > 0 && fileSize > 0 {
                    firstFileOffset = min(firstFileOffset ?? fileOffset, fileOffset)
                }
            }
            offset += size
        }
        guard let firstFileOffset, firstFileOffset >= UInt64(parsed.end) else {
            throw ProstoPatchError.malformedMachO("не найден свободный участок перед сегментами")
        }
        let name = Array((installName + "\0").utf8)
        let commandSize = (dylibCommandSize + name.count + 7) & ~7
        let free = Int(firstFileOffset) - parsed.end
        guard free >= commandSize else {
            throw ProstoPatchError.insufficientMachOSpace(required: commandSize, available: free)
        }
        var output = bytes
        output.replaceSubrange(parsed.end..<(parsed.end + commandSize), with: [UInt8](repeating: 0, count: commandSize))
        try write32(&output, parsed.end, lcLoadDylib)
        try write32(&output, parsed.end + 4, UInt32(commandSize))
        try write32(&output, parsed.end + 8, UInt32(dylibCommandSize))
        output.replaceSubrange((parsed.end + dylibCommandSize)..<(parsed.end + dylibCommandSize + name.count), with: name)
        try write32(&output, 16, parsed.count + 1)
        try write32(&output, 20, parsed.commandBytes + UInt32(commandSize))
        return output
    }
}
