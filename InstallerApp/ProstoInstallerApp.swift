import SwiftUI
import UniformTypeIdentifiers
import ProstoTokPatcher

@main
struct ProstoInstallerApp: App {
    var body: some Scene {
        WindowGroup {
            InstallerHomeView().preferredColorScheme(.dark)
        }
    }
}

private struct InstallerHomeView: View {
    @AppStorage("prostotok.tiktokDownloadURL") private var downloadURLString = "https://www.dropbox.com/scl/fi/xzu3sqw8p1mzvgwep4wtu/TikTok.ipa?rlkey=6ccd382vt7ohxu2t9gp6r54lu&dl=1"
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
    @State private var downloader: TikTokDownloadDelegate?

    private var validDownloadURL: URL? {
        guard let url = URL(string: downloadURLString.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https",
              url.host != nil else { return nil }
        return url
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
                        Label("ШАГ 1 · ЗАГРУЗКА TIKTOK ИЗ DROPBOX", systemImage: "arrow.down.circle.fill")
                            .font(.headline)
                            .foregroundStyle(ProstoPalette.yellow)
                        TextField("Ссылка на TikTok IPA (Dropbox)", text: $downloadURLString, axis: .vertical)
                            .font(.footnote.monospaced())
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .padding(12)
                            .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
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
            .sheet(isPresented: $showSettings) { InstallerCreditsView() }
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
        guard let url = validDownloadURL, !isDownloading else { return }
        patchedIPA = nil
        patchedIPAPath = ""
        downloadProgress = 0
        downloadMessage = "Подключение к источнику загрузки…"
        isDownloading = true

        let destination: URL
        do {
            destination = try persistentDirectory("Downloads").appendingPathComponent("TikTok.pending.ipa")
        } catch {
            isDownloading = false
            downloadMessage = "Не удалось подготовить постоянное хранилище: \(error.localizedDescription)"
            return
        }
        let delegate = TikTokDownloadDelegate(destinationURL: destination)
        downloader = delegate
        delegate.onProgress = { fraction in
            downloadProgress = fraction
        }
        delegate.onCompletion = { result in
            isDownloading = false
            switch result {
            case .success(let fileURL):
                do {
                    let finalURL = try persistentDirectory("Downloads").appendingPathComponent("TikTok.ipa")
                    let backupURL = finalURL.deletingLastPathComponent().appendingPathComponent("TikTok.previous.ipa")
                    let fm = FileManager.default
                    try? fm.removeItem(at: backupURL)
                    if fm.fileExists(atPath: finalURL.path) {
                        try fm.moveItem(at: finalURL, to: backupURL)
                    }
                    do {
                        try fm.moveItem(at: fileURL, to: finalURL)
                        try? fm.removeItem(at: backupURL)
                    } catch {
                        if fm.fileExists(atPath: backupURL.path) {
                            try? fm.moveItem(at: backupURL, to: finalURL)
                        }
                        throw error
                    }
                    downloadedIPA = finalURL
                    downloadedIPAPath = finalURL.path
                    downloadProgress = 1
                    downloadMessage = "IPA проверен и сохранён. Предыдущая копия заменена только после успешной проверки."
                } catch {
                    downloadMessage = "Не удалось заменить сохранённую копию: \(error.localizedDescription)"
                }
            case .failure(let error):
                downloadMessage = "Не удалось скачать TikTok: \(error.localizedDescription)"
            }
            downloader = nil
        }
        delegate.start(url: url)
    }

    private func startPatching() {
        guard let downloadedIPA, !isPatching else { return }
        guard let moduleZIP = bundledModuleURL() else {
            downloadMessage = "Встроенный модуль не найден в приложении. Сборка установщика настроена неправильно."
            return
        }
        isPatching = true
        patchedIPA = nil
        downloadMessage = "Проверка TikTok и встроенного модуля…"
        let output: URL
        do {
            output = try persistentDirectory("Builds").appendingPathComponent("ProstoTok-unsigned.ipa")
        } catch {
            isPatching = false
            downloadMessage = "Не удалось подготовить папку для готовой сборки: \(error.localizedDescription)"
            return
        }
        Task {
            do {
                let report = try await Task.detached(priority: .userInitiated) {
                    try ProstoIPAPatcher.patch(inputIPA: downloadedIPA, modZIP: moduleZIP, outputIPA: output)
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

    init(destinationURL: URL) {
        self.destinationURL = destinationURL
        super.init()
    }

    func start(url: URL) {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForResource = 60 * 60
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
        session?.downloadTask(with: url).resume()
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
        guard let response = downloadTask.response as? HTTPURLResponse,
              (200..<300).contains(response.statusCode) else {
            didFinish = true
            onCompletion?(.failure(DownloadError.badHTTPResponse))
            return
        }
        let destination = destinationURL
        do {
            try DownloadedIPAValidator.validate(at: location)
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.copyItem(at: location, to: destination)
            didFinish = true
            onCompletion?(.success(destination))
        } catch {
            didFinish = true
            onCompletion?(.failure(error))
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
        case badHTTPResponse
        var errorDescription: String? { "Сервер не вернул IPA (HTTP-ответ неуспешен)." }
    }
}

private struct IPAExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    let data: Data

    init(url: URL) throws {
        data = try Data(contentsOf: url, options: .mappedIfSafe)
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private enum ProstoPalette {
    static let background = Color(red: 0.035, green: 0.035, blue: 0.035)
    static let panel = Color(red: 0.105, green: 0.105, blue: 0.105)
    static let yellow = Color(red: 1.0, green: 0.84, blue: 0.0)
}

private struct InstallerCreditsView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("О проекте").font(.title2.bold()).foregroundStyle(.white)
                    Text("Prosto Installer — самостоятельный установщик и патчер для iOS.").foregroundStyle(.secondary)
                    Divider().overlay(.white.opacity(0.12))
                    Text("Функциональный ориентир").font(.headline).foregroundStyle(ProstoPalette.yellow)
                    Text("SkyTok — © @nebeesny (небесный).").font(.body.weight(.semibold)).foregroundStyle(.white)
                    Text("SkyTok изучался как функциональный ориентир. Его исходный код в Prosto Installer и модуль Prosto Tok не включён. Реализация самостоятельная.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Text("Prosto Tok не является официальной сборкой SkyTok и не создан его автором.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("TikTok является продуктом ByteDance. Prosto Tok не связан с ByteDance и не одобрен компанией.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(22)
            }
            .background(ProstoPalette.background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }.tint(ProstoPalette.yellow)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
