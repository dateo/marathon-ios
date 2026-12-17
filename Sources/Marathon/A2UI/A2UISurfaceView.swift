import SwiftUI

/// Renders an `A2UISurface` natively, with the dateo components. Buttons send
/// their action through `onAction`; the caller posts it to `/api/action`.
struct A2UISurfaceView: View {
    @Bindable var surface: A2UISurface
    var onAction: (A2UISurface.Button, JSONValue) async throws -> Void

    @State private var busy: String?
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Dateo.space4) {
                node(surface.rootId)
            }
            .padding(Dateo.space4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.bgPage)
        .safeAreaInset(edge: .bottom) { actionBar }
    }

    /// The surface's buttons in the footer: the primary first, one per region.
    @ViewBuilder private var actionBar: some View {
        let buttons = surface.actionButtons
        if !buttons.isEmpty {
            VStack(spacing: Dateo.space2) {
                if let error { Banner(tone: .danger, title: "Not sent.", message: error) }
                ForEach(buttons) { b in
                    Button {
                        Task { await run(b) }
                    } label: {
                        ButtonLabel(b.label, icon: icon(for: b), busy: busy == b.id)
                    }
                    .buttonStyle(DateoButtonStyle(role: b.primary ? .primary : isDestructive(b) ? .danger : .standard))
                    .disabled(busy != nil)
                }
            }
            .padding(.horizontal, Dateo.space4)
            .padding(.vertical, Dateo.space3)
            .background(Theme.bgSurface)
            .overlay(alignment: .top) { Rectangle().fill(Theme.border).frame(height: 1) }
        }
    }

    private func isDestructive(_ b: A2UISurface.Button) -> Bool { b.event.hasSuffix(".deny") }

    private func icon(for b: A2UISurface.Button) -> Lucide? {
        switch b.event.split(separator: ".").last ?? "" {
        case "allow", "allow_always": return .check
        case "deny": return .x
        case "reply", "answer", "continue": return .arrowUp
        case "release": return .squareTerminal
        case "start": return .play
        default: return nil
        }
    }

    private func run(_ b: A2UISurface.Button) async {
        busy = b.id
        error = nil
        defer { busy = nil }
        do {
            try await onAction(b, surface.resolve(b.context))
            Haptics.success()
        } catch {
            self.error = error.localizedDescription
            Haptics.error()
        }
    }

    private func node(_ id: String) -> AnyView {
        guard let c = surface.component(id) else { return AnyView(EmptyView()) }
        switch c["component"]?.string {
        case "Card":
            // The root card is the screen itself; an agent's own surface (phei's
            // ask_user) can put its parts in cards of their own.
            guard let child = c["child"]?.string else { return AnyView(EmptyView()) }
            if id == surface.rootId { return node(child) }
            return AnyView(node(child)
                .padding(Dateo.space3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.bgSurface, in: RoundedRectangle(cornerRadius: Theme.radiusMd))
                .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd).stroke(Theme.border, lineWidth: 1)))
        case "Column":
            if let child = c["child"]?.string { return node(child) }
            let kids = (c["children"]?.array ?? []).compactMap(\.string)
            return AnyView(VStack(alignment: .leading, spacing: Dateo.space4) { ForEach(kids, id: \.self) { node($0) } })
        case "Row":
            if surface.isButtonRow(c) { return AnyView(EmptyView()) } // in the action bar
            let kids = (c["children"]?.array ?? []).compactMap(\.string)
            return AnyView(FlowLayout(spacing: Dateo.space2) { ForEach(kids, id: \.self) { node($0) } })
        case "Text":
            let s = c["text"]?.string ?? ""
            if c["variant"]?.string == "caption" {
                return AnyView(Text(MarkdownText.inline(s)).dateoText(.caption).foregroundStyle(Theme.fgSubtle).textSelection(.enabled))
            }
            return AnyView(MarkdownText(s))
        case "TextField":
            return AnyView(A2UITextField(surface: surface, component: c))
        case "ChoicePicker":
            return AnyView(A2UIChoicePicker(surface: surface, component: c))
        case "Button":
            if let b = surface.button(c) {
                return AnyView(Button { Task { await run(b) } } label: { ButtonLabel(b.label) }
                    .buttonStyle(DateoButtonStyle(role: .standard, fullWidth: false)))
            }
            return AnyView(EmptyView())
        default:
            return AnyView(EmptyView())
        }
    }
}

private struct A2UITextField: View {
    @Bindable var surface: A2UISurface
    var component: JSONValue

    var body: some View {
        let label = component["label"]?.string ?? ""
        let placeholder = (component["placeholder"]?.string ?? "")
        let variant = component["variant"]?.string
        let path = A2UISurface.boundPath(component["value"]) ?? "/" + (component["id"]?.string ?? "field")
        let binding = Binding(get: { surface.text(at: path) }, set: { surface.setText($0, at: path) })
        VStack(alignment: .leading, spacing: Dateo.space2) {
            if !label.isEmpty { Text(label).dateoText(.label).foregroundStyle(Theme.fg) }
            Group {
                if variant == "longText" {
                    TextField(placeholder, text: binding, axis: .vertical)
                        .lineLimit(3...12)
                        .padding(.vertical, Dateo.space3)
                } else {
                    TextField(placeholder, text: binding)
                        .keyboardType(variant == "number" ? .decimalPad : .default)
                }
            }
            .inputText()
            .textInputAutocapitalization(.sentences)
            .inputStyle()
        }
    }
}

private struct A2UIChoicePicker: View {
    @Bindable var surface: A2UISurface
    var component: JSONValue
    /// The filter of a long list (`filterable`).
    @State private var filter = ""

    struct Option: Hashable { var label: String; var value: String }

    var body: some View {
        let label = component["label"]?.string ?? ""
        let multi = component["variant"]?.string == "multipleSelection"
        let chips = component["displayStyle"]?.string == "chips"
        let path = A2UISurface.boundPath(component["value"]) ?? "/" + (component["id"]?.string ?? "choice")
        let listed = listedOptions
        let selected = surface.selection(at: path)
        // The broker's typedValues extension: what is typed in the search is a value
        // too, and shows as an option of its own once chosen, so it can be unticked.
        let typed = allowCustom ? selected.filter { v in !v.isEmpty && !listed.contains { $0.value == v } }
            .map { Option(label: $0, value: $0) } : []
        let all = typed + listed
        let filterable = component["filterable"]?.bool == true
        let needle = filter.trimmingCharacters(in: .whitespaces)
        let fresh = allowCustom && !needle.isEmpty && !listed.contains { $0.value == needle } && matches(needle).isEmpty
        // The chosen ones stay visible while filtering.
        let options = !filterable || needle.isEmpty ? all
            : all.filter { selected.contains($0.value) || $0.label.localizedCaseInsensitiveContains(needle) }

        VStack(alignment: .leading, spacing: Dateo.space2) {
            if !label.isEmpty { MarkdownText(label) }
            if multi { Text("Select all that apply").dateoText(.caption).foregroundStyle(Theme.fgSubtle) }
            if filterable {
                HStack(spacing: Dateo.space2) {
                    IconView(.search, size: 16).foregroundStyle(Theme.fgSubtle)
                    TextField(placeholder ?? "Filter \(all.count) choices…", text: $filter)
                        .inputText()
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(allowCustom && multi ? .done : .search)
                        .onSubmit { if allowCustom && multi { add(path: path) } }
                        .onChange(of: filter) { _, t in if !multi { pickTyped(t, path: path) } }
                }
                .inputStyle()
                if fresh && multi {
                    Button { add(path: path) } label: { Text("Add \u{201C}\(needle)\u{201D}").dateoText(.label) }
                        .buttonStyle(.bordered)
                } else if fresh {
                    Text("Not in the list: \u{201C}\(needle)\u{201D} is used.").dateoText(.caption).foregroundStyle(Theme.fgMuted)
                } else if options.isEmpty {
                    Text("Nothing matches \u{201C}\(needle)\u{201D}.").dateoText(.caption).foregroundStyle(Theme.fgMuted)
                }
            }
            if chips {
                FlowLayout(spacing: Dateo.space2) {
                    ForEach(options, id: \.self) { o in
                        let on = selected.contains(o.value)
                        Button { toggle(o.value, multi: multi, path: path) } label: {
                            HStack(spacing: Dateo.space2) {
                                if on { IconView(.check, size: 16) }
                                Text(MarkdownText.inline(o.label)).dateoText(.label)
                            }
                            .padding(.horizontal, Dateo.space3)
                            .frame(minHeight: Theme.targetTouch)
                            .background(on ? Theme.brandSoft : Theme.bgSurface, in: RoundedRectangle(cornerRadius: Theme.radiusMd))
                            .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd).stroke(on ? Theme.brand : Theme.controlBorder, lineWidth: 1))
                            .foregroundStyle(on ? Theme.brand : Theme.fg)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                        let on = selected.contains(o.value)
                        Button { toggle(o.value, multi: multi, path: path) } label: {
                            HStack(alignment: .firstTextBaseline, spacing: Dateo.space3) {
                                Mark(multi: multi, on: on).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
                                Text(MarkdownText.inline(o.label)).dateoText(.table).foregroundStyle(Theme.fg)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.vertical, Dateo.space3).padding(.horizontal, Dateo.space3)
                            .frame(minHeight: Theme.rowHTouch)
                            .background(on ? Theme.bgSelected : Color.clear)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        if i < options.count - 1 { Rectangle().fill(Theme.border).frame(height: 1) }
                    }
                }
                .background(Theme.bgSurface)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusLg))
                .overlay(RoundedRectangle(cornerRadius: Theme.radiusLg).stroke(Theme.border, lineWidth: 1))
            }
        }
    }

    private var listedOptions: [Option] {
        (component["options"]?.array ?? []).map {
            Option(label: $0["label"]?.string ?? "", value: $0["value"]?.string ?? $0["label"]?.string ?? "")
        }
    }

    private var marathonExtension: JSONValue? { component["@metadata"]?["extensions"]?["marathon"] }
    private var allowCustom: Bool { marathonExtension?["allowCustom"]?.bool == true }
    private var placeholder: String? { marathonExtension?["placeholder"]?.string }

    private func matches(_ needle: String) -> [Option] {
        listedOptions.filter { $0.label.localizedCaseInsensitiveContains(needle) }
    }

    /// One choice with typed values: a path in no option is the value itself; one
    /// that is an option picks it; while it still matches some, a typed value goes.
    private func pickTyped(_ text: String, path: String) {
        let v = text.trimmingCharacters(in: .whitespaces)
        guard allowCustom, !v.isEmpty else { return }
        let listed = listedOptions
        let sel = surface.selection(at: path)
        if listed.contains(where: { $0.value == v }) || matches(v).isEmpty {
            if sel != [v] { surface.setSelection([v], at: path) }
        } else if sel.contains(where: { s in !s.isEmpty && !listed.contains { $0.value == s } }) {
            surface.setSelection(listed.contains { $0.value.isEmpty } ? [""] : [], at: path)
        }
    }

    /// Several choices with typed values: adds what is typed, and empties the search.
    private func add(path: String) {
        let v = filter.trimmingCharacters(in: .whitespaces)
        guard !v.isEmpty else { return }
        var sel = surface.selection(at: path)
        if !sel.contains(v) { sel.append(v) }
        surface.setSelection(sel, at: path)
        filter = ""
        Haptics.selection()
    }

    private func toggle(_ value: String, multi: Bool, path: String) {
        var sel = surface.selection(at: path)
        if let i = sel.firstIndex(of: value) {
            sel.remove(at: i)
        } else if multi {
            sel.append(value)
        } else {
            sel = [value]
        }
        surface.setSelection(sel, at: path)
        Haptics.selection()
    }
}

/// A radio button or checkbox mark.
private struct Mark: View {
    var multi: Bool
    var on: Bool

    var body: some View {
        ZStack {
            if multi {
                RoundedRectangle(cornerRadius: Theme.radiusSm)
                    .fill(on ? Theme.brand : Theme.bgSurface)
                    .overlay(RoundedRectangle(cornerRadius: Theme.radiusSm).stroke(on ? Theme.brand : Theme.controlBorder, lineWidth: 1.5))
                if on { IconView(.check, size: 16).foregroundStyle(Theme.brandInk) }
            } else {
                Circle().stroke(on ? Theme.brand : Theme.controlBorder, lineWidth: 1.5)
                if on { Circle().fill(Theme.brand).padding(Dateo.space1) }
            }
        }
        .frame(width: 20, height: 20)
        .accessibilityHidden(true)
    }
}
