import SwiftUI
import UIKit

/// The Markdown the stack and the agents write: paragraphs with inline styling,
/// headings, lists, and fenced code blocks shown verbatim in IBM Plex Mono.
struct MarkdownText: View {
    let source: String
    init(_ source: String) { self.source = source }

    enum Block: Hashable {
        case paragraph(String)
        case heading(Int, String)
        case code(String, String) // language, body
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Dateo.space2) {
            ForEach(Array(Self.blocks(source).enumerated()), id: \.offset) { _, b in
                switch b {
                case .paragraph(let s):
                    Text(Self.inline(s)).dateoText(.body).foregroundStyle(Theme.fg)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                case .heading(let level, let s):
                    Text(Self.inline(s)).dateoText(level <= 2 ? .sectionTitle : .label).foregroundStyle(Theme.fg)
                case .code(let lang, let s):
                    CodeBlock(code: s, language: lang)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func inline(_ s: String) -> AttributedString {
        var a = (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace,
                                                                   failurePolicy: .returnPartiallyParsedIfPossible)))
            ?? AttributedString(s)
        // Inline code in Plex Mono on the sunken ground.
        typealias UI = AttributeScopes.SwiftUIAttributes
        for run in a.runs where run.inlinePresentationIntent?.contains(.code) == true {
            a[run.range][UI.FontAttribute.self] = Font.dateo(.data)
            a[run.range][UI.BackgroundColorAttribute.self] = Theme.bgSunken
        }
        for run in a.runs where run.link != nil {
            a[run.range][UI.ForegroundColorAttribute.self] = Theme.brand
        }
        return a
    }

    /// Splits Markdown into blocks; fences may be longer than three backticks
    /// (the broker lengthens them when the content has backticks).
    static func blocks(_ s: String) -> [Block] {
        var out: [Block] = []
        var para: [String] = []
        var fence: String?
        var lang = ""
        var code: [String] = []

        func flush() {
            let t = para.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { out.append(.paragraph(t)) }
            para = []
        }

        for line in s.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let f = fence {
                if trimmed.hasPrefix(f), trimmed.allSatisfy({ $0 == "`" }) {
                    out.append(.code(lang, code.joined(separator: "\n")))
                    fence = nil
                    code = []
                } else {
                    code.append(line)
                }
                continue
            }
            if trimmed.hasPrefix("```") {
                flush()
                let ticks = trimmed.prefix { $0 == "`" }
                fence = String(ticks)
                lang = String(trimmed.dropFirst(ticks.count)).trimmingCharacters(in: .whitespaces)
                continue
            }
            if trimmed.hasPrefix("#") {
                let level = trimmed.prefix { $0 == "#" }.count
                if level <= 6, trimmed.dropFirst(level).first == " " {
                    flush()
                    out.append(.heading(level, String(trimmed.dropFirst(level + 1))))
                    continue
                }
            }
            if trimmed.isEmpty { flush(); continue }
            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                para.append("• " + trimmed.dropFirst(2))
            } else {
                para.append(line)
            }
        }
        if fence != nil { out.append(.code(lang, code.joined(separator: "\n"))) }
        flush()
        return out
    }
}

/// A raw value or code: IBM Plex Mono on `bg-sunken`, with Copy.
struct CodeBlock: View {
    var code: String
    var language: String = ""
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language.isEmpty ? "Code" : Format.sentence(language)).dateoText(.caption).foregroundStyle(Theme.fgSubtle)
                Spacer()
                Button {
                    UIPasteboard.general.string = code
                    copied = true
                    Haptics.selection()
                } label: {
                    HStack(spacing: Dateo.space1) {
                        IconView(copied ? .check : .copy, size: 16)
                        Text(copied ? "Copied" : "Copy").dateoText(.label)
                    }
                    .frame(minWidth: Theme.targetTouch, minHeight: Theme.targetTouch)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.fgMuted)
            }
            .padding(.horizontal, Dateo.space3)
            ScrollView(.horizontal, showsIndicators: true) {
                Text(code)
                    .dateoText(.data)
                    .foregroundStyle(Theme.fg)
                    .textSelection(.enabled)
                    .padding(.horizontal, Dateo.space3)
                    .padding(.bottom, Dateo.space3)
            }
        }
        .background(Theme.bgSunken, in: RoundedRectangle(cornerRadius: Theme.radiusMd))
    }
}
