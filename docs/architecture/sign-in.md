---
type: Concept
title: "Sign-in"
description: "How the app finds a stack and signs in: GET /api/node, single sign-on after RFC 8252 with a PKCE verifier and the broker's one-time code, the inbox token from stackctl's link, and what happens when the session ends."
tags: [architecture, sign-in, sso, oidc, pkce, rfc8252]
aliases: [sso, oauth, native app sign-in]
status: stable
timestamp: "2026-11-30T12:00:00Z"
generated: {by: docs-agent/1, at: "2026-11-30T12:00:00Z"}
sources:
  - Sources/Marathon/Core/SSO.swift
  - Sources/Marathon/Core/BrokerClient.swift
  - Sources/Marathon/Core/Keychain.swift
  - Sources/Marathon/App/AppModel.swift
  - Sources/Marathon/Features/Settings/SignInView.swift
  - xtool.yml
---

# Sign-in

The app signs in to one stack at a time, in two steps: it finds the stack and asks how it lets
apps sign in, then signs in with SSO or the inbox token. Either way it ends up with one value it
sends as `Authorization: Bearer` with every request, and keeps that value with the address in
the keychain.

# How does the app find the stack?

From a link or an address: the QR code or link stackctl shows (`http://10.8.0.2:8791/#token=…`),
or a typed address. `BrokerConfig.parse` accepts http and https, adds `http://` when the scheme is
missing, keeps scheme, host and port, and takes the token from the `#token=` fragment if there is
one. Browsers never send the fragment, and neither does the app: it only reads it.

The app then asks `GET /api/node`, which needs no sign-in:

| Field | Meaning for the app |
|---|---|
| `node`, `address` | The stack's name, shown as "Sign in to …" |
| `sso` | The stack has OIDC set up |
| `ssoApp` | The broker supports the app's SSO sign-in below |
| `tokenSignIn` | The inbox token may sign in (`false` with `BROKER_OIDC_ONLY=true`) |

With these the sign-in screen shows SSO first when `sso` and `ssoApp` are true, and the token
field unless `tokenSignIn` is false.

# How does single sign-on work?

After RFC 8252 (OAuth 2.0 for native apps): the provider sees only the broker, and the broker
hands the app a one-time code that only this app instance can redeem.

```mermaid
sequenceDiagram
  participant A as App
  participant S as System sign-in sheet
  participant B as session-broker
  participant P as OIDC provider
  A->>A: verifier = 32 random bytes, challenge = SHA-256(verifier)
  A->>S: open /api/oidc/login?app=challenge
  S->>B: GET /api/oidc/login?app=challenge
  B-->>S: 302 to the provider, flow cookie with the challenge
  S->>P: sign in
  P-->>S: 302 to /api/oidc/callback
  S->>B: callback with code and the flow cookie
  B->>P: code exchange, ID token checks, allow lists
  B-->>S: 303 to com.dateo.marathon://oidc?code=one-time code
  S-->>A: callback URL
  A->>B: POST /api/oidc/app-session (code, verifier)
  B-->>A: session, expires, user
  A->>A: keychain, then Bearer session on every request
```

1. The app makes a random 32-byte verifier and its challenge, both base64url without padding.
2. `ASWebAuthenticationSession` (SwiftUI's `webAuthenticationSession`) opens
   `/api/oidc/login?app=<challenge>` on the stack's address, sharing the browser's cookies so a
   provider session can be reused. Only a callback on the scheme `com.dateo.marathon` ends the
   sheet.
3. The broker runs its usual OIDC flow with the provider. At the callback it sets no cookie for
   this flow but redirects to `com.dateo.marathon://oidc?code=…`, or `?error=…` with a code the
   app turns into a sentence (`forbidden`, `denied`, `state`, `provider`, `exchange`, `token`).
4. The app posts `{code, verifier}` to `/api/oidc/app-session`. The broker checks that the code
   is known, younger than two minutes and unused, and that SHA-256 of the verifier is the
   challenge; it answers with the session value, its end and the user.
5. The app checks the value with `GET /api/session`, stores it as `method: sso` with `user` and
   `expires`, and enables notifications.

A code that leaks through the URL scheme is useless without the verifier, which never leaves the
app. Closing the sheet cancels without a message.

# How does the token sign-in work?

The app sends the token as `Authorization: Bearer <BROKER_TOKEN>` to `GET /api/session`. A 204
signs in; a 401 says the token does not match. The token is then stored like an SSO session,
with `method: token` and no end.

# What happens when the session ends?

| When | What the app does |
|---|---|
| At launch, the stored SSO session's `expires` has passed | Deletes it, shows the sign-in screen with "Your single sign-on session ended" and the address |
| Any request answers 401 | The same; for a token, "The stack no longer accepts this token; it may have changed" |
| Sign out | Unregisters the phone from push, deletes the keychain item, clears the badge |

On the sign-in screen the app asks the last stack's `/api/node` again, so its methods show at
once. The phone stays registered for push when a session merely ends, so alerts keep arriving.

# Citations

1. `Sources/Marathon/Core/SSO.swift`: verifier, challenge, the sheet, the callback, `/api/oidc/app-session`, the error texts.
2. `Sources/Marathon/Core/BrokerClient.swift`: `BrokerConfig`, `parse`, `NodeInfo`.
3. `Sources/Marathon/App/AppModel.swift`: `signIn`, `sessionEnded`, `signOut`, the expiry check at launch.
4. `Sources/Marathon/Features/Settings/SignInView.swift`: the order of the methods.
5. `Sources/Marathon/Core/Keychain.swift`: where the result is kept.
6. marathon `docs/developer/broker-api.md`, "How does the iOS app sign in?", and `docs/how-to/sign-in-with-oidc.md`: the broker's side.
