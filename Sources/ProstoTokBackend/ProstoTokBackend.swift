import Foundation

public struct SupabaseConfiguration: Sendable {
    public let projectURL: URL
    public let anonKey: String
    public init?(projectURL: String, anonKey: String) {
        guard let url = URL(string: projectURL), url.scheme == "https",
              !anonKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        self.projectURL = url
        self.anonKey = anonKey
    }
}

public struct ProstoTokAuthSession: Decodable, Sendable {
    public let accessToken: String
    public let refreshToken: String?
    public let user: AuthUser
    enum CodingKeys: String, CodingKey { case accessToken = "access_token"; case refreshToken = "refresh_token"; case user }
    public struct AuthUser: Decodable, Sendable {
        public let id: UUID
        public let email: String?
    }
}

public struct ProstoTokPost: Decodable, Identifiable, Sendable {
    public let id: UUID
    public let authorID: UUID
    public let caption: String
    public let mediaURL: URL
    public let mediaType: String
    public let createdAt: Date
    enum CodingKeys: String, CodingKey {
        case id, caption
        case authorID = "author_id"
        case mediaURL = "media_url"
        case mediaType = "media_type"
        case createdAt = "created_at"
    }
}



public struct ProstoTokProfile: Decodable, Identifiable, Sendable {
    public let id: UUID
    public let username: String
    public let displayName: String
    public let bio: String
    public let avatarURL: URL?
    public let createdAt: Date
    enum CodingKeys: String, CodingKey {
        case id, username, bio
        case displayName = "display_name"
        case avatarURL = "avatar_url"
        case createdAt = "created_at"
    }
}

private struct FollowRow: Decodable {
    let followerID: UUID
    let followedID: UUID
    enum CodingKeys: String, CodingKey {
        case followerID = "follower_id"
        case followedID = "followed_id"
    }
}

public struct ProstoTokComment: Decodable, Identifiable, Sendable {
    public let id: UUID
    public let postID: UUID
    public let authorID: UUID
    public let body: String
    public let createdAt: Date
    enum CodingKeys: String, CodingKey {
        case id, body
        case postID = "post_id"
        case authorID = "author_id"
        case createdAt = "created_at"
    }
}

private struct LikeRow: Decodable {
    let userID: UUID
    enum CodingKeys: String, CodingKey { case userID = "user_id" }
}
private struct EmptyResponse: Decodable {}

private struct StorageUploadResponse: Decodable { let Key: String? }

/// Supabase Auth + PostgREST + Storage adapter. The anon key is public; database RLS is mandatory.
public struct ProstoTokBackend: Sendable {
    private let configuration: SupabaseConfiguration
    private let session: URLSession
    public init(configuration: SupabaseConfiguration, session: URLSession = .shared) {
        self.configuration = configuration
        self.session = session
    }

    public func signUp(email: String, password: String, username: String) async throws -> ProstoTokAuthSession {
        var request = makeRequest(path: "auth/v1/signup", method: "POST")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "email": email, "password": password,
            "data": ["username": username, "display_name": username]
        ])
        return try await send(request)
    }

    public func signIn(email: String, password: String) async throws -> ProstoTokAuthSession {
        var request = makeRequest(path: "auth/v1/token?grant_type=password", method: "POST")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["email": email, "password": password])
        return try await send(request)
    }

    public func fetchLatestPosts(accessToken: String, limit: Int = 30) async throws -> [ProstoTokPost] {
        var request = makeRequest(
            path: "rest/v1/posts?select=id,author_id,caption,media_url,media_type,created_at&order=created_at.desc&limit=\(min(max(limit, 1), 100))",
            method: "GET"
        )
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        return try await send(request)
    }



    public func fetchPostsByAuthor(userID: UUID, accessToken: String, limit: Int = 100) async throws -> [ProstoTokPost] {
        let request = authorizedRequest(path: "rest/v1/posts?select=id,author_id,caption,media_url,media_type,created_at&author_id=eq.\(userID.uuidString)&order=created_at.desc&limit=\(min(max(limit, 1), 100))", method: "GET", accessToken: accessToken)
        return try await send(request)
    }

    public func fetchPostsByAuthors(userIDs: [UUID], accessToken: String, limit: Int = 100) async throws -> [ProstoTokPost] {
        let uniqueIDs = Array(Set(userIDs)).prefix(100)
        guard !uniqueIDs.isEmpty else { return [] }
        let authorFilter = uniqueIDs.map { $0.uuidString }.joined(separator: ",")
        let request = authorizedRequest(
            path: "rest/v1/posts?select=id,author_id,caption,media_url,media_type,created_at&author_id=in.(\(authorFilter))&order=created_at.desc&limit=\(min(max(limit, 1), 100))",
            method: "GET",
            accessToken: accessToken
        )
        return try await send(request)
    }

    public func fetchLikeUserIDs(postID: UUID, accessToken: String) async throws -> [UUID] {
        let request = authorizedRequest(path: "rest/v1/likes?select=user_id&post_id=eq.\(postID.uuidString)", method: "GET", accessToken: accessToken)
        let rows: [LikeRow] = try await send(request)
        return rows.map(\.userID)
    }

    public func setLike(postID: UUID, userID: UUID, isLiked: Bool, accessToken: String) async throws {
        if isLiked {
            var request = authorizedRequest(path: "rest/v1/likes", method: "POST", accessToken: accessToken)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("return=representation", forHTTPHeaderField: "Prefer")
            request.httpBody = try JSONSerialization.data(withJSONObject: ["post_id": postID.uuidString, "user_id": userID.uuidString])
            let _: [LikeRow] = try await send(request)
        } else {
            var request = authorizedRequest(path: "rest/v1/likes?post_id=eq.\(postID.uuidString)&user_id=eq.\(userID.uuidString)", method: "DELETE", accessToken: accessToken)
            request.setValue("return=representation", forHTTPHeaderField: "Prefer")
            let _: [LikeRow] = try await send(request)
        }
    }

    public func fetchComments(postID: UUID, accessToken: String) async throws -> [ProstoTokComment] {
        let request = authorizedRequest(path: "rest/v1/comments?select=id,post_id,author_id,body,created_at&post_id=eq.\(postID.uuidString)&order=created_at.asc", method: "GET", accessToken: accessToken)
        return try await send(request)
    }

    public func addComment(postID: UUID, authorID: UUID, body: String, accessToken: String) async throws -> ProstoTokComment {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 1000 else { throw BackendError.invalidInput }
        var request = authorizedRequest(path: "rest/v1/comments?select=id,post_id,author_id,body,created_at", method: "POST", accessToken: accessToken)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("return=representation", forHTTPHeaderField: "Prefer")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["post_id": postID.uuidString, "author_id": authorID.uuidString, "body": trimmed])
        let result: [ProstoTokComment] = try await send(request)
        guard let comment = result.first else { throw BackendError.invalidResponse }
        return comment
    }


    public func fetchProfile(userID: UUID, accessToken: String) async throws -> ProstoTokProfile {
        let request = authorizedRequest(path: "rest/v1/profiles?select=id,username,display_name,bio,avatar_url,created_at&id=eq.\(userID.uuidString)&limit=1", method: "GET", accessToken: accessToken)
        let rows: [ProstoTokProfile] = try await send(request)
        guard let profile = rows.first else { throw BackendError.invalidResponse }
        return profile
    }

    public func searchProfiles(query: String, accessToken: String, limit: Int = 25) async throws -> [ProstoTokProfile] {
        let term = String(query.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }.prefix(24))
        guard !term.isEmpty else { return [] }
        let request = authorizedRequest(path: "rest/v1/profiles?select=id,username,display_name,bio,avatar_url,created_at&username=ilike.*\(term)*&order=username.asc&limit=\(min(max(limit, 1), 50))", method: "GET", accessToken: accessToken)
        return try await send(request)
    }

    public func fetchFollowedIDs(userID: UUID, accessToken: String) async throws -> [UUID] {
        let request = authorizedRequest(path: "rest/v1/follows?select=follower_id,followed_id&follower_id=eq.\(userID.uuidString)", method: "GET", accessToken: accessToken)
        let rows: [FollowRow] = try await send(request)
        return rows.map(\.followedID)
    }

    public func fetchFollowerIDs(userID: UUID, accessToken: String) async throws -> [UUID] {
        let request = authorizedRequest(path: "rest/v1/follows?select=follower_id,followed_id&followed_id=eq.\(userID.uuidString)", method: "GET", accessToken: accessToken)
        let rows: [FollowRow] = try await send(request)
        return rows.map(\.followerID)
    }

    public func setFollow(followerID: UUID, followedID: UUID, isFollowing: Bool, accessToken: String) async throws {
        guard followerID != followedID else { throw BackendError.invalidInput }
        if isFollowing {
            var request = authorizedRequest(path: "rest/v1/follows", method: "POST", accessToken: accessToken)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("return=representation", forHTTPHeaderField: "Prefer")
            request.httpBody = try JSONSerialization.data(withJSONObject: ["follower_id": followerID.uuidString, "followed_id": followedID.uuidString])
            let _: [FollowRow] = try await send(request)
        } else {
            var request = authorizedRequest(path: "rest/v1/follows?follower_id=eq.\(followerID.uuidString)&followed_id=eq.\(followedID.uuidString)", method: "DELETE", accessToken: accessToken)
            request.setValue("return=representation", forHTTPHeaderField: "Prefer")
            let _: [FollowRow] = try await send(request)
        }
    }

    public func updateProfile(userID: UUID, displayName: String, bio: String, accessToken: String) async throws {
        let name = String(displayName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        let description = String(bio.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160))
        var request = authorizedRequest(path: "rest/v1/profiles?id=eq.\(userID.uuidString)", method: "PATCH", accessToken: accessToken)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("return=representation", forHTTPHeaderField: "Prefer")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["display_name": name, "bio": description])
        let _: [ProstoTokProfile] = try await send(request)
    }

    private func authorizedRequest(path: String, method: String, accessToken: String) -> URLRequest {
        var request = makeRequest(path: path, method: method)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        return request
    }

    public func uploadMedia(data: Data, fileName: String, contentType: String, userID: UUID, accessToken: String) async throws -> URL {
        let safeName = fileName.replacingOccurrences(of: "/", with: "_")
        let objectPath = "\(userID.uuidString)/\(UUID().uuidString)-\(safeName)"
        var request = makeRequest(path: "storage/v1/object/post-media/\(objectPath)", method: "POST")
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.setValue("true", forHTTPHeaderField: "x-upsert")
        request.httpBody = data
        let _: StorageUploadResponse = try await send(request)
        return configuration.projectURL.appending(path: "storage/v1/object/public/post-media/\(objectPath)")
    }

    public func createPost(caption: String, mediaURL: URL, mediaType: String, userID: UUID, accessToken: String) async throws -> ProstoTokPost {
        var request = makeRequest(path: "rest/v1/posts?select=id,author_id,caption,media_url,media_type,created_at", method: "POST")
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("return=representation", forHTTPHeaderField: "Prefer")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "author_id": userID.uuidString,
            "caption": caption,
            "media_url": mediaURL.absoluteString,
            "media_type": mediaType
        ])
        let result: [ProstoTokPost] = try await send(request)
        guard let post = result.first else { throw BackendError.invalidResponse }
        return post
    }

    private func makeRequest(path: String, method: String) -> URLRequest {
        var request = URLRequest(url: configuration.projectURL.appending(path: path))
        request.httpMethod = method
        request.setValue(configuration.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    private func send<T: Decodable>(_ request: URLRequest) async throws -> T {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw BackendError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw BackendError.requestFailed(status: http.statusCode, message: String(data: data, encoding: .utf8) ?? "Unknown backend error")
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(T.self, from: data)
    }
}

public enum BackendError: Error, LocalizedError, Sendable {
    case invalidResponse
    case invalidInput
    case requestFailed(status: Int, message: String)
    public var errorDescription: String? {
        switch self {
        case .invalidResponse: return "The server returned an invalid response."
        case .invalidInput: return "Комментарий должен содержать от 1 до 1000 символов."
        case let .requestFailed(status, message): return "Backend request failed (HTTP \(status)): \(message)"
        }
    }
}
