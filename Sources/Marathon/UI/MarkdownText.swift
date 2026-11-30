import SwiftUI
import UIKit

/// The Markdown the broker and Claude write: paragraphs with inline styling,
/// headings, lists, and fenced code blocks shown verbatim in a monospaced box.
struct MarkdownText: View {
    let source: String
    init(_ source: String) { self.source = source }

    enum Block: Hashable {
        case paragraph(String)
        case heading(Int, String)
        case code(String, String) // language, body
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(Self.blocks(source).enumerated()), id: \.offset) { _, b in
                switch b {
                case .paragraph(let s):
                    Text(Self.inline(s)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                case .heading(let level, let s):
                    Text(Self.inline(s)).font(level <= 2 ? .headline : .subheadline.weight(.semibold))
                case .code(let lang, let s):
                    CodeBlock(code: s, language: lang)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func inline(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace,
                                                            failurePolicy: .returnPartiallyParsedIfPossible)))
            ?? AttributedString(s)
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
            // List items keep their own lines; "- " becomes a bullet.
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

struct CodeBlock: View {
    var code: String
    var language: String = ""
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language.isEmpty ? "code" : language).font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Button {
                    UIPasteboard.general.string = code
                    copied = true
                    Haptics.selection()
                } label: {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc").font(.caption)
                }
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, 10).padding(.top, 6)
            ScrollView(.horizontal, showsIndicators: true) {
                Text(code)
                    .font(.system(.footnote, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(10)
            }
        }
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
    }
}
