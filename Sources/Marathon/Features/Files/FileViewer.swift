import SwiftUI
import UIKit
import WebKit

/// A file of an agent (`GET /api/file`, read by the stack's host worker), as
/// the web UI's file viewer shows it: a picture as a picture; Markdown and HTML
/// with a Preview | Code switch (Markdown as a document, HTML as a page from
/// its signed `/files/…` link, without the app's sign-in); anything else as
/// numbered lines. A line number scrolls there and opens Code.
struct FileViewer: View {
    @Environment(AppModel.self) private var model
    let agent: String
    let path: String
    var line: Int? = nil

    enum Mode: String, CaseIterable { case preview = "Preview", code = "Code" }

    @State private var text: String?
    @State private var image: UIImage?
    @State private var pageURL: URL?
    @State private var error: String?
    @State private var mode: Mode = .preview
    @State private var loaded = false

    private var ext: String { (path as NSString).pathExtension.lowercased() }
    private var isMarkdown: Bool { ["md", "markdown", "mdx"].contains(ext) }
    private var isHTML: Bool { ["html", "htm"].contains(ext) }
    private var hasPreview: Bool { isMarkdown || (isHTML && pageURL != nil) }

    var body: some View {
        VStack(spacing: 0) {
            if hasPreview, text != nil {
                Picker("View", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, Theme.space(4)).padding(.vertical, Theme.space(2))
                .background(Theme.bgSurface)
                .overlay(alignment: .bottom) { Rectangle().fill(Theme.border).frame(height: 1) }
            }
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.bgPage)
        .navigationTitle((path as NSString).lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { UIPasteboard.general.string = path } label: { Label("Copy the path", lucide: .copy) }
                    if let text { ShareLink(item: text) { Label("Share the text", lucide: .externalLink) } }
                    if let pageURL { Link(destination: pageURL) { Label("Open page", lucide: .globe) } }
                } label: { IconView(.ellipsis, size: 20).frame(width: 36, height: 32).contentShape(Rectangle()) }
                .accessibilityLabel("File actions")
            }
        }
        .dateoScreen()
        .task(id: path) { await load() }
    }

    @ViewBuilder private var content: some View {
        if let error {
            EmptyState(icon: .fileText, title: "This file cannot be shown", message: error)
        } else if let image {
            ScrollView([.horizontal, .vertical]) { Image(uiImage: image).resizable().scaledToFit().padding(Theme.space(4)) }
        } else if let text {
            if hasPreview, mode == .preview {
                if isMarkdown {
                    ScrollView {
                        MarkdownText(text).padding(Theme.space(4)).frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else if let pageURL {
                    SandboxedPage(url: pageURL)
                }
            } else {
                NumberedLines(text: text, language: ext, line: line)
            }
        } else if !loaded {
            IconView(.loaderCircle, size: 24, spinning: true).foregroundStyle(Theme.fgMuted)
        }
    }

    private func load() async {
        guard let client = model.client else { return }
        do {
            let (data, resp) = try await client.dataWithHeaders("/api/file", query: ["agent": agent, "path": path])
            let type = resp?.value(forHTTPHeaderField: "Content-Type") ?? ""
            if type.hasPrefix("image/"), let img = UIImage(data: data) {
                image = img
            } else if type.hasPrefix("application/octet-stream") {
                error = "It is not text or a picture (\(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file))). Open it in the terminal or on the web."
            } else {
                text = String(decoding: data, as: UTF8.self)
                if let grant = resp?.value(forHTTPHeaderField: "X-Stack-File-Grant"), !grant.isEmpty {
                    pageURL = URL(string: grant, relativeTo: client.config.baseURL)?.absoluteURL
                }
            }
            if line != nil || !(isMarkdown || (isHTML && pageURL != nil)) { mode = .code }
            error = nil
        } catch let e as BrokerError {
            if e.isUnauthorized { model.sessionEnded(); return }
            switch e {
            case .http(413, _): error = "It is larger than 5 MB, more than the viewer shows."
            case .http(404, let m): error = m.isEmpty ? "The agent has no file at \(path)." : m
            default: error = e.localizedDescription
            }
        } catch {
            self.error = error.localizedDescription
        }
        loaded = true
    }
}

/// The file's lines with their numbers, in Plex Mono; long lines scroll sideways.
private struct NumberedLines: View {
    var text: String
    var language: String
    var line: Int?
    /// More lines than a phone can scroll through comfortably are cut.
    private static let limit = 5000

    var body: some View {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        let shown = lines.prefix(Self.limit)
        let width = CGFloat(String(shown.count).count) * 8 + 8
        ScrollViewReader { proxy in
            ScrollView([.vertical, .horizontal]) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.offset) { i, l in
                        HStack(alignment: .top, spacing: Theme.space(3)) {
                            Text("\(i + 1)").font(.dataSmall).foregroundStyle(Theme.fgSubtle)
                                .frame(width: width, alignment: .trailing)
                            Text(String(l).isEmpty ? " " : String(l)).font(.data).foregroundStyle(Theme.fg)
                                .fixedSize(horizontal: true, vertical: false)
                                .textSelection(.enabled)
                        }
                        .padding(.vertical, 1)
                        .background(line == i + 1 ? Theme.bgSelected : Color.clear)
                        .id(i + 1)
                    }
                    if lines.count > Self.limit {
                        Text("\(lines.count - Self.limit) more lines are not shown here.")
                            .font(.captionText).foregroundStyle(Theme.fgSubtle).padding(.top, Theme.space(3))
                    }
                }
                .padding(Theme.space(3))
            }
            .onAppear { if let line { proxy.scrollTo(line, anchor: .center) } }
        }
        .accessibilityLabel("\(language.isEmpty ? "Text" : language) file, \(lines.count) lines")
    }
}

/// An HTML page in a web view without the app's sign-in: its signed link is the
/// credential, the broker serves it with a sandbox CSP and no cookie, and the
/// view keeps no website data.
struct SandboxedPage: UIViewRepresentable {
    var url: URL

    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent()
        let v = WKWebView(frame: .zero, configuration: c)
        v.isOpaque = false
        v.load(URLRequest(url: url))
        return v
    }

    func updateUIView(_ v: WKWebView, context: Context) {
        if v.url == nil { v.load(URLRequest(url: url)) }
    }
}
