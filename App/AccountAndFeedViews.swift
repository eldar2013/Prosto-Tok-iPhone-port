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

private enum FeedMode: String, CaseIterable {
    case forYou = "Для вас"
    case following = "Подписки"
}

struct LiveFeedView: View {
    let backend: ProstoTokBackend
    let session: AccountSession
    @State private var posts: [ProstoTokPost] = []
    @State private var error: String?
    @State private var loading = true
    @State private var mode: FeedMode = .forYou

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Тип ленты", selection: $mode) {
                    ForEach(FeedMode.allCases, id: \\.self) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.top, 8)
                .onChange(of: mode) { _, _ in Task { await load() } }

                Group {
                    if loading {
                        ProgressView("Загружаем ленту…")
                    } else if let error {
                        ContentUnavailableView("Не удалось загрузить ленту", systemImage: "wifi.exclamationmark", description: Text(error))
                    } else if posts.isEmpty {
                        ContentUnavailableView(
                            mode == .forYou ? "Пока пусто" : "Нет публикаций от подписок",
                            systemImage: "play.rectangle",
                            description: Text(mode == .forYou
                                ? "Здесь появятся последние публикации сообщества."
                                : "Найди интересных авторов во вкладке «Друзья» и подпишись на них.")
                        )
                    } else {
                        ScrollView(.vertical) {
                            LazyVStack(spacing: 0) {
                                ForEach(posts) { post in
                                    PostFeedCard(post: post, backend: backend, session: session)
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
            switch mode {
            case .forYou:
                posts = try await backend.fetchLatestPosts(accessToken: session.accessToken)
            case .following:
                let followedIDs = try await backend.fetchFollowedIDs(userID: session.userID, accessToken: session.accessToken)
                posts = try await backend.fetchPostsByAuthors(userIDs: followedIDs, accessToken: session.accessToken)
            }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}


private struct PostFeedCard: View {
    let post: ProstoTokPost
    let backend: ProstoTokBackend
    let session: AccountSession
    @State private var player: AVPlayer?
    @State private var likedBy: [UUID] = []
    @State private var showingComments = false
    @State private var actionError: String?

    private var isLiked: Bool { likedBy.contains(session.userID) }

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

            VStack {
                Spacer()
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(post.caption.isEmpty ? " " : post.caption)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .lineLimit(4)
                        Text("Опубликовано \(post.createdAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.8))
                        if let actionError {
                            Text(actionError).font(.caption2).foregroundStyle(.red)
                        }
                    }
                    Spacer(minLength: 54)
                    VStack(spacing: 22) {
                        Button {
                            Task { await toggleLike() }
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: isLiked ? "heart.fill" : "heart")
                                    .font(.system(size: 30, weight: .semibold))
                                    .foregroundStyle(isLiked ? .red : .white)
                                Text("\(likedBy.count)").font(.caption.bold()).foregroundStyle(.white)
                            }
                        }
                        .accessibilityLabel(isLiked ? "Убрать лайк" : "Поставить лайк")

                        Button { showingComments = true } label: {
                            VStack(spacing: 4) {
                                Image(systemName: "bubble.right").font(.system(size: 28, weight: .semibold))
                                Text("Комментарии").font(.caption2)
                            }
                            .foregroundStyle(.white)
                        }
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 112)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        .task { await loadLikes() }
        .sheet(isPresented: $showingComments) {
            CommentsSheet(backend: backend, session: session, post: post)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private func loadLikes() async {
        do {
            likedBy = try await backend.fetchLikeUserIDs(postID: post.id, accessToken: session.accessToken)
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func toggleLike() async {
        let newValue = !isLiked
        let previous = likedBy
        if newValue {
            likedBy.append(session.userID)
        } else {
            likedBy.removeAll { $0 == session.userID }
        }
        do {
            try await backend.setLike(postID: post.id, userID: session.userID, isLiked: newValue, accessToken: session.accessToken)
            actionError = nil
        } catch {
            likedBy = previous
            actionError = error.localizedDescription
        }
    }
}

private struct CommentsSheet: View {
    let backend: ProstoTokBackend
    let session: AccountSession
    let post: ProstoTokPost
    @Environment(\.dismiss) private var dismiss
    @State private var comments: [ProstoTokComment] = []
    @State private var draft = ""
    @State private var isLoading = true
    @State private var isSending = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if isLoading {
                    ProgressView("Загружаем комментарии…").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if comments.isEmpty {
                    ContentUnavailableView("Комментариев пока нет", systemImage: "text.bubble")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(comments) { comment in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(comment.authorID == session.userID ? "Вы" : String(comment.authorID.uuidString.prefix(8)))
                                .font(.caption.bold()).foregroundStyle(.secondary)
                            Text(comment.body)
                        }
                        .listRowBackground(Color.clear)
                    }
                    .listStyle(.plain)
                }

                if let errorMessage {
                    Text(errorMessage).font(.caption).foregroundStyle(.red).padding(.horizontal)
                }
                HStack(spacing: 10) {
                    TextField("Добавить комментарий…", text: $draft, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(1...4)
                    Button {
                        Task { await sendComment() }
                    } label: {
                        if isSending { ProgressView() } else { Image(systemName: "arrow.up.circle.fill").font(.system(size: 30)) }
                    }
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSending)
                }
                .padding()
            }
            .navigationTitle("Комментарии")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
            .task { await loadComments() }
        }
    }

    private func loadComments() async {
        isLoading = true
        defer { isLoading = false }
        do {
            comments = try await backend.fetchComments(postID: post.id, accessToken: session.accessToken)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func sendComment() async {
        isSending = true
        defer { isSending = false }
        do {
            let created = try await backend.addComment(postID: post.id, authorID: session.userID, body: draft, accessToken: session.accessToken)
            comments.append(created)
            draft = ""
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
