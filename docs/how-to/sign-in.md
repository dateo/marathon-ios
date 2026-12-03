---
type: Howto
title: "How do I sign in to my stack?"
description: "Sign in with SSO first, or scan stackctl's sign-in code, paste its link or type the address; the inbox token; what BROKER_ALLOW and a VPN have to do with it; stacks that allow only OIDC; signing out."
tags: [howto, sign-in, sso, oidc, qr-code, token]
aliases: [login, sso, single sign-on, qr code, broker token]
status: stable
timestamp: "2026-11-30T12:00:00Z"
generated: {by: docs-agent/1, at: "2026-11-30T12:00:00Z"}
sources:
  - Sources/Marathon/Features/Settings/SignInView.swift
  - Sources/Marathon/Features/Settings/QRScannerView.swift
  - Sources/Marathon/Features/Settings/SettingsView.swift
  - Sources/Marathon/Core/SSO.swift
  - Sources/Marathon/Core/BrokerClient.swift
  - Sources/Marathon/App/AppModel.swift
  - Info.plist
---

# How do I sign in to my stack?

Make the stack reachable from the phone, allow the phone's address on the stack, then tap
**Sign in with SSO** and scan the code stackctl shows. The app finds the stack, opens your
provider's sign-in, and comes back signed in. Without SSO, the same code signs in with the
stack's inbox token.

# Before you start

- The stack runs and its broker is published on an address the phone can reach, best on a VPN
  such as WireGuard. The broker speaks plain HTTP; marathon's
  [Use the web UI from your phone](https://github.com/dateo/marathon/blob/main/docs/how-to/use-the-web-ui-from-your-phone.md)
  sets this up (`BROKER_BIND`).
- The phone's address, or its network, is in the stack's `BROKER_ALLOW`. Otherwise every
  request ends with "This phone may not use the stack inbox".
- For SSO: the stack has OIDC set up
  ([Sign in with OIDC](https://github.com/dateo/marathon/blob/main/docs/how-to/sign-in-with-oidc.md)),
  your account is allowed there, and the phone reaches the provider too.

# Steps

1. **Open the app.** The sign-in screen has **Sign in with SSO** first, then **Scan sign-in
   code**, **Paste sign-in link**, and a field for the stack's address.
2. **Show the code on the stack.** In stackctl, open the **Inbox** tab and press `W`. It shows the
   stack's address, a sign-in link and a QR code.
3. **Tap Sign in with SSO.** Without an address yet, the camera opens (allow it once): point it
   at the code. The app asks the stack how it signs in (`GET /api/node`) and opens the provider
   in the system sign-in sheet. Sign in there; the sheet closes and the app shows the **Inbox**.
4. **Or use the code without SSO.** **Scan sign-in code** or **Paste sign-in link** read the
   address and the token from the link (`http://10.8.0.2:8791/#token=…`). When the stack allows
   the token, the app signs in with it right away. You can also type the address and press
   **Continue**; then choose **Sign in with SSO**, or enter the inbox token (`BROKER_TOKEN` from
   the stack's `.env`) and press **Sign in**.
5. **Allow notifications** when the app asks. It then registers the phone with the stack, see
   [Get notifications](get-notifications.md).

The app keeps the address. Next time, the sign-in screen asks that stack again and shows its
sign-in methods straight away, SSO first; **Use another stack** goes back to the first step.

# Which sign-in does the app choose?

| The stack offers | Scan or paste the code | Tap Sign in with SSO |
|---|---|---|
| SSO and the token | Signs in with the link's token | Opens the provider |
| SSO only (`BROKER_OIDC_ONLY=true`) | Opens the provider right away; the link's token is ignored | Opens the provider |
| The token only | Signs in with the link's token | Says the stack has no single sign-on and asks for the token |
| SSO, but the broker is older than the app's sign-in | Signs in with the link's token where allowed | A banner says to update the broker; the token field stays where allowed |

# Which address must I use for SSO?

The address the stack's `BROKER_OIDC_REDIRECT_URL` starts with. The broker's sign-in keeps its
state in a cookie for the address the sheet opens; if the app opens the stack under another
address (an IP address instead of the host name, another port), the cookie does not come back
and the sign-in ends on the web sign-in page. Closing that sheet just cancels.

# Can I try the app without a stack?

Yes. **Try the demo** on the first sign-in screen opens every page with sample agents, requests,
conversations, sessions, usage, teams and channels, all on the phone; nothing connects anywhere.
Answer the sample requests, write to a session, open the terminal. Sign out under **More ›
Settings** to connect your own stack.

# How do I check it worked?

The app shows the **Inbox** tab. **More › Settings** shows the stack's address and either
**Signed in as** with the time the session ends (SSO) or **Signed in with the inbox token**.

# What happens when the session ends?

An SSO session lasts as long as the stack's `BROKER_OIDC_SESSION_HOURS` (12 hours by default).
When it ends, or the stack's token changes, the next request is refused and the app shows the
sign-in screen with the reason, keeping the address: tap **Sign in with SSO** again. Notifications
keep arriving meanwhile, because the phone stays registered.

# How do I sign out?

**More › Settings › Sign out**, then confirm. The app removes the phone's registration from the
stack, forgets the token or session and clears the badge. The phone gets no more alerts from
the stack until you sign in again.

# What if it does not work?

| What you see | What it means | What to do |
|---|---|---|
| "The stack at … does not answer" | The phone does not reach the broker | Check the VPN, the address and `BROKER_BIND` |
| "This phone may not use the stack inbox" (403) | The phone's address is not in `BROKER_ALLOW` | Add it, or its VPN network, on the stack |
| "This is not a stack address" | The text is not an http or https address | Enter it like `http://10.8.0.2:8791`, or scan the code |
| "This token does not match the stack's BROKER_TOKEN" | Wrong or changed token | Scan the code again |
| "This stack cannot sign in apps through SSO yet" | The broker predates the app's SSO sign-in (`/api/node` has no `ssoApp`) | Update the stack |
| "This stack offers no sign-in the app can use" | Neither SSO nor the token is allowed | Ask the stack's owner to set up SSO or allow the token |
| "… this stack does not allow your account" | You signed in at the provider, but no allow list matches | Ask for an allowed role or group |
| "The sign-in took too long or was started twice" | The broker's state check failed | Try again, at the redirect URL's address |
| The sheet shows the web sign-in page | The app opened the stack at another address than the redirect URL | Use that address |
| "The camera is not available" | Camera access is off for the app | Allow it in iOS Settings, or paste the link |

More: [Troubleshoot the app](troubleshoot.md).

# Limitations

- The app keeps one stack at a time.
- An SSO session cannot be renewed in the background; signing in again is the only renewal.

# Citations

1. `Sources/Marathon/Features/Settings/SignInView.swift`: the two steps, the order of the methods, `connect`, the messages.
2. `Sources/Marathon/Core/SSO.swift`: the SSO flow and its error texts.
3. `Sources/Marathon/Core/BrokerClient.swift`: `BrokerConfig.parse` (the link), `NodeInfo`, the 401 and 403 texts.
4. `Sources/Marathon/App/AppModel.swift`: keeping the address, the session end, sign-out.
5. `Sources/Marathon/Features/Settings/QRScannerView.swift`: the camera.
6. marathon `docs/how-to/sign-in-with-oidc.md`, "Sign in from the iOS app": the broker's side.
