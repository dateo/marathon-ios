import Foundation

/// The block structure of the Markdown agents and files use: GitHub's tables and
/// task lists, nested lists, quotes, fences, headings and rules. It is more
/// forgiving than the standard where agents are sloppy (two spaces under a
/// number, a `|` in inline code in a table). Inline styling is `MarkdownText`'s.
enum Markdown {
    indirect enum Block: Hashable {
        case paragraph(String)
        case heading(Int, String)
        case code(String, String) // language, body
        case quote([Block])
        case list([Item])
        case table(Table)
        case rule
    }

    struct Item: Hashable {
        enum Marker: Hashable { case bullet, number(Int), task(Bool) }
        var marker: Marker
        var blocks: [Block]
    }

    /// Every row has as many cells as the header.
    struct Table: Hashable {
        enum Align: Hashable { case leading, center, trailing }
        var header: [String]
        var aligns: [Align]
        var rows: [[String]]
    }

    static func parse(_ source: String) -> [Block] {
        var lines = source.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n").map(expandTabs)
        var out: [Block] = []
        // A file's YAML front matter shows as code, not as a rule and a heading.
        if lines.first == "---", lines.count > 2, lines[1].range(of: #"^[A-Za-z_][\w-]*:"#, options: .regularExpression) != nil,
           let end = lines.dropFirst().firstIndex(of: "---") {
            out.append(.code("yaml", lines[1..<end].joined(separator: "\n")))
            lines.removeFirst(end + 1)
        }
        return out + blocks(lines, depth: 0)
    }

    /// Quotes and lists nested deeper than this show as text.
    private static let maxDepth = 8

    private static func blocks(_ lines: [String], depth: Int) -> [Block] {
        if depth > maxDepth { return [.paragraph(lines.joined(separator: "\n"))] }
        var out: [Block] = []
        var para: [String] = []
        func flush() {
            if !para.isEmpty { out.append(.paragraph(joined(para))) }
            para = []
        }

        var i = 0
        while i < lines.count {
            let line = lines[i]
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { flush(); i += 1; continue }

            if let fence = Fence(t) {
                flush()
                let cut = indent(line)
                var body: [String] = []
                i += 1
                while i < lines.count, !fence.closes(lines[i]) { body.append(dedent(lines[i], cut)); i += 1 }
                i += 1
                out.append(.code(fence.language, body.joined(separator: "\n")))
                continue
            }
            if let h = heading(t) { flush(); out.append(h); i += 1; continue }
            // A title underlined with === or ---; below a longer text, --- is a rule.
            if para.count == 1, para[0].count <= 80, t.count >= 2, t.allSatisfy({ $0 == "=" }) || t.allSatisfy({ $0 == "-" }) {
                out.append(.heading(t.hasPrefix("=") ? 1 : 2, joined(para)))
                para = []
                i += 1
                continue
            }
            if isRule(t) { flush(); out.append(.rule); i += 1; continue }
            if t.hasPrefix(">") {
                flush()
                var body: [String] = []
                while i < lines.count {
                    let q = lines[i].trimmingCharacters(in: .whitespaces)
                    guard q.hasPrefix(">") else { break }
                    let rest = q.dropFirst()
                    body.append(String(rest.hasPrefix(" ") ? rest.dropFirst() : rest))
                    i += 1
                }
                // GitHub's alerts: > [!NOTE]
                if let f = body.first?.trimmingCharacters(in: .whitespaces),
                   f.range(of: #"^\[![A-Za-z]+\]$"#, options: .regularExpression) != nil {
                    body[0] = "**\(f.dropFirst(2).dropLast().capitalized)**"
                }
                out.append(.quote(blocks(body, depth: depth + 1)))
                continue
            }
            if t.contains("|"), i + 1 < lines.count, let aligns = delimiterRow(lines[i + 1]),
               t.hasPrefix("|") || lines[i + 1].contains("|") {
                flush()
                let header = cells(t)
                let n = max(header.count, aligns.count)
                var rows: [[String]] = []
                i += 2
                while i < lines.count {
                    let r = lines[i].trimmingCharacters(in: .whitespaces)
                    guard r.contains("|"), r.hasPrefix("|") || !startsBlock(lines[i]) else { break }
                    rows.append(fit(cells(r), n))
                    i += 1
                }
                out.append(.table(Table(header: fit(header, n),
                                        aligns: aligns + Array(repeating: .leading, count: n - aligns.count), rows: rows)))
                continue
            }
            // Inside a paragraph only a bullet or "1." starts a list: "2024. …" is text.
            if let m = ListMarker(line), para.isEmpty || (!m.rest.isEmpty && (m.number ?? 1) == 1) {
                flush()
                out.append(list(lines, &i, first: m, depth: depth))
                continue
            }
            if para.isEmpty, indent(line) >= 4, !t.hasPrefix("<") {
                var body: [String] = []
                while i < lines.count, indent(lines[i]) >= 4 || lines[i].allSatisfy({ $0 == " " }) {
                    body.append(dedent(lines[i], 4))
                    i += 1
                }
                while body.last?.isEmpty == true { body.removeLast() }
                out.append(.code("", body.joined(separator: "\n")))
                continue
            }
            para.append(line)
            i += 1
        }
        flush()
        return out
    }

    // MARK: Lists

    private struct ListMarker {
        var indent: Int
        var number: Int?
        /// The column the item's text starts in.
        var content: Int
        var rest: String

        init?(_ line: String) {
            indent = Markdown.indent(line)
            let t = line.dropFirst(indent)
            var width = 1
            if let c = t.first, "-*+•".contains(c) {
                number = nil
            } else {
                let digits = t.prefix { $0.isASCII && $0.isNumber }
                guard (1...9).contains(digits.count), let d = t.dropFirst(digits.count).first, d == "." || d == ")" else { return nil }
                number = Int(digits)
                width = digits.count + 1
            }
            let after = t.dropFirst(width)
            guard after.isEmpty || after.first == " " else { return nil }
            let gap = after.prefix { $0 == " " }.count
            content = indent + width + ((1...4).contains(gap) ? gap : 1)
            rest = after.trimmingCharacters(in: .whitespaces)
        }
    }

    private static func list(_ lines: [String], _ i: inout Int, first: ListMarker, depth: Int) -> Block {
        var items: [Item] = []
        while i < lines.count, let m = ListMarker(lines[i]), m.indent < first.indent + 2,
              (m.number == nil) == (first.number == nil), !isRule(lines[i].trimmingCharacters(in: .whitespaces)) {
            var body = [m.rest]
            var fence = Fence(m.rest)
            // Where the item's own lines start: agents indent by two even under "1. ".
            var cut: Int?
            i += 1
            while i < lines.count {
                let l = lines[i]
                let t = l.trimmingCharacters(in: .whitespaces)
                if let f = fence {
                    body.append(dedent(l, cut ?? m.content))
                    if f.closes(l) { fence = nil }
                    i += 1
                } else if t.isEmpty {
                    let next = lines[i...].firstIndex { !$0.allSatisfy { $0 == " " } } ?? lines.count
                    let inside = next < lines.count && indent(lines[next]) >= m.indent + 2
                    i = next
                    if !inside { break }
                    body.append("")
                } else if indent(l) >= m.indent + 2 {
                    if cut == nil { cut = min(indent(l), m.content) }
                    body.append(dedent(l, cut!))
                    fence = Fence(t)
                    i += 1
                } else if startsBlock(l) || body.last?.isEmpty == true {
                    break
                } else {
                    body.append(t)
                    i += 1
                }
            }
            var marker: Item.Marker = m.number == nil ? .bullet : .number((first.number ?? 1) + items.count)
            if let box = body[0].range(of: #"^\[[ xX]\]( |$)"#, options: .regularExpression) {
                marker = .task(!body[0].hasPrefix("[ ]"))
                body[0].removeSubrange(box)
            }
            items.append(Item(marker: marker, blocks: blocks(body, depth: depth + 1)))
        }
        return .list(items)
    }

    // MARK: Tables

    /// The cells of a row. A `|` that is escaped or in inline code belongs to its cell.
    static func cells(_ row: String) -> [String] {
        let c = Array(row.trimmingCharacters(in: .whitespaces))
        var out: [String] = []
        var cell = ""
        var i = 0
        while i < c.count {
            if c[i] == "\\", i + 1 < c.count {
                cell += c[i + 1] == "|" ? "|" : String(c[i...(i + 1)])
                i += 2
            } else if c[i] == "`" {
                let n = c[i...].prefix { $0 == "`" }.count
                var end = i + n
                var close: Int?
                while end < c.count {
                    let run = c[end...].prefix { $0 == "`" }.count
                    if run == n { close = end + n; break }
                    end += max(run, 1)
                }
                let stop = close ?? i + n
                cell += String(c[i..<stop]).replacingOccurrences(of: "\\|", with: "|")
                i = stop
            } else if c[i] == "|" {
                out.append(cell)
                cell = ""
                i += 1
            } else {
                cell.append(c[i])
                i += 1
            }
        }
        out.append(cell)
        if c.first == "|" { out.removeFirst() }
        out = out.map { $0.trimmingCharacters(in: .whitespaces) }
        if out.count > 1, c.last == "|", out.last == "" { out.removeLast() }
        return out
    }

    private static func delimiterRow(_ row: String) -> [Table.Align]? {
        guard row.contains("-") else { return nil }
        var out: [Table.Align] = []
        for c in cells(row) {
            guard c.range(of: "^:?-+:?$", options: .regularExpression) != nil else { return nil }
            out.append(!c.hasSuffix(":") ? .leading : c.hasPrefix(":") ? .center : .trailing)
        }
        return out
    }

    /// `row` with `n` cells; text past the last column stays in the last one.
    private static func fit(_ row: [String], _ n: Int) -> [String] {
        if row.count <= n { return row + Array(repeating: "", count: n - row.count) }
        return Array(row[..<(n - 1)]) + [row[(n - 1)...].joined(separator: " | ")]
    }

    // MARK: Lines

    private struct Fence {
        var mark: Character
        var count: Int
        var language: String

        /// Fences may be longer than three (the broker lengthens them when the
        /// content has backticks).
        init?(_ t: String) {
            guard let c = t.first, c == "`" || c == "~" else { return nil }
            mark = c
            count = t.prefix { $0 == c }.count
            let info = t.dropFirst(count)
            guard count >= 3, c == "~" || !info.contains("`") else { return nil }
            language = info.split(separator: " ").first.map(String.init) ?? ""
        }

        func closes(_ line: String) -> Bool {
            let t = line.trimmingCharacters(in: .whitespaces)
            return t.count >= count && t.allSatisfy { $0 == mark }
        }
    }

    private static func heading(_ t: String) -> Block? {
        let level = t.prefix { $0 == "#" }.count
        guard (1...6).contains(level) else { return nil }
        let rest = t.dropFirst(level)
        guard rest.isEmpty || rest.first == " " else { return nil }
        let text = rest.replacingOccurrences(of: #"\s+#+$"#, with: "", options: .regularExpression)
        return .heading(level, text.trimmingCharacters(in: .whitespaces))
    }

    private static func isRule(_ t: String) -> Bool {
        let c = t.filter { $0 != " " }
        guard c.count >= 3, let f = c.first, "-*_".contains(f) else { return false }
        return c.allSatisfy { $0 == f }
    }

    private static func startsBlock(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        return Fence(t) != nil || heading(t) != nil || isRule(t) || t.hasPrefix(">") || t.hasPrefix("|") || ListMarker(line) != nil
    }

    private static func indent(_ line: String) -> Int { line.prefix { $0 == " " }.count }

    private static func dedent(_ line: String, _ n: Int) -> String { String(line.dropFirst(min(n, indent(line)))) }

    private static func expandTabs(_ line: String) -> String {
        let lead = line.prefix { $0 == " " || $0 == "\t" }
        guard lead.contains("\t") else { return line }
        return lead.replacingOccurrences(of: "\t", with: "    ") + line.dropFirst(lead.count)
    }

    /// A paragraph's lines. Text wrapped by hand at about 80 characters flows
    /// again, or it would break twice on a phone; other line breaks stay.
    private static func joined(_ lines: [String]) -> String {
        var out = ""
        for (i, l) in lines.enumerated() {
            var t = l.trimmingCharacters(in: .whitespaces)
            let hard = l.hasSuffix("  ") || t.hasSuffix("\\")
            if t.hasSuffix("\\"), i < lines.count - 1 { t.removeLast() }
            out += t
            guard i < lines.count - 1 else { break }
            let next = lines[i + 1].trimmingCharacters(in: .whitespaces)
            out += !hard && (60...120).contains(t.count) && !next.hasPrefix("**") ? " " : "\n"
        }
        return out
    }

    // MARK: HTML

    /// Inline HTML as text: `<br>` breaks the line, formatting tags and comments
    /// go; anything else (an agent's `<path>`) stays as written.
    static func plainHTML(_ s: String) -> String {
        s.replacingOccurrences(of: #"<br\s*/?>"#, with: "\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"<!--[\s\S]*?-->"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"</?(a|b|i|u|s|p|em|strong|del|ins|sub|sup|kbd|code|small|mark|span|div|center|details|summary|picture|source|img)(\s[^>]*)?/?>"#,
                                  with: "", options: [.regularExpression, .caseInsensitive])
    }
}
