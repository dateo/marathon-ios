import Foundation

/// Any JSON value. Used where the broker passes data through that it does not
/// type itself (A2UI surfaces, host worker reports, transcripts).
public enum JSONValue: Codable, Hashable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let b): try c.encode(b)
        case .number(let n):
            if n.rounded() == n, abs(n) < 1e15 { try c.encode(Int64(n)) } else { try c.encode(n) }
        case .string(let s): try c.encode(s)
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }

    public subscript(key: String) -> JSONValue? {
        if case .object(let o) = self { return o[key] }
        return nil
    }

    public subscript(index: Int) -> JSONValue? {
        if case .array(let a) = self, a.indices.contains(index) { return a[index] }
        return nil
    }

    public var string: String? {
        switch self {
        case .string(let s): return s
        case .number(let n): return n.rounded() == n ? String(Int64(n)) : String(n)
        case .bool(let b): return b ? "true" : "false"
        default: return nil
        }
    }
    public var double: Double? {
        switch self {
        case .number(let n): return n
        case .string(let s): return Double(s)
        default: return nil
        }
    }
    public var int: Int? { double.map { Int($0) } }
    public var bool: Bool? {
        switch self {
        case .bool(let b): return b
        case .number(let n): return n != 0
        default: return nil
        }
    }
    public var array: [JSONValue]? { if case .array(let a) = self { return a }; return nil }
    public var object: [String: JSONValue]? { if case .object(let o) = self { return o }; return nil }
    public var isNull: Bool { if case .null = self { return true }; return false }

    /// Strings in an array, or a single string as a one-element list.
    public var strings: [String] {
        if let a = array { return a.compactMap(\.string) }
        if let s = string, !s.isEmpty { return [s] }
        return []
    }

    // MARK: JSON Pointer (RFC 6901), as A2UI data bindings use it.

    static func tokens(_ pointer: String) -> [String] {
        pointer.split(separator: "/", omittingEmptySubsequences: false).dropFirst().map {
            $0.replacingOccurrences(of: "~1", with: "/").replacingOccurrences(of: "~0", with: "~")
        }
    }

    public func value(at pointer: String) -> JSONValue? {
        var cur: JSONValue? = self
        for t in Self.tokens(pointer) {
            if let i = Int(t), case .array? = cur { cur = cur?[i] } else { cur = cur?[t] }
        }
        return cur
    }

    public mutating func set(_ value: JSONValue, at pointer: String) {
        self = Self.setting(value, in: self, tokens: Self.tokens(pointer)[...])
    }

    private static func setting(_ value: JSONValue, in node: JSONValue, tokens: ArraySlice<String>) -> JSONValue {
        guard let t = tokens.first else { return value }
        let rest = tokens.dropFirst()
        if let i = Int(t), case .array(var a) = node {
            while a.count <= i { a.append(.null) }
            a[i] = setting(value, in: a[i], tokens: rest)
            return .array(a)
        }
        if let i = Int(t), node.isNull {
            var a = [JSONValue](repeating: .null, count: i + 1)
            a[i] = setting(value, in: .null, tokens: rest)
            return .array(a)
        }
        var o = node.object ?? [:]
        o[t] = setting(value, in: o[t] ?? .null, tokens: rest)
        return .object(o)
    }
}

extension JSONValue: ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral {
    public init(integerLiteral value: Int) { self = .number(Double(value)) }
    public init(floatLiteral value: Double) { self = .number(value) }
}

extension JSONValue: ExpressibleByStringLiteral, ExpressibleByBooleanLiteral, ExpressibleByDictionaryLiteral, ExpressibleByArrayLiteral {
    public init(stringLiteral value: String) { self = .string(value) }
    public init(booleanLiteral value: Bool) { self = .bool(value) }
    public init(dictionaryLiteral elements: (String, JSONValue)...) {
        self = .object(Dictionary(elements, uniquingKeysWith: { $1 }))
    }
    public init(arrayLiteral elements: JSONValue...) { self = .array(elements) }
}
