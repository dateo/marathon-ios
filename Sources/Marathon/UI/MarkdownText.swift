import SwiftUI
import UIKit

/// The Markdown the stack and the agents write (`Markdown.parse`), laid out for
/// a phone: text and lists wrap, tables fit their columns to the screen, code
/// scrolls sideways in IBM Plex Mono, and ```mermaid fences are diagrams.
struct MarkdownText: View {
    let source: String
    init(_ source: String) { self.source = source }

    var body: some View {
        MarkdownBlocks(blocks: Markdown.parse(source))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    static func inline(_ s: String) -> AttributedString {
        var a = (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace,
                                                                   failurePolicy: .returnPartiallyParsedIfPossible)))
            ?? AttributedString(s)
        if a.runs.contains(where: { $0.inlinePresentationIntent?.contains(.inlineHTML) == true }) {
            var text = AttributedString()
            for run in a.runs {
                if run.inlinePresentationIntent?.contains(.inlineHTML) == true {
                    text.append(AttributedString(Markdown.plainHTML(String(a[run.range].characters))))
                } else {
                    text.append(a[run.range])
                }
            }
            a = text
        }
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

    /// Markdown as plain text for a line or two in a list: no marks, no table rows.
    static func preview(_ s: String) -> String {
        func text(_ blocks: [Markdown.Block]) -> [String] {
            blocks.flatMap { b -> [String] in
                switch b {
                case .paragraph(let s), .heading(_, let s): return [String(inline(s).characters)]
                case .code(let lang, let s): return [lang.lowercased() == "mermaid" ? "Diagram" : s]
                case .quote(let q): return text(q)
                case .list(let items): return items.flatMap { text($0.blocks) }
                case .table(let t): return [t.header.map { String(inline($0).characters) }.filter { !$0.isEmpty }.joined(separator: ", ")]
                case .rule: return []
                }
            }
        }
        return text(Markdown.parse(s)).filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

/// Blocks under each other; lists and quotes hold blocks of their own.
private struct MarkdownBlocks: View {
    var blocks: [Markdown.Block]
    var muted = false

    var body: some View {
        VStack(alignment: .leading, spacing: Dateo.space3) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { i, b in
                switch b {
                case .paragraph(let s):
                    let a = MarkdownText.inline(s)
                    // A paragraph of only HTML tags has nothing to show.
                    if a.characters.contains(where: { !$0.isWhitespace }) {
                        Text(a).dateoText(.body).foregroundStyle(muted ? Theme.fgMuted : Theme.fg)
                            .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    }
                case .heading(let level, let s):
                    heading(level, MarkdownText.inline(s))
                        .foregroundStyle(Theme.fg)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        .padding(.top, i == 0 ? 0 : Dateo.space1)
                        .accessibilityAddTraits(.isHeader)
                case .code(let lang, let s) where lang.lowercased() == "mermaid":
                    MermaidBlock(code: s)
                case .code(let lang, let s):
                    CodeBlock(code: s, language: lang)
                case .quote(let q):
                    MarkdownBlocks(blocks: q, muted: true)
                        .padding(.leading, Dateo.space3)
                        .overlay(alignment: .leading) { Rectangle().fill(Theme.border).frame(width: 3) }
                case .list(let items):
                    ListBlock(items: items, muted: muted)
                case .table(let t):
                    TableBlock(table: t)
                case .rule:
                    Rectangle().fill(Theme.border).frame(height: 1).accessibilityHidden(true)
                }
            }
        }
    }

    @ViewBuilder private func heading(_ level: Int, _ s: AttributedString) -> some View {
        switch level {
        case 1: Text(s).dateoText(.objectTitle)
        case 2: Text(s).dateoText(.sectionTitle)
        default: Text(s).bold().dateoText(.body)
        }
    }
}

/// A list: the marks in a column of their own, so wrapped lines and nested
/// blocks line up under the item's text.
private struct ListBlock: View {
    var items: [Markdown.Item]
    var muted: Bool
    @Environment(\.dynamicTypeSize) private var typeSize // measured text follows it

    var body: some View {
        let width = markWidth
        VStack(alignment: .leading, spacing: Dateo.space2) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .firstTextBaseline, spacing: Dateo.space2) {
                    mark(item.marker).frame(minWidth: width, alignment: .trailing)
                    MarkdownBlocks(blocks: item.blocks, muted: muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    @ViewBuilder private func mark(_ m: Markdown.Item.Marker) -> some View {
        switch m {
        case .bullet:
            Text("•").dateoText(.body).foregroundStyle(Theme.fgMuted).accessibilityHidden(true)
        case .number(let n):
            Text("\(String(n)).").dateoText(.body).monospacedDigit().foregroundStyle(Theme.fgMuted).fixedSize()
        case .task(let done):
            IconView(done ? .circleCheck : .square, size: 16)
                .foregroundStyle(done ? Theme.success : Theme.fgMuted)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
                .accessibilityLabel(done ? "Done" : "To do")
        }
    }

    private var markWidth: CGFloat {
        let font = UIFont.dateo(.body)
        return items.map { item -> CGFloat in
            switch item.marker {
            case .bullet: return Dateo.space2
            case .number(let n): return ceil(("\(n)." as NSString).size(withAttributes: [.font: font]).width)
            case .task: return 16
            }
        }.max() ?? 0
    }
}

/// A Markdown table. Its columns share the width of the screen and long cells
/// wrap; only a table whose columns would get too narrow scrolls sideways.
private struct TableBlock: View {
    var table: Markdown.Table
    @Environment(\.dynamicTypeSize) private var typeSize // measured text follows it

    var body: some View {
        let cells = ([table.header] + table.rows).map { $0.map(MarkdownText.inline) }
        let columns = table.header.indices.map { c in Self.column(cells.map { $0[c] }) }
        ViewThatFits(in: .horizontal) {
            grid(cells, TableLayout(columns: columns, fills: true))
            ScrollView(.horizontal, showsIndicators: true) {
                grid(cells, TableLayout(columns: columns, fills: false))
            }
        }
        .background(Theme.bgSurface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusMd))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd).stroke(Theme.border, lineWidth: 1))
    }

    private func grid(_ cells: [[AttributedString]], _ layout: TableLayout) -> some View {
        let n = table.header.count
        return layout {
            ForEach(0..<(cells.count * n), id: \.self) { i in
                cell(cells[i / n][i % n], header: i < n, align: table.aligns[i % n])
            }
        }
    }

    private func cell(_ s: AttributedString, header: Bool, align: Markdown.Table.Align) -> some View {
        Text(s).dateoText(header ? .label : .table).foregroundStyle(Theme.fg)
            .multilineTextAlignment(align == .leading ? .leading : align == .center ? .center : .trailing)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .padding(Dateo.space2)
            .frame(maxWidth: .infinity, maxHeight: .infinity,
                   alignment: align == .leading ? .topLeading : align == .center ? .top : .topTrailing)
            .background(header ? Theme.bgSunken : Color.clear)
            .overlay(alignment: .top) { if !header { Rectangle().fill(Theme.border).frame(height: 1) } }
    }

    /// How narrow and how wide a column may get: short cells stay on one line,
    /// longer ones wrap between words.
    private static func column(_ cells: [AttributedString]) -> TableLayout.Column {
        var word: CGFloat = 0
        var line: CGFloat = 0
        for (i, cell) in cells.enumerated() {
            let text = NSMutableAttributedString()
            for run in cell.runs {
                let intent = run.inlinePresentationIntent ?? []
                let style: DateoTextStyle = intent.contains(.code) ? .data : i == 0 || intent.contains(.stronglyEmphasized) ? .label : .table
                text.append(NSAttributedString(string: String(cell[run.range].characters), attributes: [.font: UIFont.dateo(style)]))
            }
            let s = text.string as NSString
            func widest(_ options: CharacterSet) -> CGFloat {
                var most: CGFloat = 0
                var start = 0
                while start <= s.length {
                    let rest = NSRange(location: start, length: s.length - start)
                    let r = s.rangeOfCharacter(from: options, options: [], range: rest)
                    let end = r.location == NSNotFound ? s.length : r.location
                    if end > start {
                        most = max(most, text.attributedSubstring(from: NSRange(location: start, length: end - start)).size().width)
                    }
                    start = end + 1
                }
                return most
            }
            word = max(word, widest(.whitespacesAndNewlines))
            line = max(line, widest(.newlines))
        }
        // Bold text is a little wider than the medium weight measured here.
        func padded(_ w: CGFloat) -> CGFloat { ceil(w * 1.04) + 1 + 2 * Dateo.space2 }
        func scaled(_ w: CGFloat) -> CGFloat { UIFontMetrics.default.scaledValue(for: w) }
        let least = max(min(word, scaled(120)), min(line, scaled(92)))
        return .init(min: padded(least), ideal: padded(max(least, min(line, scaled(260)))))
    }
}

/// Table cells, row by row, in columns of one width and rows of one height.
/// Asked for its own size, a table that `fills` names the least width it can be
/// read at, which is what `ViewThatFits` compares with the screen.
private struct TableLayout: Layout {
    struct Column { var min: CGFloat; var ideal: CGFloat }
    struct Cache { var widths: [CGFloat] = []; var heights: [CGFloat] = [] }

    var columns: [Column]
    var fills: Bool

    func makeCache(subviews: Subviews) -> Cache { Cache() }
    func updateCache(_ cache: inout Cache, subviews: Subviews) { cache = Cache() }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        measure(proposal.width, subviews, &cache)
        return CGSize(width: cache.widths.reduce(0, +), height: cache.heights.reduce(0, +))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        measure(bounds.width, subviews, &cache)
        var y = bounds.minY
        for (r, h) in cache.heights.enumerated() {
            var x = bounds.minX
            for (c, w) in cache.widths.enumerated() {
                subviews[r * columns.count + c].place(at: CGPoint(x: x, y: y), proposal: .init(width: w, height: h))
                x += w
            }
            y += h
        }
    }

    private func measure(_ width: CGFloat?, _ subviews: Subviews, _ cache: inout Cache) {
        let w = widths(width)
        if w == cache.widths { return }
        cache.widths = w
        cache.heights = stride(from: 0, to: subviews.count, by: columns.count).map { row in
            w.indices.map { subviews[row + $0].sizeThatFits(.init(width: w[$0], height: nil)).height }.max() ?? 0
        }
    }

    private func widths(_ available: CGFloat?) -> [CGFloat] {
        guard fills else { return columns.map(\.ideal) }
        let least = columns.reduce(0) { $0 + $1.min }
        let ideal = columns.reduce(0) { $0 + $1.ideal }
        guard let available, available.isFinite, available > least else { return columns.map(\.min) }
        if available >= ideal { return columns.map { $0.ideal * available / ideal } }
        let share = (available - least) / (ideal - least)
        return columns.map { $0.min + ($0.ideal - $0.min) * share }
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
