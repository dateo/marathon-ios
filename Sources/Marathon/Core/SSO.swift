import AuthenticationServices
import CryptoKit
import Foundation
import SwiftUI

/// Single sign-on for the app (RFC 8252): the system browser sheet signs in at
/// the stack's provider through the broker (`/api/oidc/login?app=<challenge>`);
/// the broker sends a one-time code to `com.dateo.marathon://oidc`, and the app
/// trades it with its verifier for a session (`POST /api/oidc/app-session`).
enum SSO {
    static let callbackScheme = "com.dateo.marathon"

    struct Session: Decodable { var session: String; var expires: String; var user: String }

    enum Failure: LocalizedError {
        case provider(String)
        case noCode

        var errorDescription: String? {
            switch self {
            case .provider(let code):
                switch code {
                case "forbidden": return "You signed in at the provider, but this stack does not allow your account. Ask its owner for one of the allowed roles or groups, or to add your verified e-mail address."
                case "denied": return "The sign-in provider did not sign you in. Try again."
                case "state": return "The sign-in took too long or was started twice. Try again."
                case "provider": return "The sign-in provider cannot be reached from the stack right now. Try again in a moment."
                case "exchange": return "The stack could not complete the sign-in with the provider. Try again; if it keeps failing, its owner should check the client secret."
                case "token": return "The provider's answer could not be verified, so nobody was signed in. Try again."
                default: return "The sign-in did not complete (\(code)). Try again."
                }
            case .noCode:
                return "The sign-in came back without a code. Try again; if it keeps happening, the stack is older than this app."
            }
        }
    }

    static func verifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64url(Data(bytes))
    }

    static func challenge(for verifier: String) -> String {
        base64url(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    static func base64url(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    /// Signs in through the provider and returns the stack's session for this app.
    @MainActor
    static func signIn(baseURL: URL, using session: WebAuthenticationSession) async throws -> BrokerConfig {
        let v = verifier()
        var c = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        c.path = "/api/oidc/login"
        c.queryItems = [URLQueryItem(name: "app", value: challenge(for: v))]
        let callback = try await session.authenticate(using: c.url!, callbackURLScheme: callbackScheme,
                                                      preferredBrowserSession: .shared)
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let err = items.first(where: { $0.name == "error" })?.value { throw Failure.provider(err) }
        guard let code = items.first(where: { $0.name == "code" })?.value else { throw Failure.noCode }

        let probe = BrokerClient(config: BrokerConfig(baseURL: baseURL, token: ""))
        let data = try await probe.data("POST", "/api/oidc/app-session",
                                        body: try JSONEncoder().encode(["code": code, "verifier": v]))
        let s = try JSONDecoder().decode(Session.self, from: data)
        return BrokerConfig(baseURL: baseURL, token: s.session, method: .sso, user: s.user,
                            expires: BrokerClient.parseDate(s.expires))
    }
}
