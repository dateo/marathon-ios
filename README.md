# marathon for iOS

A native iPhone app for [marathon](https://github.com/dateo/marathon), a product of dateo: answer
your agents' inbox, watch agents and sessions, read and write conversations, see usage, and manage
MCP servers and containers. The stack alerts the phone through Apple push notifications when a new
request lands in the inbox.

The app uses the session broker's UI API (`/api/…`), the same API the web UI uses. Inbox requests
are rendered from the broker's A2UI v1.0 surfaces, so every kind (decision, question, finished turn,
`ask_user`, interrupted, startup question) is answered natively.

## Design

The app follows the dateo Design System, as marathon's web UI and stackctl do
(dateo/marathon `docs/developer/ui-design.md`):

- **Tokens**: every colour from the design system's tokens with its light and dark value
  (`Sources/Marathon/Brand/Theme.swift`); the top bar is the dark frame (`nav-bg`) in both themes;
  agents carry their identity colour `chart-N` everywhere.
- **Type**: IBM Plex Sans for the interface, IBM Plex Mono for data (paths, IDs, code), bundled
  (SIL OFL 1.1, `Sources/Marathon/Resources/Fonts`).
- **Icons**: Lucide (ISC), stroke 2, generated as vector shapes from lucide-react's icon data.
- **Brand**: the marathon mark **Waypoint m**, generated from the brand masters in dateo/marathon
  `docs/images/brand/` (never redrawn); "by dateo" on the sign-in page and in Settings; the app
  icon is the small cut in white on a `brand` tile.
- **Content**: sentence case, the web UI's state words (Decision, Question, Needs you, Working,
  Idle, …), errors that say what happened and what to do.

Regenerate the shapes and the icon from a marathon checkout next to this one:

```bash
python3 -I Scripts/generate_assets.py \
  --brand ../marathon/docs/images/brand \
  --lucide ../marathon/broker/webui/node_modules/lucide-react/dist/esm/icons
Scripts/render_app_icon.sh ../marathon/docs/images/brand/marathon-app-icon.svg
```

## Build and install with xtool

The project is a Swift package laid out for [xtool](https://github.com/xtool-org/xtool), so it builds
on Linux without Xcode.

```bash
xtool setup        # once: Apple ID sign-in and the iOS SDK
xtool dev          # build, sign and install on the connected iPhone
```

- Push notifications need a paid Apple Developer team (the `aps-environment` entitlement in
  `App.entitlements`).
- `bundleID` in `xtool.yml` (`com.dateo.marathon`) is the APNs topic and the scheme the single
  sign-on answer comes back on (`com.dateo.marathon://oidc`).

## Sign in

1. Make the stack reachable from the phone (a VPN such as WireGuard) and allow the phone's address
   (`BROKER_ALLOW`), see marathon's *Use the web UI from your phone*.
2. In the app, scan the sign-in code stackctl shows (Inbox tab, `W`), paste its link, or enter
   the stack's address.
3. Sign in with **SSO** when the stack has OIDC set up, or with the inbox token when the stack
   allows it. With SSO the system's sign-in sheet opens the provider; the stack sends a one-time
   code back to the app, which trades it, with a PKCE verifier only the app knows, for a session
   (marathon `docs/how-to/sign-in-with-oidc.md`, "Sign in from the iOS app"). When the session
   ends, the app asks you to sign in again and keeps the address.
4. Allow notifications. The app registers the phone with the stack (`POST /api/push/register`).

## Notifications

The stack sends them; its owner sets it up with marathon's
`docs/how-to/get-push-notifications-on-iphone.md`. Check with **More › Settings › Send a test
notification**.

| Notification | Answer without opening the app |
|---|---|
| Decision (permission) | **Allow**, **Deny** (Face ID or passcode first) |
| Finished turn | **Reply** with the next prompt |
| Others | A tap opens the request |

While the app is open, the inbox stays live. The badge counts the open requests; alerts for
requests answered elsewhere are removed.

## Layout

| Folder | What |
|---|---|
| `Sources/Marathon/App` | App entry, tabs, `AppModel` (connection, live inbox, session end) |
| `Sources/Marathon/Brand` | Design tokens, type, generated mark and icons, brand views |
| `Sources/Marathon/Core` | `BrokerClient`, single sign-on, API models, `JSONValue`, keychain |
| `Sources/Marathon/A2UI` | Native renderer for the broker's A2UI surfaces |
| `Sources/Marathon/Push` | APNs registration, notification actions |
| `Sources/Marathon/Features` | Inbox, Agents, Conversation, Sessions, Usage, MCP, Containers, Settings |
| `Scripts` | Generators for the mark, the icons and the app icon |

## Not yet

- The agent's terminal (the web UI's Terminal page); use the web UI for it.
