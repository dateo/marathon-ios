---
type: Concept
title: "Security model"
description: "What the app keeps and how: the keychain item readable after first unlock on this device only, Bearer headers and no cookies, plain HTTP over a VPN and the transport exception, notification actions behind device authentication, and nothing secret in logs."
tags: [architecture, security, keychain, ats, tokens]
aliases: [security, keychain, app transport security]
status: stable
timestamp: "2026-11-30T12:00:00Z"
generated: {by: docs-agent/1, at: "2026-11-30T12:00:00Z"}
sources:
  - Sources/Marathon/Core/Keychain.swift
  - Sources/Marathon/Core/BrokerClient.swift
  - Sources/Marathon/Core/SSO.swift
  - Sources/Marathon/App/AppModel.swift
  - Sources/Marathon/Push/PushManager.swift
  - Sources/Marathon/Features/Terminal/TerminalScreen.swift
  - Info.plist
---

# Security model

Whoever holds what the app holds can approve commands in your agents, write into their
sessions and open their terminal. The app therefore keeps one secret, in one place, sends it
only to the stack it came from, and asks for the phone's owner before it acts from a
notification. The stack's own model (listeners, `BROKER_ALLOW`, tokens, OIDC) is marathon's
[Security model](https://github.com/dateo/marathon/blob/main/docs/architecture/security.md).

```mermaid
flowchart LR
  subgraph phone["iPhone"]
    app["marathon app"]
    kc[("Keychain<br/>after first unlock,<br/>this device only")]
    app --- kc
  end
  subgraph vpn["VPN such as WireGuard"]
    ui[":8791 UI listener<br/>BROKER_ALLOW, then Bearer"]
  end
  idp(["OIDC provider"])
  app -->|"plain HTTP inside the VPN<br/>Authorization: Bearer"| ui
  app -.->|"system sign-in sheet"| idp
```

# What does the app keep, and where?

| What | Where | Protection |
|---|---|---|
| The stack's address and the inbox token or SSO session, the method, the SSO user and the session's end | One keychain item (`marathon.broker` / `connection`) | `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`: never in backups to another device or in iCloud Keychain; readable once the phone was unlocked after a restart |
| The last address, for the sign-in screen | `UserDefaults` (`lastAddress`) | Not secret |
| The APNs device token | In memory | Sent to the stack only |

The keychain item is readable after the first unlock, not only while the phone is unlocked, so
that Allow, Deny and Reply on a notification can send the answer while the phone is locked
again. The item is deleted when the session ends, on a 401, and at sign-out.

# How is the secret sent?

Only as `Authorization: Bearer` to the stack's address the user signed in to. The broker
client's URL session keeps no cookies (`httpCookieStorage = nil`, `httpShouldSetCookies = false`), so no
broker cookie can be replayed, and the broker's checks for cookie sessions do not apply. The
terminal's WebSocket carries the same header. The token in stackctl's link sits in the URL
fragment; the app reads it from the link and never sends the fragment.

# Why plain HTTP, and what makes it acceptable?

The broker speaks plain HTTP and is reached over a VPN or the local network, usually by IP
address, where no certificate fits. `Info.plist` therefore sets App Transport Security's
`NSAllowsArbitraryLoads` and `NSAllowsLocalNetworking`. The protection is the network: run the
broker on a WireGuard (or other VPN) interface, and list only your devices in `BROKER_ALLOW`.
Over the open internet without a VPN, the token or session would travel readable; don't do
that. A stack behind HTTPS works too: the app keeps `https` addresses as they are.

# How is single sign-on protected?

- The provider's sign-in happens in the system sheet, not in the app, so the app never sees the
  password or second factor.
- PKCE between app and broker: the broker's one-time code is useless without the verifier, which
  stays in the app's memory. The code lives two minutes and is used up by any attempt.
- The session value expires after the stack's `BROKER_OIDC_SESSION_HOURS`; the app also checks
  `expires` at launch and deletes an expired one.

# Who may act from a notification?

All three actions (Allow, Deny, Reply) carry `authenticationRequired`: iOS asks for Face ID,
Touch ID or the passcode before the app runs them, even with the phone unlocked. Deny is marked
destructive. Notifications themselves show the agent name and the request's summary on the lock
screen; iOS's notification preview settings decide who can read them.

# What about logs?

The app writes no logs of its own: no `print`, `NSLog` or `Logger` calls. Errors are shown to
the user and carry the broker's message, never the token. The device token goes to the broker,
which shows only its last 8 characters back. Settings shows the session's user and end, never
the token or session value.

# What can the terminal do?

The terminal is the agent's tmux with the full power of its shell. It opens only with the
stored Bearer value, through the host worker, and ends when the app leaves the screen. Anyone
holding the unlocked phone with the app signed in can use it.

# Which permissions does the app ask for?

| Permission | Why | When |
|---|---|---|
| Notifications | Alerts for new requests | After the first sign-in |
| Camera | Scanning stackctl's sign-in code | On the first scan |
| Local network | Reaching the broker on the local network or VPN | On the first connection |

# Citations

1. `Sources/Marathon/Core/Keychain.swift`: the item, its accessibility, delete.
2. `Sources/Marathon/Core/BrokerClient.swift`: Bearer header, no cookies, `parse` drops the fragment.
3. `Sources/Marathon/Core/SSO.swift`: verifier, the system sheet.
4. `Sources/Marathon/App/AppModel.swift`: expiry at launch, `sessionEnded`, `signOut`, `lastAddress`.
5. `Sources/Marathon/Push/PushManager.swift`: `authenticationRequired` on every action.
6. `Sources/Marathon/Features/Terminal/TerminalScreen.swift`: the terminal's Bearer header.
7. `Info.plist`: ATS exception, camera and local network texts.
