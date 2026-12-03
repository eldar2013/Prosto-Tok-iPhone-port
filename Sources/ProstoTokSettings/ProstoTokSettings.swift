import SwiftUI
import ProstoTokCore
import ProstoTokDesignSystem

/// First native settings screen for the feed features confirmed in the Android build.
public struct ProstoTokSettingsView: View {
    @AppStorage("feed.hideAds") private var hideAds = false
    @AppStorage("feed.hideLive") private var hideLive = false
    @AppStorage("feed.hidePhotos") private var hidePhotos = false
    @AppStorage("feed.hideVideos") private var hideVideos = false
    @AppStorage("feed.maximumAgeHours") private var maximumAgeHours = 0
    @AppStorage("feed.blockedAuthorIDs") private var blockedAuthorIDs = ""
    @AppStorage("feed.blockedCardTypes") private var blockedCardTypes = ""

    private let ageOptions = [0, 6, 12, 24, 48, 72, 120, 168]

    public init() {}

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Скрывать рекламу", isOn: $hideAds)
                    Toggle("Скрывать LIVE", isOn: $hideLive)
                    Toggle("Скрывать фото-публикации", isOn: $hidePhotos)
                    Toggle("Скрывать обычные видео", isOn: $hideVideos)
                } header: {
                    Text("Фильтрация ленты")
                } footer: {
                    Text("Фильтры применяются только к ленте, которую показывает само приложение Prosto Tok.")
                }

                Section {
                    Picker("Максимальный возраст", selection: $maximumAgeHours) {
                        Text("Выключено").tag(0)
                        ForEach(ageOptions.filter { $0 > 0 }, id: \.self) { hours in
                            Text(ageLabel(hours)).tag(hours)
                        }
                    }
                } header: {
                    Text("По времени публикации")
                } footer: {
                    Text("Публикации старше выбранного срока скрываются. Истории и записи без даты сохраняются.")
                }

                Section {
                    TextField("ID авторов через запятую", text: $blockedAuthorIDs, axis: .vertical)
                        .lineLimit(2...4)
#if os(iOS)
                        .textInputAutocapitalization(.never)
#endif
                        .autocorrectionDisabled()
                    TextField("Типы карточек через запятую", text: $blockedCardTypes, axis: .vertical)
                        .lineLimit(2...4)
#if os(iOS)
                        .textInputAutocapitalization(.never)
#endif
                        .autocorrectionDisabled()
                } header: {
                    Text("Дополнительные исключения")
                } footer: {
                    Text("До 50 ID авторов и 32 типов карточек. Списки пока задаются вручную.")
                }
            }
            .navigationTitle("Prosto Tok")
        }
    }

    private func ageLabel(_ hours: Int) -> String {
        switch hours {
        case 24: return "24 часа"
        case 48: return "48 часов"
        case 72: return "3 дня"
        case 120: return "5 дней"
        case 168: return "7 дней"
        default: return "\(hours) ч."
        }
    }
}

public enum ProstoTokSettingsModule {}
