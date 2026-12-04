import SwiftUI
import ProstoTokBackend

struct SearchProfilesView: View {
    let backend: ProstoTokBackend
    let session: AccountSession
    @State private var query = ""
    @State private var results: [ProstoTokProfile] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
                ForEach(results) { profile in
                    NavigationLink {
                        PublicProfileView(backend: backend, session: session, userID: profile.id)
                    } label: {
                        HStack(spacing: 12) {
                            profileAvatar(profile)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(profile.displayName.isEmpty ? profile.username : profile.displayName)
                                    .font(.headline)
                                Text("@\(profile.username)").font(.caption).foregroundStyle(.secondary)
                                if !profile.bio.isEmpty {
                                    Text(profile.bio).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                        }
                    }
                }
            }
            .overlay {
                if isLoading { ProgressView() }
                else if query.isEmpty && results.isEmpty {
                    ContentUnavailableView("Найти людей", systemImage: "magnifyingglass", description: Text("Введи имя пользователя для поиска."))
                } else if !isLoading && !query.isEmpty && results.isEmpty && errorMessage == nil {
                    ContentUnavailableView("Ничего не найдено", systemImage: "person.crop.circle.badge.questionmark")
                }
            }
            .searchable(text: $query, prompt: "Имя пользователя")
            .onSubmit(of: .search) { Task { await search() } }
            .onChange(of: query) { _, value in
                if value.isEmpty { results = []; errorMessage = nil }
            }
            .navigationTitle("Поиск")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Task { await search() } } label: { Image(systemName: "magnifyingglass") }
                        .disabled(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLoading)
                }
            }
        }
    }

    private func search() async {
        isLoading = true
        defer { isLoading = false }
        do {
            results = try await backend.searchProfiles(query: query, accessToken: session.accessToken)
            errorMessage = nil
        } catch { errorMessage = error.localizedDescription }
    }
}

struct PublicProfileView: View {
    let backend: ProstoTokBackend
    let session: AccountSession
    let userID: UUID
    @State private var profile: ProstoTokProfile?
    @State private var isFollowing = false
    @State private var followerCount = 0
    @State private var followingCount = 0
    @State private var posts: [ProstoTokPost] = []
    @State private var isLoading = true
    @State private var isUpdatingFollow = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if isLoading {
                ProgressView("Загружаем профиль…")
            } else if let profile {
                profileContent(profile)
            } else {
                ContentUnavailableView("Профиль недоступен", systemImage: "person.crop.circle.badge.exclamationmark",
                                       description: Text(errorMessage ?? "Не удалось загрузить профиль."))
            }
        }
        .navigationTitle(profile?.username ?? "Профиль")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    @ViewBuilder
    private func profileContent(_ profile: ProstoTokProfile) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                profileAvatar(profile, size: 88)
                Text(profile.displayName.isEmpty ? profile.username : profile.displayName)
                    .font(.title2.bold())
                Text("@\(profile.username)").foregroundStyle(.secondary)
                HStack(spacing: 28) {
                    countView("Публикации", value: posts.count)
                    countView("Подписчики", value: followerCount)
                    countView("Подписки", value: followingCount)
                }
                if !profile.bio.isEmpty {
                    Text(profile.bio).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal)
                }
                if userID != session.userID {
                    Button {
                        Task { await toggleFollow() }
                    } label: {
                        HStack {
                            if isUpdatingFollow { ProgressView() }
                            Text(isFollowing ? "Вы подписаны" : "Подписаться")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isUpdatingFollow)
                    .padding(.horizontal)
                }
                if let errorMessage {
                    Text(errorMessage).font(.caption).foregroundStyle(.red)
                }
                Group {
                    if posts.isEmpty {
                        ContentUnavailableView("Пока нет публикаций", systemImage: "square.grid.3x3")
                    } else {
                        ForEach(posts) { ProfilePostRow(post: $0) }
                    }
                }
                .padding(.horizontal)
                .padding(.top, 12)
            }
            .padding(.top, 28)
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let loadedProfile = backend.fetchProfile(userID: userID, accessToken: session.accessToken)
            async let followers = backend.fetchFollowerIDs(userID: userID, accessToken: session.accessToken)
            async let following = backend.fetchFollowedIDs(userID: userID, accessToken: session.accessToken)
            async let userPosts = backend.fetchPostsByAuthor(userID: userID, accessToken: session.accessToken)
            profile = try await loadedProfile
            followerCount = try await followers.count
            followingCount = try await following.count
            posts = try await userPosts
            if userID != session.userID {
                isFollowing = try await backend.fetchFollowedIDs(userID: session.userID, accessToken: session.accessToken).contains(userID)
            }
            errorMessage = nil
        } catch { errorMessage = error.localizedDescription }
    }

    private func toggleFollow() async {
        isUpdatingFollow = true
        defer { isUpdatingFollow = false }
        let newValue = !isFollowing
        do {
            try await backend.setFollow(followerID: session.userID, followedID: userID, isFollowing: newValue, accessToken: session.accessToken)
            isFollowing = newValue
            followerCount += newValue ? 1 : -1
            errorMessage = nil
        } catch { errorMessage = error.localizedDescription }
    }
}

struct MyProfileView: View {
    let backend: ProstoTokBackend
    let session: AccountSession
    let onSignOut: () -> Void
    @State private var profile: ProstoTokProfile?
    @State private var followerCount = 0
    @State private var followingCount = 0
    @State private var posts: [ProstoTokPost] = []
    @State private var showingEditor = false
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                if isLoading { ProgressView("Загружаем профиль…") }
                else if let profile {
                    ScrollView {
                        VStack(spacing: 16) {
                            profileAvatar(profile, size: 88)
                            Text(profile.displayName.isEmpty ? profile.username : profile.displayName).font(.title2.bold())
                            Text("@\(profile.username)").foregroundStyle(.secondary)
                            HStack(spacing: 28) {
                                countView("Публикации", value: posts.count)
                                countView("Подписчики", value: followerCount)
                                countView("Подписки", value: followingCount)
                            }
                            if !profile.bio.isEmpty {
                                Text(profile.bio).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal)
                            }
                            Button("Редактировать профиль") { showingEditor = true }
                                .buttonStyle(.bordered)
                            if let errorMessage { Text(errorMessage).font(.caption).foregroundStyle(.red) }
                            Group {
                                if posts.isEmpty {
                                    ContentUnavailableView("Публикаций пока нет", systemImage: "square.grid.3x3")
                                } else {
                                    ForEach(posts) { ProfilePostRow(post: $0) }
                                }
                            }
                            .padding(.horizontal)
                            .padding(.top, 12)
                        }
                        .padding(.top, 28)
                    }
                } else {
                    ContentUnavailableView("Профиль недоступен", systemImage: "person.crop.circle.badge.exclamationmark",
                                           description: Text(errorMessage ?? "Не удалось загрузить профиль."))
                }
            }
            .navigationTitle("Профиль")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Выйти", role: .destructive, action: onSignOut)
                }
            }
            .task { await load() }
            .sheet(isPresented: $showingEditor) {
                if let profile {
                    EditProfileSheet(backend: backend, session: session, profile: profile) {
                        Task { await load() }
                    }
                }
            }
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let loadedProfile = backend.fetchProfile(userID: session.userID, accessToken: session.accessToken)
            async let followers = backend.fetchFollowerIDs(userID: session.userID, accessToken: session.accessToken)
            async let following = backend.fetchFollowedIDs(userID: session.userID, accessToken: session.accessToken)
            async let userPosts = backend.fetchPostsByAuthor(userID: session.userID, accessToken: session.accessToken)
            profile = try await loadedProfile
            followerCount = try await followers.count
            followingCount = try await following.count
            posts = try await userPosts
            errorMessage = nil
        } catch { errorMessage = error.localizedDescription }
    }
}

private struct EditProfileSheet: View {
    let backend: ProstoTokBackend
    let session: AccountSession
    let profile: ProstoTokProfile
    let onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var displayName: String
    @State private var bio: String
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(backend: ProstoTokBackend, session: AccountSession, profile: ProstoTokProfile, onSaved: @escaping () -> Void) {
        self.backend = backend
        self.session = session
        self.profile = profile
        self.onSaved = onSaved
        _displayName = State(initialValue: profile.displayName)
        _bio = State(initialValue: profile.bio)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Профиль") {
                    TextField("Имя", text: $displayName)
                        .onChange(of: displayName) { _, value in displayName = String(value.prefix(40)) }
                    TextField("О себе", text: $bio, axis: .vertical)
                        .lineLimit(3...5)
                        .onChange(of: bio) { _, value in bio = String(value.prefix(160)) }
                    Text("\(bio.count)/160").font(.caption).foregroundStyle(.secondary)
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .navigationTitle("Редактировать")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") { Task { await save() } }.disabled(isSaving)
                }
            }
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await backend.updateProfile(userID: session.userID, displayName: displayName, bio: bio, accessToken: session.accessToken)
            onSaved()
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }
}


private struct ProfilePostRow: View {
    let post: ProstoTokPost

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 8)
                .fill(.gray.opacity(0.2))
                .frame(width: 56, height: 68)
                .overlay {
                    Image(systemName: post.mediaType == "video" ? "play.rectangle.fill" : "photo")
                        .font(.title3)
                }
            VStack(alignment: .leading, spacing: 5) {
                Text(post.caption.isEmpty ? (post.mediaType == "video" ? "Видео" : "Фото") : post.caption)
                    .lineLimit(2)
                Text(post.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(10)
        .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
    }
}

@ViewBuilder
private func profileAvatar(_ profile: ProstoTokProfile, size: CGFloat = 48) -> some View {
    if let url = profile.avatarURL {
        AsyncImage(url: url) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Circle().fill(.gray.opacity(0.25)).overlay(Image(systemName: "person.fill"))
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    } else {
        Circle().fill(.gray.opacity(0.25))
            .frame(width: size, height: size)
            .overlay(Image(systemName: "person.fill").font(.system(size: size * 0.42)))
    }
}

@ViewBuilder
private func countView(_ title: String, value: Int) -> some View {
    VStack(spacing: 4) {
        Text(value.formatted()).font(.headline.monospacedDigit())
        Text(title).font(.caption).foregroundStyle(.secondary)
    }
}
