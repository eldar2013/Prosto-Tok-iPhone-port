import SwiftUI
import UniformTypeIdentifiers
import PhotosUI
import UIKit
import ZIPFoundation

@main
struct ProstoInstallerApp: App {
    var body: some Scene {
        WindowGroup {
            InstallerHomeView().preferredColorScheme(.dark)
        }
    }
}

private struct InstallerHomeView: View {
    @AppStorage("prostotok.tiktokDownloadURL") private var downloadURLString = "https://skytok.site/releases.json"
    @AppStorage("prostotok.dropboxDownloadURL") private var dropboxURLString = "https://www.dropbox.com/scl/fi/0gk80nna0rd7s8xfz1lqp/TikTok.ipa?rlkey=918xh49ueenoliub0ldv6cu39&st=e82m48k2&dl=1"
    @AppStorage("prostotok.downloadSource") private var downloadSource = "dropbox"
    private let legacyDropboxURL = "https://www.dropbox.com/scl/fi/xzu3sqw8p1mzvgwep4wtu/TikTok.ipa?rlkey=6ccd382vt7ohxu2t9gp6r54lu&dl=1"
    @State private var downloadedIPA: URL?
    @AppStorage("prostotok.downloadedIPAPath") private var downloadedIPAPath = ""
    @AppStorage("prostotok.patchedIPAPath") private var patchedIPAPath = ""
    @State private var isDownloading = false
    @State private var downloadProgress = 0.0
    @State private var downloadMessage: String?
    @State private var isPatching = false
    @State private var patchProgress = false
    @State private var patchedIPA: URL?
    @State private var showExporter = false
    @State private var exportDocument: IPAExportDocument?
    @State private var showSettings = false
    @State private var showBuildOptions = false
    @State private var buildName = "ProstoTok"
    @State private var buildBundleID = "com.zhiliaoapp.musically"
    @AppStorage("prostotok.outputAppName") private var outputAppName = "ProstoTok"
    @AppStorage("prostotok.outputBundleID") private var outputBundleID = "com.zhiliaoapp.musically"
    @State private var customIconItem: PhotosPickerItem?
    @State private var customIconData: Data?
    @State private var useCustomIcon = false
    @State private var downloader: TikTokDownloadDelegate?
    @State private var releaseAssetDescription: String?

    private var activeDownloadURLString: String {
        downloadSource == "dropbox" ? dropboxURLString : downloadURLString
    }

    private var validDownloadURL: URL? {
        guard var components = URLComponents(string: activeDownloadURLString.trimmingCharacters(in: .whitespacesAndNewlines)),
              components.scheme?.lowercased() == "https",
              components.host != nil else { return nil }
        if downloadSource == "dropbox" {
            var items = components.queryItems ?? []
            if let index = items.firstIndex(where: { $0.name == "dl" }) {
                items[index].value = "1"
            } else {
                items.append(URLQueryItem(name: "dl", value: "1"))
            }
            components.queryItems = items
        }
        return components.url
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    header
                    HStack {
                        Spacer()
                        Button { showSettings = true } label: {
                            Label("Настройки и авторство", systemImage: "gearshape")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(ProstoPalette.yellow)
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Label("ШАГ 1 · КАТАЛОГ И ЗАГРУЗКА TIKTOK", systemImage: "arrow.down.circle.fill")
                            .font(.headline)
                            .foregroundStyle(ProstoPalette.yellow)
                        Button(action: downloadTikTok) {
                            HStack {
                                if isDownloading { ProgressView().tint(.black) }
                                else { Image(systemName: "arrow.down.to.line") }
                                Text(isDownloading ? "Загрузка TikTok…" : "Скачать TikTok")
                            }
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(ProstoPalette.yellow)
                        .foregroundStyle(.black)
                        .disabled(validDownloadURL == nil || isDownloading || isPatching)
                        if isDownloading {
                            ProgressView(value: downloadProgress)
                                .tint(ProstoPalette.yellow)
                            HStack {
                                Text("Загрузка IPA")
                                Spacer()
                                Text("\(Int(downloadProgress * 100))%")
                                    .monospacedDigit()
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        }
                        if downloader != nil {
                            Button("Отменить загрузку", action: cancelDownload)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.red)
                        }
                        if let releaseAssetDescription {
                            Text(releaseAssetDescription)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                        if let downloadedIPA {
                            Label("TikTok загружен: \(downloadedIPA.lastPathComponent)", systemImage: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(ProstoPalette.yellow)
                                .lineLimit(2)
                        }
                    }
                    .padding(16)
                    .background(ProstoPalette.panel, in: RoundedRectangle(cornerRadius: 18))

                    VStack(alignment: .leading, spacing: 12) {
                        Label("ШАГ 2 · СБОРКА PROSTO TOK", systemImage: "hammer.fill")
                            .font(.headline)
                            .foregroundStyle(ProstoPalette.yellow)
                        Text("Модуль Prosto Tok уже встроен в установщик. Выбирать ZIP отдельно не нужно.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button(action: startPatching) {
                            HStack {
                                if isPatching { ProgressView().tint(.black) }
                                else { Image(systemName: "wrench.and.screwdriver.fill") }
                                Text(isPatching ? "Собираем Prosto Tok…" : "Собрать Prosto Tok")
                            }
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(ProstoPalette.yellow)
                        .foregroundStyle(.black)
                        .disabled(downloadedIPA == nil || isPatching || isDownloading)
                        .opacity(downloadedIPA == nil ? 0.45 : 1)
                        if isPatching {
                            ProgressView()
                                .tint(ProstoPalette.yellow)
                            Text("Проверка IPA, совместимости и внедрение встроенного модуля…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(16)
                    .background(ProstoPalette.panel, in: RoundedRectangle(cornerRadius: 18))

                    if let patchedIPA {
                        VStack(alignment: .leading, spacing: 12) {
                            Label("ШАГ 3 · ГОТОВО", systemImage: "checkmark.seal.fill")
                                .font(.headline)
                                .foregroundStyle(ProstoPalette.yellow)
                            Text("Prosto Tok собран. Сохрани неподписанный IPA в приложение «Файлы», затем подпиши его своим способом.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Button {
                                do {
                                    exportDocument = try IPAExportDocument(url: patchedIPA)
                                    showExporter = true
                                } catch {
                                    downloadMessage = "Не удалось подготовить файл: \(error.localizedDescription)"
                                }
                            } label: {
                                Label("Сохранить IPA в Файлы", systemImage: "folder")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 16)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(ProstoPalette.yellow)
                            .foregroundStyle(.black)
                        }
                        .padding(16)
                        .background(ProstoPalette.panel, in: RoundedRectangle(cornerRadius: 18))
                    }

                    if let downloadMessage {
                        Text(downloadMessage)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }

                    Text("Prosto Installer · iOS")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .padding(20)
            }
            .background(ProstoPalette.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onAppear(perform: restoreSavedFiles)
            .sheet(isPresented: $showSettings) { InstallerSettingsView() }
            .sheet(isPresented: $showBuildOptions) { buildOptionsSheet }
            .fileExporter(
                isPresented: $showExporter,
                document: exportDocument,
                contentType: .data,
                defaultFilename: "ProstoTok-unsigned.ipa"
            ) { result in
                switch result {
                case .success(let url):
                    downloadMessage = "Сохранено: \(url.lastPathComponent)"
                case .failure(let error):
                    downloadMessage = "Ошибка сохранения: \(error.localizedDescription)"
                }
            }
        }
    }

    private var header: some View {
        VStack(spacing: 12) {
            Image(systemName: "arrow.down.to.line")
                .font(.system(size: 44, weight: .black))
                .foregroundStyle(ProstoPalette.yellow)
                .frame(width: 108, height: 108)
                .background(ProstoPalette.panel, in: RoundedRectangle(cornerRadius: 28))
            Text("PROSTO INSTALLER")
                .font(.system(size: 25, weight: .black, design: .rounded))
                .tracking(1)
                .foregroundStyle(.white)
            Text("Скачать · собрать · сохранить")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 24)
    }

    private func restoreSavedFiles() {
        // Migrate old builds and retain the newly supplied Dropbox IPA as the default source.
        if downloadURLString == legacyDropboxURL {
            downloadURLString = "https://skytok.site/releases.json"
        }
        if dropboxURLString.isEmpty {
            dropboxURLString = "https://www.dropbox.com/scl/fi/0gk80nna0rd7s8xfz1lqp/TikTok.ipa?rlkey=918xh49ueenoliub0ldv6cu39&st=e82m48k2&dl=1"
        }
        let fm = FileManager.default
        if !downloadedIPAPath.isEmpty, fm.fileExists(atPath: downloadedIPAPath) {
            downloadedIPA = URL(fileURLWithPath: downloadedIPAPath)
            downloadProgress = 1
        } else {
            downloadedIPA = nil
            downloadedIPAPath = ""
        }
        if !patchedIPAPath.isEmpty, fm.fileExists(atPath: patchedIPAPath) {
            patchedIPA = URL(fileURLWithPath: patchedIPAPath)
        } else {
            patchedIPA = nil
            patchedIPAPath = ""
        }
        if downloadedIPA != nil && patchedIPA != nil {
            downloadMessage = "TikTok загружен, Prosto Tok собран. Можно сохранить готовый IPA."
        } else if downloadedIPA != nil {
            downloadMessage = "Ранее загруженный TikTok найден. Повторная загрузка не требуется."
        }
    }

    private func persistentDirectory(_ name: String) throws -> URL {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let directory = base.appendingPathComponent("ProstoInstaller", isDirectory: true).appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func bundledModuleURL() -> URL? {
        let filename = "ProstoTok-mod-bootstrap.zip"
        if let direct = Bundle.main.url(forResource: "ProstoTok-mod-bootstrap", withExtension: "zip") { return direct }
        guard let root = Bundle.main.resourceURL else { return nil }
        let candidates = [root.appendingPathComponent(filename), root.appendingPathComponent("build").appendingPathComponent(filename)]
        if let found = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }) { return found }
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return nil }
        for case let url as URL in enumerator where url.lastPathComponent == filename { return url }
        return nil
    }

    private func downloadTikTok() {
        guard let sourceURL = validDownloadURL, !isDownloading else { return }
        if !patchedIPAPath.isEmpty {
            try? FileManager.default.removeItem(atPath: patchedIPAPath)
        }
        patchedIPA = nil
        patchedIPAPath = ""
        downloadedIPA = nil
        downloadedIPAPath = ""
        releaseAssetDescription = nil
        downloadProgress = 0
        downloadMessage = "Проверка каталога релизов…"
        isDownloading = true

        Task { @MainActor in
            do {
                let asset: TikTokReleaseAsset
                if sourceURL.pathExtension.lowercased() == "ipa" {
                    // A direct HTTPS IPA link remains supported for private/manual sources.
                    asset = TikTokReleaseAsset(
                        version: "прямая ссылка",
                        downloadURL: sourceURL,
                        fileName: sourceURL.lastPathComponent,
                        expectedSHA256: nil,
                        fileSize: nil
                    )
                } else {
                    asset = try await ReleaseCatalogClient.latestTikTokAsset(from: sourceURL)
                }

                let sizeText = asset.fileSize.map {
                    String(format: "%.1f МБ", Double($0) / 1_000_000)
                } ?? "размер уточняется"
                releaseAssetDescription = "Найдена версия TikTok \(asset.version) · \(asset.fileName) · \(sizeText)"
                downloadMessage = asset.expectedSHA256 == nil
                    ? "Каталог найден. Для прямой ссылки контрольная сумма не предоставлена."
                    : "Каталог найден. После загрузки будет проверен SHA-256."

                let destination = try persistentDirectory("Downloads").appendingPathComponent("TikTok.ipa")
                try? FileManager.default.removeItem(at: destination)

                let delegate = TikTokDownloadDelegate(destinationURL: destination)
                downloader = delegate
                delegate.onProgress = { fraction in
                    Task { @MainActor in self.downloadProgress = fraction }
                }
                delegate.onCompletion = { result in
                    switch result {
                    case .success(let fileURL):
                        Task {
                            do {
                                try await Task.detached(priority: .utility) {
                                    try asset.verifySHA256(at: fileURL)
                                }.value
                                await MainActor.run {
                                    self.downloadedIPA = fileURL
                                    self.downloadedIPAPath = fileURL.path
                                    self.downloadProgress = 1
                                    self.downloadMessage = asset.expectedSHA256 == nil
                                        ? "Загрузка завершена. Источник не предоставил SHA-256."
                                        : "Загрузка завершена, SHA-256 совпадает. Файл сохранён на устройстве."
                                    self.isDownloading = false
                                    self.downloader = nil
                                }
                            } catch {
                                try? FileManager.default.removeItem(at: fileURL)
                                await MainActor.run {
                                    self.downloadMessage = error.localizedDescription
                                    self.downloadedIPA = nil
                                    self.downloadedIPAPath = ""
                                    self.isDownloading = false
                                    self.downloader = nil
                                }
                            }
                        }
                    case .failure(let error):
                        Task { @MainActor in
                            self.downloadMessage = "Не удалось скачать TikTok: \(error.localizedDescription)"
                            self.isDownloading = false
                            self.downloader = nil
                        }
                    }
                }
                delegate.start(url: asset.downloadURL)
            } catch {
                downloadMessage = "Не удалось получить релиз: \(error.localizedDescription)"
                isDownloading = false
                downloader = nil
            }
        }
    }

    private func cancelDownload() {
        downloader?.cancel()
        downloader = nil
        isDownloading = false
        downloadMessage = "Загрузка отменена."
    }

    private func startPatching() {
        guard downloadedIPA != nil, !isPatching else { return }
        buildName = outputAppName
        buildBundleID = outputBundleID
        customIconItem = nil
        customIconData = nil
        useCustomIcon = false
        showBuildOptions = true
    }

    private var buildOptionsSheet: some View {
        NavigationStack {
            Form {
                Section("Иконка приложения") {
                    Button {
                        useCustomIcon = false
                        customIconItem = nil
                        customIconData = nil
                    } label: {
                        Label("Оригинальная иконка Prosto Tok", systemImage: useCustomIcon ? "circle" : "largecircle.fill.circle")
                    }
                    PhotosPicker(selection: $customIconItem, matching: .images) {
                        Label("Выбрать свою иконку из галереи", systemImage: useCustomIcon ? "largecircle.fill.circle" : "circle")
                    }
                    if useCustomIcon, let customIconData, let image = UIImage(data: customIconData) {
                        Image(uiImage: image).resizable().scaledToFit().frame(width: 88, height: 88).clipShape(RoundedRectangle(cornerRadius: 16))
                    } else if let url = Bundle.main.url(forResource: "ProstoTok-Mod-Icon", withExtension: "png"),
                              let data = try? Data(contentsOf: url), let image = UIImage(data: data) {
                        Image(uiImage: image).resizable().scaledToFit().frame(width: 88, height: 88).clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    Text("По умолчанию используется встроенная иконка Prosto Tok. Можно заменить её фотографией.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Название приложения") {
                    TextField("Название", text: $buildName).textInputAutocapitalization(.never)
                }
                Section("Bundle ID") {
                    TextField("Bundle ID", text: $buildBundleID).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Вернуть оригинальный Bundle ID TikTok") { buildBundleID = "com.zhiliaoapp.musically" }
                    Text("Изменение Bundle ID влияет на подпись и может нарушить работу связанных сервисов.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Параметры сборки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { showBuildOptions = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Собрать") {
                        outputAppName = buildName
                        outputBundleID = buildBundleID
                        showBuildOptions = false
                        performBuild()
                    }
                    .disabled(buildName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .tint(ProstoPalette.yellow)
                }
            }
            .onChange(of: customIconItem) { _, item in
                guard let item else { return }
                Task {
                    let data = try? await item.loadTransferable(type: Data.self)
                    customIconData = data
                    useCustomIcon = data != nil
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func performBuild() {
        guard let downloadedIPA, !isPatching else { return }
        guard let moduleZIP = bundledModuleURL() else {
            downloadMessage = "Встроенный модуль не найден в приложении. Сборка установщика настроена неправильно."
            return
        }
        isPatching = true
        patchedIPA = nil
        patchedIPAPath = ""
        downloadMessage = "Проверка TikTok и встроенного модуля…"
        let output: URL
        do {
            output = try persistentDirectory("Builds").appendingPathComponent("ProstoTok-unsigned.ipa")
        } catch {
            isPatching = false
            downloadMessage = "Не удалось подготовить папку для готовой сборки: \(error.localizedDescription)"
            return
        }
        let buildAppName = outputAppName
        let buildBundleID = outputBundleID
        // Snapshot all SwiftUI state on the main actor before entering the detached worker.
        let shouldUseCustomIcon = useCustomIcon
        let chosenCustomIconData = customIconData
        let bundledIconData = Bundle.main.url(forResource: "ProstoTok-Mod-Icon", withExtension: "png")
            .flatMap { try? Data(contentsOf: $0) }
        let selectedIconData = shouldUseCustomIcon ? chosenCustomIconData : bundledIconData
        let inputIPA = downloadedIPA
        Task {
            do {
                let report = try await Task.detached(priority: .userInitiated) { [inputIPA, moduleZIP, output, buildAppName, buildBundleID, selectedIconData] in
                    try ProstoIPAPatcher.patch(inputIPA: inputIPA, modZIP: moduleZIP, outputIPA: output, appDisplayName: buildAppName, outputBundleIdentifier: buildBundleID, customIconData: selectedIconData)
                }.value
                patchedIPA = report.outputURL
                patchedIPAPath = report.outputURL.path
                downloadMessage = "Сборка завершена и сохранена на устройстве. TikTok \(report.tiktokVersion), файл \(String(format: "%.1f", Double(report.outputBytes) / 1_000_000)) МБ."
            } catch {
                downloadMessage = error.localizedDescription
            }
            isPatching = false
        }
    }
}

private final class TikTokDownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    var onProgress: ((Double) -> Void)?
    var onCompletion: ((Result<URL, Error>) -> Void)?
    private let destinationURL: URL
    private var session: URLSession?
    private var didFinish = false
    private var redirectTrace: [String] = []

    init(destinationURL: URL) {
        self.destinationURL = destinationURL
        super.init()
    }

    // Match SkyTok's Downloader.swift request/session setup: a plain URLRequest,
    // default URLSession configuration, 60-second request timeout, and no custom headers.
    func start(url: URL) {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 60
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        var request = URLRequest(url: url)
        request.cachePolicy = .useProtocolCachePolicy
        session?.downloadTask(with: request).resume()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        let from = response.url?.absoluteString ?? "unknown"
        let to = request.url?.absoluteString ?? "unknown"
        redirectTrace.append("HTTP \(response.statusCode): \(from) -> \(to)")
        completionHandler(request)
    }

    func cancel() {
        didFinish = true
        session?.invalidateAndCancel()
        session = nil
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else {
            onProgress?(0)
            return
        }
        onProgress?(min(1, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        guard let response = downloadTask.response as? HTTPURLResponse else {
            didFinish = true
            onCompletion?(.failure(DownloadError.badHTTPResponse("ответ не является HTTP")))
            return
        }
        let finalURL = response.url?.absoluteString ?? "неизвестен"
        let contentType = (response.value(forHTTPHeaderField: "Content-Type") ?? "не указан").lowercased()
        let contentLength = response.value(forHTTPHeaderField: "Content-Length") ?? "не указан"
        let redirects = redirectTrace.isEmpty ? "перенаправлений нет" : redirectTrace.joined(separator: " | ")
        guard (200..<300).contains(response.statusCode) else {
            didFinish = true
            let server = response.value(forHTTPHeaderField: "Server") ?? "не указан"
            let cfRay = response.value(forHTTPHeaderField: "CF-Ray") ?? "не указан"
            let cfCache = response.value(forHTTPHeaderField: "CF-Cache-Status") ?? "не указан"
            let requestID = response.value(forHTTPHeaderField: "X-Request-ID")
                ?? response.value(forHTTPHeaderField: "X-Correlation-ID")
                ?? "не указан"
            let bodyExcerpt: String
            if let handle = try? FileHandle(forReadingFrom: location) {
                let data = (try? handle.read(upToCount: 2048)) ?? Data()
                try? handle.close()
                bodyExcerpt = String(data: data, encoding: .utf8)?
                    .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? "не текстовый ответ"
            } else {
                bodyExcerpt = "не удалось прочитать тело ответа"
            }
            let details = "HTTP \(response.statusCode), тип: \(contentType), сервер: \(server), CF-Ray: \(cfRay), CF-Cache-Status: \(cfCache), Request-ID: \(requestID), конечный URL: \(finalURL), цепочка перенаправлений: \(redirects), ответ сервера: \(bodyExcerpt)"
            onCompletion?(.failure(DownloadError.badHTTPResponse(details)))
            return
        }
        guard !contentType.contains("text/html"), !contentType.contains("application/json") else {
            didFinish = true
            onCompletion?(.failure(DownloadError.badHTTPResponse("вместо IPA сервер вернул \(contentType), URL: \(finalURL)")))
            return
        }
        let destination = destinationURL
        do {
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: location, to: destination)
            try ProstoIPAPatcher.validateDownloadedIPA(at: destination)
            didFinish = true
            onCompletion?(.success(destination))
        } catch {
            try? FileManager.default.removeItem(at: destination)
            let details = "Ответ: HTTP \(response.statusCode), тип: \(contentType), Content-Length: \(contentLength), конечный URL: \(finalURL), цепочка перенаправлений: \(redirects). \(error.localizedDescription)"
            didFinish = true
            onCompletion?(.failure(DownloadError.badHTTPResponse(details)))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error, !didFinish {
            didFinish = true
            onCompletion?(.failure(error))
        }
        self.session?.finishTasksAndInvalidate()
        self.session = nil
    }

    enum DownloadError: LocalizedError {
        case badHTTPResponse(String)
        var errorDescription: String? {
            switch self {
            case .badHTTPResponse(let details):
                if details.contains("HTTP 403") {
                    return "SkyTok отклонил запрос (HTTP 403). Проверь, что VPN включён. Если он уже включён, попробуй другой VPN-сервер или страну и повтори загрузку. Установщик использует системное VPN-подключение iPhone и не обходит ограничения сервера. \(details)"
                }
                return "Загрузка не прошла проверку IPA. \(details)"
            }
        }
    }
}

private struct IPAExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    private let sourceURL: URL?
    private let data: Data?

    init(url: URL) throws {
        sourceURL = url
        data = nil
    }

    init(configuration: ReadConfiguration) throws {
        sourceURL = nil
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        if let sourceURL {
            return try FileWrapper(url: sourceURL, options: [])
        }
        return FileWrapper(regularFileWithContents: data ?? Data())
    }
}

private enum ProstoPalette {
    static let background = Color(red: 0.035, green: 0.035, blue: 0.035)
    static let panel = Color(red: 0.105, green: 0.105, blue: 0.105)
    static let yellow = Color(red: 1.0, green: 0.84, blue: 0.0)
}

private struct InstallerSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("prostotok.downloadSource") private var downloadSource = "dropbox"
    @AppStorage("prostotok.dropboxDownloadURL") private var dropboxURLString = "https://www.dropbox.com/scl/fi/0gk80nna0rd7s8xfz1lqp/TikTok.ipa?rlkey=918xh49ueenoliub0ldv6cu39&st=e82m48k2&dl=1"
    @AppStorage("prostotok.tiktokDownloadURL") private var skyTokURLString = "https://skytok.site/releases.json"
    @AppStorage("prostotok.outputAppName") private var outputAppName = "ProstoTok"
    @AppStorage("prostotok.outputBundleID") private var outputBundleID = "com.zhiliaoapp.musically"
    @AppStorage("prostotok.downloadedIPAPath") private var downloadedIPAPath = ""
    @AppStorage("prostotok.patchedIPAPath") private var patchedIPAPath = ""
    @State private var showOriginalExporter = false
    @State private var originalDocument: IPAExportDocument?

    var body: some View {
        NavigationStack {
            Form {
                Section("Источник TikTok") {
                    Picker("Сервер", selection: $downloadSource) {
                        Text("Dropbox").tag("dropbox")
                        Text("SkyTok").tag("skytok")
                    }
                    .pickerStyle(.segmented)
                    Text(downloadSource == "dropbox"
                         ? "Загрузка IPA напрямую из Dropbox. Ссылка уже настроена."
                         : "Загрузка последней версии через каталог релизов SkyTok.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("Сохранённый оригинальный TikTok") {
                    if !downloadedIPAPath.isEmpty, FileManager.default.fileExists(atPath: downloadedIPAPath) {
                        Button("Сохранить оригинальный IPA в Файлы") {
                            do { originalDocument = try IPAExportDocument(url: URL(fileURLWithPath: downloadedIPAPath)); showOriginalExporter = true }
                            catch { }
                        }
                        Button("Удалить загруженный TikTok", role: .destructive) {
                            try? FileManager.default.removeItem(atPath: downloadedIPAPath)
                            downloadedIPAPath = ""
                        }
                    } else {
                        Text("Оригинальный IPA пока не загружен.").foregroundStyle(.secondary)
                    }
                }
                Section("Ссылки источников") {
                    TextField("Dropbox IPA URL", text: $dropboxURLString)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    TextField("SkyTok releases.json URL", text: $skyTokURLString)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                }
                Section("О проекте и авторство") {
                    Text("Prosto Installer — самостоятельный установщик и патчер для iOS.")
                    Text("SkyTok — © @nebeesny (небесный).")
                    Text("SkyTok изучался как функциональный ориентир. Его исходный код в Prosto Installer и модуль Prosto Tok не включён. Реализация самостоятельная.")
                    Text("Prosto Tok не является официальной сборкой SkyTok и не создан его автором.")
                    Text("TikTok является продуктом ByteDance. Prosto Tok не связан с ByteDance и не одобрен компанией.")
                }
                .foregroundStyle(.secondary)
            }
            .scrollContentBackground(.hidden)
            .background(ProstoPalette.background)
            .fileExporter(isPresented: $showOriginalExporter, document: originalDocument, contentType: .data, defaultFilename: "TikTok-original.ipa") { _ in }
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }.tint(ProstoPalette.yellow)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
