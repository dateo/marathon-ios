import AuthenticationServices
import SwiftUI
import UIKit

/// The dateo LoginPage on a phone: a `nav-bg` band with the reversed lockup,
/// then the form. First the stack (scan stackctl's sign-in code, paste its link
/// or type the address), then how to sign in: single sign-on first when the
/// stack has it, the inbox token when the stack allows it.
struct SignInView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.webAuthenticationSession) private var webAuth

    @State private var address = ""
    @State private var token = ""
    @State private var node: NodeInfo?
    @State private var baseURL: URL?
    @State private var busy: String?
    @State private var error: String?
    @State private var scanning = false
    /// The scan was started by Sign in with SSO.
    @State private var scanForSSO = false
    @FocusState private var focus: Field?

    enum Field { case address, token }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                brandBand
                VStack(alignment: .leading, spacing: Theme.space(4)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sign in").font(.custom(Plex.semibold, size: 24, relativeTo: .title)).foregroundStyle(Theme.fg)
                        Text(node.map { "to \($0.name)" } ?? "to your stack").font(.bodyText).foregroundStyle(Theme.fgMuted)
                    }
                    if let reason = model.signInReason, error == nil {
                        Banner(tone: .warning, title: reason)
                    }
                    if let error {
                        Banner(tone: .danger, title: error)
                    }
                    if node == nil { stackStep } else { methodStep }
                }
                .frame(maxWidth: 380, alignment: .leading)
                .padding(.horizontal, Theme.space(6))
                .padding(.vertical, Theme.space(8))
                footer
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.bgSurface)
        .font(.bodyText)
        .tint(Theme.brand)
        // The stack signed in to last: ask it again how it signs in, so the
        // sign-in methods (SSO first) are the first thing shown.
        .task {
            if address.isEmpty { address = model.lastAddress }
            if node == nil, !model.lastAddress.isEmpty {
                await connect(link: model.lastAddress, startSSO: false)
            }
        }
        .sheet(isPresented: $scanning) {
            QRScannerView { code in
                scanning = false
                address = code
                Task {
                    // Let the camera sheet close before the sign-in sheet opens.
                    try? await Task.sleep(for: .milliseconds(600))
                    let sso = scanForSSO
                    scanForSSO = false
                    await connect(link: code, wantsSSO: sso)
                }
            }
            .ignoresSafeArea()
        }
    }

    // MARK: Parts

    private var brandBand: some View {
        ZStack(alignment: .bottomLeading) {
            Theme.navBg.ignoresSafeArea(edges: .top)
            MarathonMark(kind: .wordmarkByDateo, height: 40, onDark: true)
                .padding(.horizontal, Theme.space(6))
                .padding(.bottom, Theme.space(5))
        }
        .frame(height: 96)
    }

    /// Step 1: which stack.
    @ViewBuilder private var stackStep: some View {
        // Single sign-on first (LoginPage). Without an address yet, it scans
        // stackctl's code for one, then goes on to the provider.
        Button {
            if BrokerConfig.parse(link: address) != nil {
                Task { await connect(link: address, wantsSSO: true) }
            } else {
                scanForSSO = true
                scanning = true
            }
        } label: { ButtonLabel("Sign in with SSO", icon: .logIn, busy: busy == "connect" || busy == "sso") }
            .buttonStyle(.primary)
            .disabled(busy != nil)
        Button { scanning = true } label: { ButtonLabel("Scan sign-in code", icon: .qrCode) }
            .buttonStyle(.standard)
        Button {
            if let s = UIPasteboard.general.string { address = s; Task { await connect(link: s) } }
        } label: { ButtonLabel("Paste sign-in link", icon: .clipboardPaste) }
            .buttonStyle(.standard)
        Text("In stackctl, press W on the Inbox tab: it shows the code and the link.")
            .font(.captionText).foregroundStyle(Theme.fgSubtle)

        divider("or enter the address")
        VStack(alignment: .leading, spacing: 6) {
            Text("Stack address").font(.labelText).foregroundStyle(Theme.fg)
            TextField("http://10.8.0.2:8791…", text: $address)
                .font(.data)
                .keyboardType(.URL).textContentType(.URL)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($focus, equals: .address)
                .submitLabel(.continue)
                .onSubmit { Task { await connect(link: address) } }
                .inputStyle()
        }
        Button { Task { await connect(link: address) } } label: { ButtonLabel("Continue", busy: busy == "connect") }
            .buttonStyle(.standard)
            .disabled(address.trimmingCharacters(in: .whitespaces).isEmpty || busy != nil)
        Text("The stack speaks plain HTTP: reach it over a VPN such as WireGuard, and add this phone's address to BROKER_ALLOW.")
            .font(.captionText).foregroundStyle(Theme.fgSubtle)

        divider("no stack yet")
        Button { Task { await tryDemo() } } label: { ButtonLabel("Try the demo", icon: .play, busy: busy == "demo") }
            .buttonStyle(.standard)
            .disabled(busy != nil)
        Text("Sample agents, requests and conversations on this phone only; nothing connects anywhere.")
            .font(.captionText).foregroundStyle(Theme.fgSubtle)
    }

    /// Step 2: single sign-on first, then the inbox token.
    @ViewBuilder private var methodStep: some View {
        let n = node!
        if n.sso == true {
            if n.ssoApp == true {
                Button { Task { await signInSSO() } } label: { ButtonLabel("Sign in with SSO", icon: .logIn, busy: busy == "sso") }
                    .buttonStyle(.primary)
                    .disabled(busy != nil)
            } else {
                Banner(tone: .warning, title: "This stack cannot sign in apps through SSO yet.",
                       message: "Update the stack's session broker; until then sign in on the web, or with the inbox token if the stack allows it.")
            }
        }
        if n.tokenSignIn != false {
            if n.sso == true { divider("or with the inbox token") }
            VStack(alignment: .leading, spacing: 6) {
                Text("Inbox token").font(.labelText).foregroundStyle(Theme.fg)
                SecureField("BROKER_TOKEN from the stack's .env…", text: $token)
                    .font(.data)
                    .textContentType(.password)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($focus, equals: .token)
                    .submitLabel(.go)
                    .onSubmit { Task { await signInToken() } }
                    .inputStyle()
            }
            Button { Task { await signInToken() } } label: { ButtonLabel("Sign in", busy: busy == "token") }
                .buttonStyle(DateoButtonStyle(role: n.sso == true && n.ssoApp == true ? .standard : .primary))
                .disabled(token.isEmpty || busy != nil)
        } else if n.sso != true {
            Banner(tone: .danger, title: "This stack offers no sign-in the app can use.",
                   message: "Ask its owner to set up single sign-on or allow the inbox token.")
        }
        Button("Use another stack") {
            node = nil
            baseURL = nil
            token = ""
            error = nil
        }
        .font(.labelText)
        .foregroundStyle(Theme.brand)
        .frame(minHeight: Theme.targetTouch)
    }

    @ViewBuilder private var footer: some View {
        VStack(spacing: 4) {
            if let baseURL {
                Text(baseURL.absoluteString).font(.dataSmall).foregroundStyle(Theme.fgSubtle)
            }
            Text("marathon \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                .font(.captionText).foregroundStyle(Theme.fgSubtle)
        }
        .padding(.bottom, Theme.space(6))
    }

    private func divider(_ text: String) -> some View {
        HStack(spacing: Theme.space(3)) {
            Rectangle().fill(Theme.border).frame(height: 1)
            Text(text).font(.captionText).foregroundStyle(Theme.fgSubtle).fixedSize()
            Rectangle().fill(Theme.border).frame(height: 1)
        }
        .accessibilityHidden(true)
    }

    // MARK: Actions

    /// Finds the stack behind a link or address and goes on with the way it
    /// signs in: a link's token when the stack allows it, otherwise single
    /// sign-on right away (`startSSO`), so an SSO-only stack needs one tap.
    private func connect(link: String, startSSO: Bool = true, wantsSSO: Bool = false) async {
        guard let c = BrokerConfig.parse(link: link) else {
            error = "This is not a stack address. Enter it like http://10.8.0.2:8791, or scan the code stackctl shows."
            return
        }
        busy = "connect"
        error = nil
        let n: NodeInfo
        do {
            n = try await BrokerClient.node(at: c.baseURL)
        } catch {
            busy = nil
            self.error = "The stack at \(c.baseURL.absoluteString) does not answer: \(error.localizedDescription) Check the address and that this phone reaches it (VPN)."
            Haptics.error()
            return
        }
        busy = nil
        baseURL = c.baseURL
        node = n
        let ssoReady = n.sso == true && n.ssoApp == true
        if wantsSSO, ssoReady {
            await signInSSO()
        } else if wantsSSO, n.sso != true {
            error = n.tokenSignIn == false
                ? "This stack offers no sign-in the app can use. Ask its owner to set up single sign-on."
                : "This stack has no single sign-on. Sign in with its inbox token below."
            if n.tokenSignIn != false { token = c.token; focus = .token }
        } else if !c.token.isEmpty, n.tokenSignIn != false {
            token = c.token
            await signInToken()
        } else if ssoReady, startSSO {
            await signInSSO()
        } else if n.sso != true {
            focus = .token
        }
    }

    private func tryDemo() async {
        busy = "demo"
        defer { busy = nil }
        do {
            try await model.signIn(.demo)
            Haptics.success()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func signInToken() async {
        guard let baseURL, !token.isEmpty else { return }
        busy = "token"
        error = nil
        defer { busy = nil }
        do {
            try await model.signIn(BrokerConfig(baseURL: baseURL, token: token, method: .token))
            Haptics.success()
        } catch let e as BrokerError where e.isUnauthorized {
            error = "This token does not match the stack's BROKER_TOKEN. Copy the sign-in link again in stackctl, or scan its code."
            Haptics.error()
        } catch {
            self.error = error.localizedDescription
            Haptics.error()
        }
    }

    private func signInSSO() async {
        guard let baseURL else { return }
        busy = "sso"
        error = nil
        defer { busy = nil }
        do {
            let c = try await SSO.signIn(baseURL: baseURL, using: webAuth)
            try await model.signIn(c)
            Haptics.success()
        } catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin {
            // Closed the sheet: nothing to report.
        } catch {
            self.error = error.localizedDescription
            Haptics.error()
        }
    }
}

extension View {
    /// A text input: `bg-surface`, `control-border`, `radius-md`, 44 pt on touch.
    func inputStyle() -> some View {
        self
            .padding(.horizontal, Theme.space(3))
            .frame(minHeight: Theme.targetTouch)
            .background(Theme.bgSurface, in: RoundedRectangle(cornerRadius: Theme.radiusMd))
            .overlay(RoundedRectangle(cornerRadius: Theme.radiusMd).stroke(Theme.controlBorder, lineWidth: 1))
    }
}
