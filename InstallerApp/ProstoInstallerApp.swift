import SwiftUI
import UniformTypeIdentifiers

@main
struct ProstoInstallerApp: App {
    var body: some Scene {
        WindowGroup {
            InstallerHomeView()
                .preferredColorScheme(.dark)
        }
    }
}

private struct InstallerHomeView: View {
    @State private var tiktokIPA: URL?
    @State private var modArchive: URL?
    @State private var selectingTikTok = false
    @State private var selectingMod = false
    @State private var notice: String?
    @State private var isPatching = false
    @State private var patchedIPAURL: URL?
    @State private var showSettings = false

    private var canPrepare: Bool {
        tiktokIPA != nil && modArchive != nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    header
                    HStack {
                        Spacer()
                        Button { showSettings = true } label: {
                            Label("Настройки и авторство", systemImage: "gearshape")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(ProstoPalette.yellow)
                        }
                    }
                    VStack(spacing: 12) {
                        FileSelectionCard(
                            number: "01",
                            title: "Оригинальный TikTok",
                            subtitle: "Выбери IPA-файл TikTok",
                            filename: tiktokIPA?.lastPathComponent,
                            symbol: "app.badge",
                            actionTitle: "Выбрать TikTok IPA",
                            action: { selectingTikTok = true }
                        )
                        FileSelectionCard(
                            number: "02",
                            title: "Модуль Prosto Tok",
                            subtitle: "Выбери ZIP-пакет мода",
                            filename: modArchive?.lastPathComponent,
                            symbol: "shippingbox",
                            actionTitle: "Выбрать модуль",
                            action: { selectingMod = true }
                        )
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Label("Следующий этап", systemImage: "hammer")
                            .font(.headline)
                            .foregroundStyle(ProstoPalette.yellow)
                        Text("Патчер подключён: он проверяет Bundle ID, точную версию TikTok и структуру модуля, затем собирает неподписанный IPA.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("Важно: текущий bootstrap-модуль только проверяет загрузку в TikTok. Функции Prosto Tok ещё не реализованы, а готовый IPA пока не проверен на iPhone.")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(ProstoPalette.panel, in: RoundedRectangle(cornerRadius: 18))

                    Button {
                        startPatching()
                    } label: {
                        HStack {
                            if isPatching { ProgressView().tint(.black) }
                            else { Image(systemName: "arrow.down.to.line") }
                            Text(isPatching ? "Сборка IPA..." : "Собрать Prosto Tok IPA")
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 17)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(ProstoPalette.yellow)
                    .foregroundStyle(.black)
                    .disabled(!canPrepare)
                    .opacity(canPrepare ? 1 : 0.55)

                    if let patchedIPAURL {
                        ShareLink(item: patchedIPAURL) {
                            Label("Экспортировать неподписанный IPA", systemImage: "square.and.arrow.up")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 15)
                                .background(ProstoPalette.yellow, in: RoundedRectangle(cornerRadius: 14))
                                .foregroundStyle(.black)
                        }
                    }

                    if let notice {
                        Text(notice)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Text("Prosto Installer · iOS")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 8)
                }
                .padding(20)
            }
            .background(ProstoPalette.background.ignoresSafeArea())
            .navigationBarHidden(true)
            .sheet(isPresented: $showSettings) { InstallerCreditsView() }
            .fileImporter(
                isPresented: $selectingTikTok,
                allowedContentTypes: [.data],
                allowsMultipleSelection: false,
                onCompletion: handleTikTokSelection
            )
            .fileImporter(
                isPresented: $selectingMod,
                allowedContentTypes: [.data],
                allowsMultipleSelection: false,
                onCompletion: handleModSelection
            )
        }
    }

    private var header: some View {
        VStack(spacing: 14) {
            HStack {
                Spacer()
                Text("PROSTO")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .tracking(3)
                    .foregroundStyle(ProstoPalette.yellow)
                Text("INSTALLER")
                    .font(.system(size: 12, weight: .black, design: .rounded))
                    .tracking(2)
                    .foregroundStyle(.white)
                Spacer()
            }
            ZStack {
                RoundedRectangle(cornerRadius: 28)
                    .fill(ProstoPalette.panel)
                    .frame(width: 104, height: 104)
                Image(systemName: "arrow.down.to.line")
                    .font(.system(size: 48, weight: .bold))
                    .foregroundStyle(ProstoPalette.yellow)
            }
            Text("Установка мода")
                .font(.system(size: 29, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("Подготовка модифицированного TikTok")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 24)
        .padding(.bottom, 8)
    }

    private func startPatching() {
        guard let tiktokIPA, let modArchive, !isPatching else { return }
        isPatching = true
        patchedIPAURL = nil
        notice = "Проверка IPA, модуля и Mach-O..."
        let output = FileManager.default.temporaryDirectory
            .appendingPathComponent("ProstoTok-\(UUID().uuidString)-unsigned.ipa")
        Task {
            let inputAccess = tiktokIPA.startAccessingSecurityScopedResource()
            let modAccess = modArchive.startAccessingSecurityScopedResource()
            defer {
                if inputAccess { tiktokIPA.stopAccessingSecurityScopedResource() }
                if modAccess { modArchive.stopAccessingSecurityScopedResource() }
            }
            do {
                let report = try await Task.detached(priority: .userInitiated) {
                    try ProstoIPAPatcher.patch(inputIPA: tiktokIPA, modZIP: modArchive, outputIPA: output)
                }.value
                patchedIPAURL = report.outputURL
                let megabytes = Double(report.outputBytes) / 1_000_000
                notice = String(format: "Готово: TikTok %@. Создан неподписанный IPA (%.1f МБ). Перед установкой его нужно подписать.", report.tiktokVersion, megabytes)
            } catch {
                notice = error.localizedDescription
            }
            isPatching = false
        }
    }

    private func handleTikTokSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first, url.pathExtension.lowercased() == "ipa" else {
                notice = "Нужен файл с расширением .ipa."
                return
            }
            tiktokIPA = url
            notice = nil
        case .failure(let error):
            notice = "Не удалось выбрать IPA: \(error.localizedDescription)"
        }
    }

    private func handleModSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first, url.pathExtension.lowercased() == "zip" else {
                notice = "Нужен ZIP-пакет модуля Prosto Tok."
                return
            }
            modArchive = url
            notice = nil
        case .failure(let error):
            notice = "Не удалось выбрать модуль: \(error.localizedDescription)"
        }
    }
}

private struct FileSelectionCard: View {
    let number: String
    let title: String
    let subtitle: String
    let filename: String?
    let symbol: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(ProstoPalette.yellow)
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(number)  \(title)")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: filename == nil ? "circle" : "checkmark.circle.fill")
                    .foregroundStyle(filename == nil ? Color.gray : ProstoPalette.yellow)
            }
            if let filename {
                Text(filename)
                    .font(.caption.monospaced())
                    .foregroundStyle(ProstoPalette.yellow)
                    .lineLimit(2)
            }
            Button(action: action) {
                Text(filename == nil ? actionTitle : "Выбрать другой файл")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(ProstoPalette.yellow.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(ProstoPalette.yellow)
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(ProstoPalette.panel, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(.white.opacity(0.06), lineWidth: 1)
        }
    }
}

private enum ProstoPalette {
    static let background = Color(red: 0.035, green: 0.035, blue: 0.035)
    static let panel = Color(red: 0.105, green: 0.105, blue: 0.105)
    static let yellow = Color(red: 1.0, green: 0.84, blue: 0.0)
}


private struct InstallerCreditsView: View {
    @Environment(\\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("О проекте")
                        .font(.title2.bold())
                        .foregroundStyle(.white)
                    Text("Prosto Installer — самостоятельный установщик и патчер для iOS.")
                        .foregroundStyle(.secondary)
                    Divider().overlay(.white.opacity(0.12))
                    Text("Функциональный ориентир")
                        .font(.headline)
                        .foregroundStyle(ProstoPalette.yellow)
                    Text("SkyTok — © @nebeesny (небесный).")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                    Text("Проект SkyTok изучался как функциональный ориентир. Исходный код SkyTok в Prosto Installer и модуль Prosto Tok не включён; реализация патчера самостоятельная.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("Prosto Tok не является официальной сборкой SkyTok и не создан автором SkyTok. Название и товарные знаки SkyTok принадлежат их владельцам.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("TikTok является продуктом ByteDance. Prosto Tok не связан с ByteDance и не одобрен компанией.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(22)
            }
            .background(ProstoPalette.background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                        .tint(ProstoPalette.yellow)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
