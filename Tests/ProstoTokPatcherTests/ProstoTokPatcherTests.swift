import Foundation
import XCTest
import ZIPFoundation
@testable import ProstoTokPatcher

final class ProstoTokPatcherTests: XCTestCase {
    func testRejectsHTMLInsteadOfIPA() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("download.ipa")
        try Data("<html>Dropbox error</html>".utf8).write(to: file)
        XCTAssertThrowsError(try DownloadedIPAValidator.validate(at: file)) { error in
            XCTAssertTrue(error.localizedDescription.contains("не ZIP/IPA"))
        }
    }

    func testRejectsEmptyZip() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("empty.ipa")
        _ = try Archive(url: file, accessMode: .create)
        XCTAssertThrowsError(try DownloadedIPAValidator.validate(at: file)) { error in
            XCTAssertTrue(error.localizedDescription.contains("нет записей"))
        }
    }

    func testAcceptsArchiveContainingAppInfoPlist() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let root = folder.appendingPathComponent("root", isDirectory: true)
        let app = root.appendingPathComponent("Payload/TikTok.app", isDirectory: true)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        let info = try PropertyListSerialization.data(fromPropertyList: [
            "CFBundleIdentifier": "com.zhiliaoapp.musically",
            "CFBundleExecutable": "TikTok"
        ], format: .xml, options: 0)
        try info.write(to: app.appendingPathComponent("Info.plist"))
        let archiveURL = folder.appendingPathComponent("valid.ipa")
        try zipFolder(root, to: archiveURL)
        XCTAssertNoThrow(try DownloadedIPAValidator.validate(at: archiveURL))
    }

    func testEndToEndPatchCreatesUnsignedIPA() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let inputRoot = folder.appendingPathComponent("input", isDirectory: true)
        let app = inputRoot.appendingPathComponent("Payload/TikTok.app", isDirectory: true)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        let info: [String: Any] = [
            "CFBundleIdentifier": "com.zhiliaoapp.musically",
            "CFBundleExecutable": "TikTok",
            "CFBundleShortVersionString": "47.4.0"
        ]
        let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try plist.write(to: app.appendingPathComponent("Info.plist"))
        try syntheticMachO().write(to: app.appendingPathComponent("TikTok"))
        try Data("unchanged".utf8).write(to: app.appendingPathComponent("asset.bin"))

        let modRoot = folder.appendingPathComponent("mod", isDirectory: true)
        try FileManager.default.createDirectory(at: modRoot, withIntermediateDirectories: true)
        let manifest: [String: Any] = [
            "schema_version": 1,
            "bundle_id": "com.zhiliaoapp.musically",
            "tiktok_versions": ["47.4.0"],
            "dylib": "ProstoTok.dylib"
        ]
        let manifestData = try JSONSerialization.data(withJSONObject: manifest)
        try manifestData.write(to: modRoot.appendingPathComponent("mod.json"))
        try syntheticMachO().write(to: modRoot.appendingPathComponent("ProstoTok.dylib"))

        let ipa = folder.appendingPathComponent("input.ipa")
        let module = folder.appendingPathComponent("module.zip")
        let output = folder.appendingPathComponent("output.ipa")
        try zipFolder(inputRoot, to: ipa)
        try zipFolder(modRoot, to: module)

        let report = try ProstoIPAPatcher.patch(inputIPA: ipa, modZIP: module, outputIPA: output)
        XCTAssertEqual(report.tiktokVersion, "47.4.0")
        XCTAssertGreaterThan(report.outputBytes, 0)
        XCTAssertNoThrow(try DownloadedIPAValidator.validate(at: output))
    }

    private func temporaryFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func zipFolder(_ folder: URL, to archiveURL: URL) throws {
        let fileManager = FileManager.default
        let rootPath = folder.standardizedFileURL.path
        guard let archive = Archive(url: archiveURL, accessMode: .create),
              let enumerator = fileManager.enumerator(
                at: folder,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
              ) else {
            throw NSError(domain: "ProstoTokTests", code: 1)
        }

        for case let fileURL as URL in enumerator {
            let values = try fileURL.resourceValues(forKeys: [.isRegularFileKey])
            guard values.isRegularFile == true else { continue }

            let standardizedPath = fileURL.standardizedFileURL.path
            let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
            guard standardizedPath.hasPrefix(prefix) else {
                throw NSError(domain: "ProstoTokTests", code: 2,
                              userInfo: [NSFilePathErrorKey: standardizedPath])
            }
            let relativePath = String(standardizedPath.dropFirst(prefix.count))
            let data = try Data(contentsOf: fileURL)

            // Supply bytes directly. ZIPFoundation's fileURL overload can
            // resolve a different /var vs /private/var prefix on macOS runners.
            try archive.addEntry(
                with: relativePath,
                type: .file,
                uncompressedSize: Int64(data.count),
                compressionMethod: .deflate
            ) { position, size in
                let offset = Int(position)
                guard offset < data.count else { return Data() }
                let end = min(offset + size, data.count)
                return data.subdata(in: offset..<end)
            }
        }
    }

    private func syntheticMachO() -> Data {
        var bytes = [UInt8](repeating: 0, count: 1024)
        func put32(_ value: UInt32, at offset: Int, into bytes: inout [UInt8]) {
            for i in 0..<4 { bytes[offset + i] = UInt8((value >> (i * 8)) & 0xFF) }
        }
        func put64(_ value: UInt64, at offset: Int, into bytes: inout [UInt8]) {
            put32(UInt32(value & 0xFFFF_FFFF), at: offset, into: &bytes)
            put32(UInt32(value >> 32), at: offset + 4, into: &bytes)
        }
        put32(0xFEEDFACF, at: 0, into: &bytes)
        put32(0x0100000C, at: 4, into: &bytes)
        put32(2, at: 12, into: &bytes)
        put32(1, at: 16, into: &bytes)
        put32(72, at: 20, into: &bytes)
        put32(0x19, at: 32, into: &bytes)
        put32(72, at: 36, into: &bytes)
        put64(512, at: 72, into: &bytes)
        put64(512, at: 80, into: &bytes)
        return Data(bytes)
    }
}
