import SwiftUI
import ProstoTokSettings
import ProstoTokBackend

@main
struct ProstoTokApp: App {
    var body: some Scene {
        WindowGroup {
            ProstoTokRootView(backend: ProstoTokAppEnvironment.backend)
                .preferredColorScheme(.dark)
        }
    }
}

private enum AppTab: Hashable { case home, friends, create, inbox, profile }

struct ProstoTokRootView: View {
    let backend: ProstoTokBackend?
    @StateObject private var accountStore: AccountStore
    @State private var selectedTab: AppTab = .home
    @State private var showingSettings = false

    init(backend: ProstoTokBackend?) {
        self.backend = backend
        _accountStore = StateObject(wrappedValue: AccountStore(backend: backend))
    }

    var body: some View {
        Group {
            if let backend, let session = accountStore.session {
                TabView(selection: $selectedTab) {
                    LiveFeedView(backend: backend, session: session)
                        .tabItem { Label("Главная", systemImage: "house.fill") }.tag(AppTab.home)
                    placeholder("Друзья", symbol: "person.2", detail: "Подписки и рекомендации друзей подключим следующим этапом.")
                        .tabItem { Label("Друзья", systemImage: "person.2") }.tag(AppTab.friends)
                    placeholder("Создать", symbol: "plus.app", detail: "Экран публикации будет подключён к загрузке медиа в Supabase Storage.")
                        .tabItem { Label("Создать", systemImage: "plus.app") }.tag(AppTab.create)
                    placeholder("Входящие", symbol: "bubble.left.and.bubble.right", detail: "Для сообщений нужен отдельный защищённый модуль переписки.")
                        .tabItem { Label("Входящие", systemImage: "bubble.left.and.bubble.right") }.tag(AppTab.inbox)
                    NavigationStack {
                        VStack(spacing: 16) {
                            Image(systemName: "person.crop.circle").font(.system(size: 48))
                            Text(session.userID.uuidString).font(.caption).textSelection(.enabled)
                            Button("Выйти", role: .destructive) { accountStore.signOut() }
                        }.frame(maxWidth: .infinity, maxHeight: .infinity)
                            .navigationTitle("Профиль")
                    }
                    .tabItem { Label("Профиль", systemImage: "person.crop.circle") }.tag(AppTab.profile)
                }
                .tint(.white)
            } else if backend != nil {
                AccountGateView(store: accountStore)
            } else {
                ContentUnavailableView("Backend не настроен", systemImage: "externaldrive.badge.exclamationmark",
                                       description: Text("Проверь SUPABASE_URL и SUPABASE_PUBLISHABLE_KEY в конфигурации приложения."))
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showingSettings = true } label: { Image(systemName: "gearshape") }
            }
        }
        .sheet(isPresented: $showingSettings) {
            ProstoTokSettingsView().preferredColorScheme(.dark)
        }
        .preferredColorScheme(.dark)
    }

    private func placeholder(_ title: String, symbol: String, detail: String) -> some View {
        NavigationStack {
            ContentUnavailableView(title, systemImage: symbol, description: Text(detail))
                .navigationTitle(title)
        }
    }
}
