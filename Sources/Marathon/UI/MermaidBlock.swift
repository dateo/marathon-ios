import SwiftUI
import WebKit

/// A ```mermaid fence as a diagram, as marathon's web UI draws it: Mermaid 12.3.0
/// (bundled, the web UI's version) renders the SVG in a small web view of its own,
/// with SVG labels and the strict security level. A diagram that does not parse
/// shows as code with the reason; a drawn one can show its source.
struct MermaidBlock: View {
    var code: String
    @Environment(\.colorScheme) private var scheme
    @State private var result: MermaidView.Result?
    @State private var source = false

    var body: some View {
        if case .failed(let reason) = result {
            VStack(alignment: .leading, spacing: Dateo.space1) {
                CodeBlock(code: code, language: "mermaid")
                Text("The diagram could not be drawn: \(reason)").dateoText(.caption).foregroundStyle(Theme.fgSubtle)
            }
        } else if source {
            VStack(alignment: .leading, spacing: Dateo.space1) {
                CodeBlock(code: code, language: "mermaid")
                toggle("Show the diagram", icon: .image) { source = false }
            }
        } else {
            VStack(alignment: .leading, spacing: Dateo.space1) {
                MermaidView(code: code, dark: scheme == .dark) { result = $0 }
                    .frame(height: height)
                    .overlay {
                        if result == nil {
                            Text("Drawing the diagram…").dateoText(.caption).foregroundStyle(Theme.fgSubtle)
                        }
                    }
                    .padding(Dateo.space3)
                    .background(Theme.bgSurface, in: RoundedRectangle(cornerRadius: Theme.radiusMd))
                    .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd).stroke(Theme.border, lineWidth: 1))
                    .accessibilityLabel("Diagram")
                if case .drawn = result {
                    toggle("Show the source", icon: .code) { source = true }
                }
            }
        }
    }

    private var height: CGFloat {
        if case .drawn(let h) = result { return max(h, 24) }
        return 120
    }

    private func toggle(_ title: String, icon: Lucide, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Dateo.space1) {
                IconView(icon, size: 16)
                Text(title).dateoText(.caption)
            }
            .frame(minHeight: Theme.targetTouch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.fgMuted)
    }
}

/// The web view that runs Mermaid on one diagram and reports its height (again
/// whenever its width changes) or why it could not be drawn.
struct MermaidView: UIViewRepresentable {
    enum Result: Equatable { case drawn(CGFloat), failed(String) }

    var code: String
    var dark: Bool
    var report: (Result) -> Void

    /// Mermaid's script, read once: it goes into each diagram's page as a user
    /// script, so the page needs no file access.
    private static let script: String? = Bundle.module.url(forResource: "mermaid.min", withExtension: "js", subdirectory: "Mermaid")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    func makeCoordinator() -> Coordinator { Coordinator(report: report) }

    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent()
        c.userContentController.add(context.coordinator, name: "mermaid")
        if let s = Self.script {
            c.userContentController.addUserScript(WKUserScript(source: s, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        let v = WKWebView(frame: .zero, configuration: c)
        v.isOpaque = false
        v.backgroundColor = .clear
        v.scrollView.backgroundColor = .clear
        v.scrollView.isScrollEnabled = false
        v.scrollView.bouncesZoom = false
        v.navigationDelegate = context.coordinator
        context.coordinator.load(v, code: code, dark: dark)
        return v
    }

    func updateUIView(_ v: WKWebView, context: Context) {
        context.coordinator.report = report
        context.coordinator.load(v, code: code, dark: dark)
    }

    static func dismantleUIView(_ v: WKWebView, coordinator: Coordinator) {
        v.configuration.userContentController.removeScriptMessageHandler(forName: "mermaid")
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var report: (Result) -> Void
        private var loaded: (code: String, dark: Bool)?

        init(report: @escaping (Result) -> Void) { self.report = report }

        func load(_ v: WKWebView, code: String, dark: Bool) {
            if let l = loaded, l.code == code, l.dark == dark { return }
            loaded = (code, dark)
            guard MermaidView.script != nil else { report(.failed("Mermaid is not in the app.")); return }
            v.loadHTMLString(MermaidView.page(code: code, dark: dark), baseURL: nil)
        }

        func userContentController(_ uc: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let m = message.body as? [String: Any] else { return }
            if let e = m["error"] as? String {
                report(.failed(e))
            } else if let h = m["height"] as? Double {
                report(.drawn(CGFloat(h)))
            }
        }

        /// Links in a diagram (click directives) stay out: only the page itself loads.
        func webView(_ v: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            decisionHandler(action.navigationType == .other ? .allow : .cancel)
        }
    }

    static func page(code: String, dark: Bool) -> String {
        // The code as a JSON string, safe inside a <script> element.
        let data = (try? JSONSerialization.data(withJSONObject: code, options: .fragmentsAllowed)) ?? Data("\"\"".utf8)
        let literal = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "</", with: "<\\/")
        return """
        <!doctype html><html><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
        <style>html,body{margin:0;padding:0;background:transparent}#d{overflow-x:auto;overflow-y:hidden}#d svg{display:block;margin:0 auto;height:auto}</style>
        </head><body><div id="d"></div><script>
        (async () => {
          const post = (m) => window.webkit.messageHandlers.mermaid.postMessage(m);
          try {
            mermaid.initialize({ startOnLoad: false, securityLevel: "strict", theme: "\(dark ? "dark" : "neutral")",
              htmlLabels: false, flowchart: { htmlLabels: false }, fontFamily: "-apple-system, system-ui, sans-serif" });
            const { svg } = await mermaid.render("diagram", \(literal));
            const d = document.getElementById("d");
            d.innerHTML = svg;
            // Shrunk to the screen, but not below 70 %, where labels stop being
            // readable: a wider diagram scrolls sideways.
            const el = d.querySelector("svg"), natural = el.viewBox.baseVal.width;
            const fit = () => { if (natural) el.style.width = Math.max(Math.min(natural, d.clientWidth), natural * 0.7) + "px"; };
            el.style.maxWidth = "none";
            fit();
            addEventListener("resize", fit);
            const size = () => post({ height: Math.ceil(d.getBoundingClientRect().height) });
            new ResizeObserver(size).observe(d);
            size();
          } catch (e) {
            post({ error: String((e && e.message) || e).split("\\n")[0] });
          }
        })();
        </script></body></html>
        """
    }
}
