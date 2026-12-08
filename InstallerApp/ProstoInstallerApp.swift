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

    private var canPrepare: Bool {
        tiktokIPA != nil && modArchive != nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    header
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
                        Text("После выбора файлов Installer проверит совместимость TikTok и модуля, затем соберёт неподписанный IPA.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("Механизм сборки пока подключается. Эта версия интерфейса не изменяет IPA и не создаёт фиктивный результат.")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(ProstoPalette.panel, in: RoundedRectangle(cornerRadius: 18))

                    Button {
                        notice = "Сборка IPA ещё не подключена. Сейчас доступен этап выбора исходных файлов."
                    } label: {
                        HStack {
                            Image(systemName: "arrow.down.to.line")
                            Text("Собрать Prosto Tok IPA")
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
                    .foregroundStyle(filename == nil ? .secondary : ProstoPalette.yellow)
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
