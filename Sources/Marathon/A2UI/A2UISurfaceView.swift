import SwiftUI

/// Renders an `A2UISurface` natively. Buttons send their action through
/// `onAction`; the caller posts it to `/api/action` and decides what follows.
struct A2UISurfaceView: View {
    @Bindable var surface: A2UISurface
    var onAction: (A2UISurface.Button, JSONValue) async throws -> Void

    @State private var busy: String?
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                node(surface.rootId)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) { actionBar }
    }

    @ViewBuilder private var actionBar: some View {
        let buttons = surface.actionButtons
        if !buttons.isEmpty {
            VStack(spacing: 8) {
                if let error {
                    Text(error).font(.footnote).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(buttons) { b in
                    SwiftUI.Button {
                        Task { await run(b) }
                    } label: {
                        HStack {
                            if busy == b.id { ProgressView().controlSize(.small) }
                            Text(b.label).fontWeight(b.primary ? .semibold : .regular)
                        }
                        .frame(maxWidth: .infinity, minHeight: 30)
                    }
                    .modifier(ButtonVariant(primary: b.primary, destructive: b.event.hasSuffix(".deny")))
                    .disabled(busy != nil)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(.bar)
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
        case "Card", "Column":
            if let child = c["child"]?.string { return node(child) }
            let kids = (c["children"]?.array ?? []).compactMap(\.string)
            return AnyView(VStack(alignment: .leading, spacing: 14) { ForEach(kids, id: \.self) { node($0) } })
        case "Row":
            if surface.isButtonRow(c) { return AnyView(EmptyView()) } // in the action bar
            let kids = (c["children"]?.array ?? []).compactMap(\.string)
            return AnyView(FlowLayout(spacing: 8) { ForEach(kids, id: \.self) { node($0) } })
        case "Text":
            let s = c["text"]?.string ?? ""
            if c["variant"]?.string == "caption" {
                return AnyView(Text(s).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled))
            }
            return AnyView(MarkdownText(s))
        case "TextField":
            return AnyView(A2UITextField(surface: surface, component: c))
        case "ChoicePicker":
            return AnyView(A2UIChoicePicker(surface: surface, component: c))
        case "Button":
            if let b = surface.button(c) {
                return AnyView(SwiftUI.Button(b.label) { Task { await run(b) } }.buttonStyle(.bordered))
            }
            return AnyView(EmptyView())
        default:
            return AnyView(EmptyView())
        }
    }
}

private struct ButtonVariant: ViewModifier {
    var primary: Bool
    var destructive: Bool
    func body(content: Content) -> some View {
        if primary {
            content.buttonStyle(.borderedProminent)
        } else if destructive {
            content.buttonStyle(.bordered).tint(.red)
        } else {
            content.buttonStyle(.bordered)
        }
    }
}

private struct A2UITextField: View {
    @Bindable var surface: A2UISurface
    var component: JSONValue

    var body: some View {
        let label = component["label"]?.string ?? ""
        let placeholder = component["placeholder"]?.string ?? label
        let variant = component["variant"]?.string
        let path = A2UISurface.boundPath(component["value"]) ?? "/" + (component["id"]?.string ?? "field")
        let binding = Binding(get: { surface.text(at: path) }, set: { surface.setText($0, at: path) })
        VStack(alignment: .leading, spacing: 6) {
            if !label.isEmpty { Text(label).font(.subheadline).foregroundStyle(.secondary) }
            Group {
                if variant == "longText" {
                    TextField(placeholder, text: binding, axis: .vertical).lineLimit(3...12)
                } else {
                    TextField(placeholder, text: binding)
                        .keyboardType(variant == "number" ? .decimalPad : .default)
                }
            }
            .textFieldStyle(.roundedBorder)
            .textInputAutocapitalization(.sentences)
        }
    }
}

private struct A2UIChoicePicker: View {
    @Bindable var surface: A2UISurface
    var component: JSONValue

    struct Option: Hashable { var label: String; var value: String }

    var body: some View {
        let label = component["label"]?.string ?? ""
        let multi = component["variant"]?.string == "multipleSelection"
        let chips = component["displayStyle"]?.string == "chips"
        let path = A2UISurface.boundPath(component["value"]) ?? "/" + (component["id"]?.string ?? "choice")
        let options = (component["options"]?.array ?? []).map {
            Option(label: $0["label"]?.string ?? "", value: $0["value"]?.string ?? $0["label"]?.string ?? "")
        }
        let selected = surface.selection(at: path)

        VStack(alignment: .leading, spacing: 8) {
            if !label.isEmpty { MarkdownText(label).font(.subheadline.weight(.medium)) }
            if multi { Text("Select all that apply").font(.caption).foregroundStyle(.secondary) }
            if chips {
                FlowLayout(spacing: 8) {
                    ForEach(options, id: \.self) { o in
                        let on = selected.contains(o.value)
                        SwiftUI.Button { toggle(o.value, multi: multi, path: path) } label: {
                            Text(o.label).padding(.horizontal, 14).padding(.vertical, 8)
                                .background(on ? Color.accentColor : Color(.secondarySystemFill), in: Capsule())
                                .foregroundStyle(on ? Color.white : Color.primary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                        let on = selected.contains(o.value)
                        SwiftUI.Button { toggle(o.value, multi: multi, path: path) } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Image(systemName: on ? (multi ? "checkmark.square.fill" : "largecircle.fill.circle")
                                                     : (multi ? "square" : "circle"))
                                    .foregroundStyle(on ? Color.accentColor : .secondary)
                                Text(o.label).frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.vertical, 10).padding(.horizontal, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        if i < options.count - 1 { Divider().padding(.leading, 40) }
                    }
                }
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
            }
        }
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
