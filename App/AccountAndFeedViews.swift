import SwiftUI
import Security
import AVKit
import ProstoTokBackend

struct AccountSession: Codable {
    let accessToken: String
    let userID: UUID
}

@MainActor
final class AccountStore: ObservableObject {
    @Published private(set) var session: AccountSession?
    @Published var errorMessage: String?
    @Published var isBusy = false
    private let backend: ProstoTokBackend?

    init(backend: ProstoTokBackend?) {
        self.backend = backend
        if let data = Keychain.read(), let saved = try? JSONDecoder().decode(AccountSession.self, from: data) {
            session = saved
        }
    }

    func signIn(email: String, password: String) async {
        await authenticate { try await $0.signIn(email: email, password: password) }
    }

    func signUp(email: String, password: String, username: String) async {
        await authenticate { try await $0.signUp(email: email, password: password, username: username) }
    }

    func signOut() {
        session = nil
        Keychain.delete()
    }

    private func authenticate(_ operation: (ProstoTokBackend) async throws -> ProstoTokAuthSession) async {
        guard let backend else { errorMessage = "Backend не настроен."; return }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            let result = try await operation(backend)
            let saved = AccountSession(accessToken: result.accessToken, userID: result.user.id)
            session = saved
            if let data = try? JSONEncoder().encode(saved) { Keychain.save(data) }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private enum Keychain {
    static let service = "com.prostotok.iphone.session"
    static func save(_ data: Data) {
        delete()
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecValueData as String: data,
                                    kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        SecItemAdd(query as CFDictionary, nil)
    }
    static func read() -> Data? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }
    static func delete() {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword,
                       kSecAttrService as String: service] as CFDictionary)
    }
}

struct AccountGateView: View {
    @ObservedObject var store: AccountStore
    @State private var isSignUp = false
    @State private var email = ""
    @State private var password = ""
    @State private var username = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(isSignUp ? "Создать аккаунт" : "Войти") {
                    if isSignUp {
                        TextField("Имя пользователя", text: $username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    TextField("Электронная почта", text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Пароль", text: $password)
                }
                if let error = store.errorMessage {
                    Section { Text(error).foregroundStyle(.red) }
                }
                Section {
                    Button {
                        Task {
                            if isSignUp {
                                await store.signUp(email: email, password: password, username: username)
                            } else {
                                await store.signIn(email: email, password: password)
                            }
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if store.isBusy { ProgressView() }
                            Text(isSignUp ? "Зарегистрироваться" : "Войти")
                            Spacer()
                        }
                    }
                    .disabled(store.isBusy || email.isEmpty || password.count < 6 || (isSignUp && username.count < 3))
                    Button(isSignUp ? "Уже есть аккаунт? Войти" : "Создать аккаунт") {
                        isSignUp.toggle()
                        store.errorMessage = nil
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Prosto Tok")
        }
    }
}

struct LiveFeedView: View {
    let backend: ProstoTokBackend
    let session: AccountSession
    @State private var posts: [ProstoTokPost] = []
    @State private var error: String?
    @State private var loading = true

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    ProgressView("Загружаем ленту…")
                } else if let error {
                    ContentUnavailableView("Не удалось загрузить ленту", systemImage: "wifi.exclamationmark", description: Text(error))
                } else if posts.isEmpty {
                    ContentUnavailableView("Пока пусто", systemImage: "play.rectangle", description: Text("Опубликуй первое видео, когда загрузка публикаций будет подключена."))
                } else {
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 0) {
                            ForEach(posts) { post in
                                PostFeedCard(post: post)
                                    .containerRelativeFrame(.vertical)
                                    .id(post.id)
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollTargetBehavior(.paging)
                    .ignoresSafeArea(edges: .bottom)
                }
            }
            .navigationTitle("Лента")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Task { await load() } } label: { Image(systemName: "arrow.clockwise") }
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            posts = try await backend.fetchLatestPosts(accessToken: session.accessToken)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}


private struct PostFeedCard: View {
    let post: ProstoTokPost
    @State private var player: AVPlayer?

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color.black
            if post.mediaType == "video" {
                VideoPlayer(player: player)
                    .onAppear {
                        let item = AVPlayer(url: post.mediaURL)
                        player = item
                        item.play()
                    }
                    .onDisappear {
                        player?.pause()
                        player = nil
                    }
            } else {
                AsyncImage(url: post.mediaURL) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity)
                    case .failure:
                        ContentUnavailableView("Фото недоступно", systemImage: "photo")
                    default:
                        ProgressView()
                    }
                }
            }
            LinearGradient(colors: [.clear, .black.opacity(0.78)], startPoint: .center, endPoint: .bottom)
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 8) {
                Text(post.caption.isEmpty ? " " : post.caption)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(4)
                Text("Опубликовано \(post.createdAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.8))
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 112)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
    }
}
