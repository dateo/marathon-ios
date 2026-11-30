# marathon for iOS

A native iPhone app for [marathon](https://github.com/dateo/marathon): answer your Claude Code
agents' inbox, watch agents and sessions, read and write conversations, see usage, and manage MCP
servers and containers. It gets push notifications through APNs when a new request lands in the
inbox.

It talks to the session-broker's UI API (`/api/…`) with `BROKER_TOKEN` as a Bearer token, the
same API the web UI uses. Inbox requests are rendered from the broker's A2UI v1.0 surfaces, so every
inbox kind (permission, question, finished turn, `ask_user`, interrupted, startup question) is
answered natively.

## Build and install with xtool

The project is a Swift package laid out for [xtool](https://github.com/xtool-org/xtool), so it builds
on Linux without Xcode.

```bash
xtool setup        # once: Apple ID sign-in and the iOS SDK
xtool dev          # build, sign and install on the connected iPhone
```

- Push notifications need a **paid Apple Developer team**: a free Apple ID cannot sign the
  `aps-environment` entitlement (`App.entitlements`).
- `bundleID` in `xtool.yml` (`com.dateo.marathon`) must be an App ID of your team, and the
  broker's APNs topic must match it (the app sends its bundle ID when it registers).

## Sign in

1. Make the broker reachable from the phone (VPN such as WireGuard), and allow the phone's address
   (`BROKER_ALLOW`). See marathon's *Use the web UI from your phone*.
2. In stackctl press `W`, then in the app **Scan sign-in QR code** (or paste the link, or type the
   address and `BROKER_TOKEN`).
3. Allow notifications when asked. The app registers its device token with the broker
   (`POST /api/push/register`).

## Push notifications

The broker sends the pushes; set it up with marathon's
`docs/how-to/get-push-notifications-on-iphone.md` (APNs key `.p8`, key ID, team ID, topic). Then
**More → Settings → Send a test notification**.

| Notification | Actions without opening the app |
|---|---|
| Permission | **Allow**, **Deny** (Face ID / passcode required) |
| Finished turn | **Reply** with the next prompt |
| Others | Tap opens the request |

While the app is open, the inbox stays live by long-polling `/api/inbox`. The badge counts the
open requests, and notifications for requests answered elsewhere are removed.

## Layout

| Folder | What |
|---|---|
| `Sources/Marathon/App` | App entry, tabs, `AppModel` (connection, live inbox) |
| `Sources/Marathon/Core` | `BrokerClient`, API models, `JSONValue`, keychain |
| `Sources/Marathon/A2UI` | Native renderer for the broker's A2UI surfaces |
| `Sources/Marathon/Push` | APNs registration, notification actions |
| `Sources/Marathon/Features` | Inbox, Agents, Chat, Sessions, Usage, MCP, Containers, Settings |

## Not yet

- The agent's tmux terminal (the web UI's Terminal page); use the web UI for it.
- OIDC sign-in; the app signs in with the broker token.
