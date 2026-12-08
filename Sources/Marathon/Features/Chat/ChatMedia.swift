import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// Pictures and files in a conversation, as the web UI shows them
// (chatmedia.jsx, lib/uploads.js): the screenshots tools return and the
// pictures you pasted, small under their step or message; the files a message
// names ("Attached: <path>") as chips that open in the file viewer; and the
// files you attach on the phone, uploaded at once (`POST /api/chat/upload`).

// MARK: - Pictures

/// Loads a picture of a conversation (`GET /api/chat/image`) with the app's
/// sign-in; `AsyncImage` cannot send the Bearer header. Kept in memory.
@MainActor
enum ChatPictures {
    private static let cache = NSCache<NSString, UIImage>()

    static func load(_ client: BrokerClient?, agent: String, session: String, ref: String) async -> UIImage? {
        let key = "\(agent)/\(session)/\(ref)" as NSString
        if let img = cache.object(forKey: key) { return img }
        guard let client,
              let data = try? await client.data("GET", "/api/chat/image", query: ["agent": agent, "session": session, "ref": ref]),
              let img = UIImage(data: data) else { return nil }
        cache.setObject(img, forKey: key)
        return img
    }
}

struct ChatPicture: Identifiable, Hashable {
    var ref: String
    var caption: String
    var id: String { ref }
}

/// Small pictures in a row; a tap opens one large.
struct ChatPictureStrip: View {
    var agent: String
    var session: String
    var pictures: [ChatPicture]
    var label = "Screenshot"
    @State private var open: ChatPicture?

    var body: some View {
        if !pictures.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Dateo.space2) {
                    ForEach(pictures) { p in
                        Button { open = p } label: {
                            ChatThumb(agent: agent, session: session, ref: p.ref)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(p.caption.isEmpty ? label : "\(label): \(p.caption)")
                    }
                }
            }
            .sheet(item: $open) { p in PictureViewer(agent: agent, session: session, picture: p) }
        }
    }
}

private struct ChatThumb: View {
    @Environment(AppModel.self) private var model
    var agent: String
    var session: String
    var ref: String
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if failed {
                IconView(.image, size: 20).foregroundStyle(Theme.fgSubtle)
            } else {
                IconView(.loaderCircle, size: 16, spinning: true).foregroundStyle(Theme.fgSubtle)
            }
        }
        .frame(width: 96, height: 72)
        .background(Theme.bgSubtle)
        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusMd))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd).stroke(Theme.border, lineWidth: 1))
        .task(id: ref) {
            image = await ChatPictures.load(model.client, agent: agent, session: session, ref: ref)
            failed = image == nil
        }
    }
}

/// One picture, as large as the screen allows; pinch to zoom, share it.
struct PictureViewer: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var agent: String
    var session: String
    var picture: ChatPicture
    @State private var image: UIImage?
    @State private var failed = false
    @State private var scale: CGFloat = 1

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.bgSunken.ignoresSafeArea()
                if let image {
                    ScrollView([.horizontal, .vertical]) {
                        Image(uiImage: image).resizable().scaledToFit()
                            .frame(width: UIScreen.main.bounds.width * scale)
                    }
                    .gesture(MagnificationGesture().onChanged { scale = min(max($0, 1), 5) })
                    .accessibilityLabel(picture.caption)
                } else if failed {
                    EmptyState(icon: .image, title: "No picture",
                               message: "The agent did not send this picture. It may be from before the stack kept pictures.")
                } else {
                    LoadingSkeleton(rows: 1)
                }
            }
            .navigationTitle(picture.caption.isEmpty ? "Picture" : picture.caption)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }.noGlass()
                if let image {
                    ToolbarItem(placement: .topBarTrailing) {
                        ShareLink(item: Image(uiImage: image), preview: SharePreview(picture.caption, image: Image(uiImage: image))) {
                            IconView(.share, size: 20)
                        }
                        .accessibilityLabel("Share")
                    }.noGlass()
                    // Pinch is a shortcut: the same zoom with buttons (Mobile 4.3).
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button("Zoom out") { scale = max(1, scale / 1.5) }.disabled(scale <= 1)
                        Spacer()
                        Button("Fit") { scale = 1 }.disabled(scale == 1)
                        Spacer()
                        Button("Zoom in") { scale = min(5, scale * 1.5) }.disabled(scale >= 5)
                    }.noGlass()
                }
            }
            .dateoScreen()
        }
        .task {
            image = await ChatPictures.load(model.client, agent: agent, session: session, ref: picture.ref)
            failed = image == nil
        }
    }
}

// MARK: - Files named in a message

enum Attachments {
    static let maxBytes = 20 * 1024 * 1024
    static let maxBytesWords = "20 MB"
    static let maxFiles = 10

    struct Named: Hashable { var path: String; var name: String }

    /// The text, then one "Attached: <path>" line per file.
    static func compose(_ text: String, paths: [String]) -> String {
        let lines = paths.map { "Attached: \($0)" }
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if lines.isEmpty { return body }
        return body.isEmpty ? lines.joined(separator: "\n") : body + "\n\n" + lines.joined(separator: "\n")
    }

    /// A sent message's text and the files it names.
    static func split(_ message: String) -> (text: String, files: [Named]) {
        var files: [Named] = []
        var kept: [Substring] = []
        for line in message.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.hasPrefix("Attached: /") {
                let path = String(line.dropFirst("Attached: ".count))
                files.append(Named(path: path, name: (path as NSString).lastPathComponent))
            } else {
                kept.append(line)
            }
        }
        return (kept.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines), files)
    }
}

/// The files a message names, as chips that open in the file viewer.
struct AttachedFileChips: View {
    var agent: String
    var files: [Attachments.Named]

    var body: some View {
        FlowLayout(spacing: Dateo.space2) {
            ForEach(files, id: \.self) { f in
                NavigationLink { FileViewer(agent: agent, path: f.path) } label: {
                    // The chip keeps its visible size; its hit area reaches `target-touch`.
                    HStack(spacing: Dateo.space1) {
                        IconView(.paperclip, size: 14)
                        Text(f.name).dateoText(.caption).lineLimit(1)
                    }
                    .padding(.horizontal, Dateo.space2).padding(.vertical, Dateo.space1)
                    .foregroundStyle(Theme.fg)
                    .background(Theme.bgSurface, in: RoundedRectangle(cornerRadius: Theme.radiusSm))
                    .overlay(RoundedRectangle(cornerRadius: Theme.radiusSm).stroke(Theme.border, lineWidth: 1))
                    .frame(minHeight: Theme.targetTouch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Attached file \(f.name)")
            }
        }
    }
}

// MARK: - Attaching on the phone

/// A file being attached to the next message: uploading, uploaded (its path in
/// the agent) or failed.
struct Attachment: Identifiable, Hashable {
    let id = UUID()
    var name: String
    var bytes: Int
    var path: String?
    var error: String?
    var isImage: Bool
}

/// The upload answer: where the agent's relay saved the file.
struct UploadResult: Decodable, Sendable {
    var path: String
    var name: String?
    var bytes: Int?
}

/// The camera, for a photo to attach (UIImagePickerController).
struct CameraPicker: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    var onPhoto: (UIImage) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.delegate = context.coordinator
        return c
    }

    func updateUIViewController(_ c: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.onPhoto(img) }
            parent.isPresented = false
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.isPresented = false }
    }
}

/// The chips of the files attached to the draft, each removable.
struct AttachmentChips: View {
    var items: [Attachment]
    var onRemove: (Attachment) -> Void

    var body: some View {
        FlowLayout(spacing: Dateo.space2) {
            ForEach(items) { a in
                HStack(spacing: Dateo.space1) {
                    if a.error != nil {
                        IconView(.triangleAlert, size: 14).foregroundStyle(Theme.danger)
                    } else if a.path == nil {
                        IconView(.loaderCircle, size: 14, spinning: true).foregroundStyle(Theme.brand)
                    } else {
                        IconView(a.isImage ? .image : .file, size: 14).foregroundStyle(Theme.fgMuted)
                    }
                    Text(a.name).dateoText(.caption).foregroundStyle(Theme.fg).lineLimit(1)
                    Button { onRemove(a) } label: { IconButtonLabel(icon: .x, size: 14) }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.fgMuted)
                        .accessibilityLabel("Remove \(a.name)")
                }
                .padding(.leading, Dateo.space2)
                .background(a.error != nil ? Theme.dangerSoft : Theme.bgSubtle, in: RoundedRectangle(cornerRadius: Theme.radiusMd))
                .accessibilityElement(children: .combine)
                .accessibilityValue(a.error ?? (a.path == nil ? "Uploading" : "Attached"))
            }
        }
    }
}

extension UIImage {
    /// A photo as JPEG for the agent: the agent reads JPEG, not HEIC.
    var jpegForAgent: Data? { jpegData(compressionQuality: 0.85) }
}

enum UploadNames {
    static func photo(_ n: Int = 0) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        return "photo-\(f.string(from: Date()))\(n > 0 ? "-\(n)" : "").jpg"
    }
}
