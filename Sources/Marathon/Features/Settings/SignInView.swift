import SwiftUI
import UIKit

/// Sign in with the link stackctl shows (`W`): scan its QR code, paste it, or
/// enter the address and token by hand.
struct SignInView: View {
    @Environment(AppModel.self) private var model
    @State private var address = ""
    @State private var token = ""
    @State private var busy = false
    @State private var error: String?
    @State private var scanning = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("marathon").font(.largeTitle.bold())
                        Text("Answer your Claude Code agents from your phone. In stackctl, press **W** and scan the sign-in QR code.")
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }
                Section {
                    Button { scanning = true } label: { Label("Scan sign-in QR code", systemImage: "qrcode.viewfinder") }
                    Button {
                        if let s = UIPasteboard.general.string { address = s; Task { await signIn() } }
                    } label: { Label("Paste sign-in link", systemImage: "doc.on.clipboard") }
                }
                Section {
                    TextField("http://10.8.0.2:8791", text: $address)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("BROKER_TOKEN (not needed with a #token link)", text: $token)
                } header: {
                    Text("By hand")
                } footer: {
                    Text("The broker speaks plain HTTP: reach it over a VPN such as WireGuard, and add this phone's address to BROKER_ALLOW.")
                }
                Section {
                    Button {
                        Task { await signIn() }
                    } label: {
                        HStack { if busy { ProgressView() }; Text("Sign in").bold() }.frame(maxWidth: .infinity)
                    }
                    .disabled(address.isEmpty || busy)
                }
                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Sign in")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $scanning) {
                QRScannerView { code in
                    scanning = false
                    address = code
                    Task { await signIn() }
                }
                .ignoresSafeArea()
            }
        }
    }

    private func signIn() async {
        guard let c = BrokerConfig.parse(link: address, token: token) else {
            error = "Enter the broker address and its token, or use the sign-in link with #token=…"
            return
        }
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await model.signIn(c)
            Haptics.success()
        } catch {
            self.error = error.localizedDescription
            Haptics.error()
        }
    }
}
