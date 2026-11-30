import Foundation
import Observation

/// One A2UI v1.0 surface as the broker sends it: a `createSurface` message with
/// components and the data model inline (broker/a2ui.go). Only the Basic
/// Catalog components the broker uses are known: Card, Column, Row, Text,
/// TextField, ChoicePicker, Button.
@Observable
final class A2UISurface {
    let surfaceId: String
    let rootId: String
    let components: [String: JSONValue]
    var data: JSONValue
    /// Called with the data path a control changed (the New session form
    /// reloads when its agent changes).
    @ObservationIgnored var onChange: ((String) -> Void)?

    init?(messages: [JSONValue]) {
        guard let create = messages.compactMap({ $0["createSurface"] }).first,
              let comps = create["components"]?.array else { return nil }
        surfaceId = create["surfaceId"]?.string ?? ""
        var map: [String: JSONValue] = [:]
        for c in comps { if let id = c["id"]?.string { map[id] = c } }
        components = map
        rootId = map["root"] != nil ? "root" : (comps.first?["id"]?.string ?? "root")
        data = create["dataModel"] ?? .object([:])
    }

    func component(_ id: String) -> JSONValue? { components[id] }

    // MARK: Data bindings

    static func boundPath(_ v: JSONValue?) -> String? {
        guard let o = v?.object, o.count == 1, let p = o["@path"]?.string else { return nil }
        return p
    }

    /// A value with every `{"@path": …}` replaced by the data model's value,
    /// as a button's action context is sent.
    func resolve(_ v: JSONValue) -> JSONValue {
        if let p = Self.boundPath(v) { return data.value(at: p) ?? .null }
        switch v {
        case .object(let o): return .object(o.mapValues(resolve))
        case .array(let a): return .array(a.map(resolve))
        default: return v
        }
    }

    func text(at path: String) -> String { data.value(at: path)?.string ?? "" }
    func setText(_ s: String, at path: String) { data.set(.string(s), at: path); onChange?(path) }

    func selection(at path: String) -> [String] { data.value(at: path)?.strings ?? [] }
    func setSelection(_ values: [String], at path: String) {
        data.set(.array(values.map { .string($0) }), at: path)
        onChange?(path)
    }

    // MARK: Buttons

    struct Button: Identifiable, Hashable {
        var id: String
        var label: String
        var event: String
        var primary: Bool
        var context: JSONValue
    }

    func button(_ c: JSONValue) -> Button? {
        guard let id = c["id"]?.string, let ev = c["action"]?["event"], let name = ev["name"]?.string else { return nil }
        var label = id
        if let child = c["child"]?.string, let t = components[child]?["text"]?.string { label = t }
        return Button(id: id, label: label, event: name, primary: c["variant"]?.string == "primary",
                      context: ev["context"] ?? .object([:]))
    }

    /// A Row made only of buttons is the surface's action bar: the app shows it
    /// at the bottom of the screen, as the web UI puts it in the footer.
    func isButtonRow(_ c: JSONValue) -> Bool {
        guard c["component"]?.string == "Row", let kids = c["children"]?.array, !kids.isEmpty else { return false }
        return kids.allSatisfy { k in k.string.flatMap { components[$0] }?["component"]?.string == "Button" }
    }

    var actionButtons: [Button] {
        var out: [Button] = []
        func walk(_ id: String) {
            guard let c = components[id] else { return }
            if isButtonRow(c) {
                out += (c["children"]?.array ?? []).compactMap { $0.string.flatMap { components[$0] }.flatMap(button) }
                return
            }
            if let child = c["child"]?.string { walk(child) }
            for k in c["children"]?.array ?? [] { if let s = k.string { walk(s) } }
        }
        walk(rootId)
        // Primary first, as the web UI's footer lays them out.
        return out.filter(\.primary) + out.filter { !$0.primary }
    }
}
