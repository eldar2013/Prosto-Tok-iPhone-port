import SwiftUI
import ProstoTokSettings
import ProstoTokBackend

@main
struct ProstoTokApp: App {
    private let backend = ProstoTokAppEnvironment.backend

    var body: some Scene {
        WindowGroup {
            ProstoTokRootView()
                .preferredColorScheme(.dark)
        }
    }
}

private enum AppTab: Hashable {
    case home, friends, create, inbox, profile
}

struct ProstoTokRootView: View {
    @State private var selectedTab: AppTab = .home
    @State private var showingSettings = false

    var body: some View {
        TabView(selection: $selectedTab) {
            FeedLandingView(showingSettings: $showingSettings)
                .tabItem { Label("Главная", systemImage: "house.fill") }
                .tag(AppTab.home)

            ConnectionStatusView(
                title: "Друзья",
                symbol: "person.2",
                message: "Список друзей появится после подключения авторизованного источника данных."
            )
            .tabItem { Label("Друзья", systemImage: "person.2") }
            .tag(AppTab.friends)

            ConnectionStatusView(
                title: "Создать",
                symbol: "plus.app",
                message: "Публикация требует подключённого аккаунта и разрешённого API загрузки."
            )
            .tabItem { Label("Создать", systemImage: "plus.app") }
            .tag(AppTab.create)

            ConnectionStatusView(
                title: "Входящие",
                symbol: "bubble.left.and.bubble.right",
                message: "Сообщения нельзя безопасно получить без авторизованного сервиса."
            )
            .tabItem { Label("Входящие", systemImage: "bubble.left.and.bubble.right") }
            .tag(AppTab.inbox)

            ConnectionStatusView(
                title: "Профиль",
                symbol: "person.crop.circle",
                message: "Профиль и публикации появятся после подключения аккаунта."
            )
            .tabItem { Label("Профиль", systemImage: "person.crop.circle") }
            .tag(AppTab.profile)
        }
        .tint(.white)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showingSettings) {
            ProstoTokSettingsView()
                .preferredColorScheme(.dark)
        }
    }
}

private struct FeedLandingView: View {
    @Binding var showingSettings: Bool

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                VStack(spacing: 16) {
                    Image(systemName: "play.rectangle.on.rectangle")
                        .font(.system(size: 48, weight: .light))
                        .foregroundStyle(.white.opacity(0.85))
                    Text("Prosto Tok")
                        .font(.largeTitle.bold())
                    Text("Лента пока не подключена")
                        .font(.title3.weight(.semibold))
                    Text("Фильтры мода уже реализованы как отдельный модуль. Для настоящей ленты, рекомендаций, лайков и комментариев нужен авторизованный источник данных или собственный backend. Приложение не подменяет их фальшивыми публикациями.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                }
                .padding()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Настройки Prosto Tok")
                }
            }
        }
    }
}

private struct ConnectionStatusView: View {
    let title: String
    let symbol: String
    let message: String

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 42, weight: .light))
                Text(title)
                    .font(.title2.bold())
                Text(message)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.ignoresSafeArea())
            .navigationTitle(title)
        }
    }
}
