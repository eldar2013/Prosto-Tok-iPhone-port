import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import ProstoTokBackend

struct CreatePostView: View {
    let backend: ProstoTokBackend
    let session: AccountSession
    @State private var selectedMedia: PhotosPickerItem?
    @State private var caption = ""
    @State private var isUploading = false
    @State private var status: String?

    var body: some View {
        let pickerTitle = selectedMedia == nil ? "Выбрать фото или видео" : "Изменить файл"

        NavigationStack {
            Form {
                Section("Медиа") {
                    PhotosPicker(selection: $selectedMedia, matching: .any(of: [.images, .videos])) {
                        Label(pickerTitle, systemImage: "photo.on.rectangle.angled")
                    }
                    if selectedMedia != nil {
                        Label("Файл выбран", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                }
                Section("Описание") {
                    TextField("Добавить описание…", text: $caption, axis: .vertical)
                        .lineLimit(3...7)
                }
                if let status {
                    Section { Text(status).foregroundStyle(.secondary) }
                }
                Section {
                    Button {
                        Task { await publish() }
                    } label: {
                        HStack {
                            Spacer()
                            if isUploading { ProgressView() }
                            Text("Опубликовать")
                            Spacer()
                        }
                    }
                    .disabled(selectedMedia == nil || isUploading)
                }
            }
            .navigationTitle("Новая публикация")
        }
    }

    private func publish() async {
        guard let selectedMedia else { return }
        isUploading = true
        status = nil
        defer { isUploading = false }
        do {
            guard let data = try await selectedMedia.loadTransferable(type: Data.self) else {
                throw BackendError.invalidResponse
            }
            let types = selectedMedia.supportedContentTypes
            let isVideo = types.contains { $0.conforms(to: .movie) || $0.conforms(to: .video) }
            let contentType = types.first?.preferredMIMEType ?? (isVideo ? "video/mp4" : "image/jpeg")
            let ext = types.first?.preferredFilenameExtension ?? (isVideo ? "mp4" : "jpg")
            let url = try await backend.uploadMedia(
                data: data,
                fileName: "upload.\\(ext)",
                contentType: contentType,
                userID: session.userID,
                accessToken: session.accessToken
            )
            _ = try await backend.createPost(
                caption: caption,
                mediaURL: url,
                mediaType: isVideo ? "video" : "photo",
                userID: session.userID,
                accessToken: session.accessToken
            )
            status = "Публикация успешно загружена."
            caption = ""
            self.selectedMedia = nil
        } catch {
            status = error.localizedDescription
        }
    }
}
