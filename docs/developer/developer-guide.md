---
type: Howto
title: "Developer guide"
description: "How the app is put together: the layout of Sources/Marathon, AppModel, the broker client, how an A2UI surface is rendered, polling, notifications, and how to try a change."
tags: [developer, build, swiftui, a2ui, workflow]
aliases: [development, contributing, code tour]
status: stable
timestamp: "2026-11-30T12:00:00Z"
generated: {by: docs-agent/1, at: "2026-11-30T12:00:00Z"}
sources:
  - Package.swift
  - xtool.yml
  - Sources/Marathon/App/MarathonApp.swift
  - Sources/Marathon/App/AppModel.swift
  - Sources/Marathon/Core/BrokerClient.swift
  - Sources/Marathon/Core/JSONValue.swift
  - Sources/Marathon/Core/Models.swift
  - Sources/Marathon/A2UI/A2UISurface.swift
  - Sources/Marathon/A2UI/A2UISurfaceView.swift
  - Sources/Marathon/UI/Common.swift
  - Sources/Marathon/Features/Chat/ChatView.swift
  - Sources/Marathon/Features/Containers/HostJobs.swift
---

# Developer guide

The app is one Swift package target, `Marathon`, built by xtool into an iOS app. It is plain
SwiftUI with Apple's frameworks and one dependency, SwiftTerm, for the terminal. This page
walks through how the parts fit and how to try a change.

# What do I need?

- A Swift 6 toolchain and xtool, see [Install the app with xtool](../how-to/install-the-app-with-xtool.md).
- An iPhone to run it on. The app uses camera, keychain, push and the system sign-in sheet;
  there is no simulator run in this setup.
- A marathon stack to talk to; best a test broker, see marathon's
  [Run a test broker](https://github.com/dateo/marathon/blob/main/docs/developer/test-broker.md),
  published on an address the phone reaches and with the phone in its `BROKER_ALLOW`.
- For the mark and icons: a marathon checkout next to this one, see [Assets](assets.md).

# How is the code laid out?

| Folder | What |
|---|---|
| `App/` | `MarathonApp` (entry, `RootView` with the tabs, `MoreView`), `AppModel` (connection, live inbox, notification routing) |
| `Core/` | `BrokerClient` and `BrokerConfig`, `SSO`, `Keychain`, the API models (`Inbox.swift`, `Models.swift`), `JSONValue` |
| `A2UI/` | `A2UISurface` (the parsed surface and its data model) and `A2UISurfaceView` (the native renderer) |
| `Push/` | `PushManager` (registration, categories), `AppDelegate` (APNs callbacks, notification actions) |
| `Features/` | One folder per screen: Inbox, Agents, Chat (the conversation), Sessions, Usage, MCP, Containers (with `HostJobs`), Terminal, Settings (with sign-in and the QR scanner) |
| `Brand/` | `Theme` (tokens, type, appearance), the generated `MarathonMark` and `LucideIcons`, `BrandViews` |
| `UI/` | Shared components (`StatusBadge`, `EmptyState`, `Banner`, buttons, `Card`, `FlowLayout`, `Format`, `polling`), `MarkdownText` with its parser `Markdown` (`MarkdownBlocks.swift`), and `MermaidBlock` |

The full tree is in [Repository layout](repository-layout.md).

# How does state flow?

`AppModel.shared` is the one app-wide `@Observable` object, put into the environment by
`MarathonApp`. It holds:

- `config` and `client`: the stored `BrokerConfig` (address, Bearer value, method, SSO user and
  end) and a `BrokerClient` for it. `config == nil` shows `SignInView`; otherwise the tabs.
- `items`, `inboxVersion`, `inboxError`: the inbox, kept live by `runInbox`.
- `tab` and `inboxPath`: so a tapped notification can switch to the Inbox tab and open its
  request.
- `push`: the `PushManager`.

Sign-in, the end of a session (`sessionEnded`, on any 401) and sign-out go through it. Every
screen other than the inbox keeps its own state and loads it itself.

# How does the app talk to the broker?

`BrokerClient` is a thin, `Sendable` struct over `URLSession`: `get` decodes a typed answer,
`post` encodes a body and returns the answer as `JSONValue`, `data` is the raw call. It sets
`Authorization: Bearer`, `Accept: application/json` and, with a body, `Content-Type`. Non-2xx
answers throw `BrokerError.http(status, message)` with the broker's `error` text; its
`errorDescription` has the user-facing sentences for 401 and 403. Dates are decoded from
RFC 3339 strings (with or without fractions) or Unix seconds or milliseconds.

Typed models in `Models.swift` cover activity, conversations, sessions, containers, jobs, MCP
and usage. Where the broker passes data through that it does not type (A2UI surfaces, reports,
transcripts) the app keeps it as `JSONValue`, which also writes MCP entries back exactly as read.

# How is an inbox request rendered?

Each inbox item carries its A2UI v1.0 messages in `a2ui`. `A2UISurface` takes the
`createSurface` message, indexes its components by ID, picks `root` (or the first component) and
keeps the `dataModel` as a mutable `JSONValue`. Only the Basic Catalog components the broker uses
are known:

| Component | Drawn as |
|---|---|
| `Card`, `Column` | A vertical stack of the children |
| `Row` | A wrapping row (`FlowLayout`); a Row of only buttons is the action bar instead |
| `Text` | `MarkdownText`; the `caption` variant as subtle caption text |
| `TextField` | A text field bound to its `@path`; `longText` grows to 12 lines, `number` uses the decimal pad |
| `ChoicePicker` | Chips (`displayStyle: chips`) or a list with radio buttons, or check boxes for `multipleSelection` |
| `Button` | Inline outlined button; buttons in a button Row go to the action bar |

Bindings are `{"@path": "/…"}` into the data model; typing and choosing write there. The action
bar collects the buttons of every button Row, primary first, as the web UI's footer does; a
button whose event ends in `.deny` is drawn as danger. When a button is tapped,
`A2UISurface.resolve` replaces every binding in the button's action context with the current
value, and `BrokerClient.action` posts
`{version: "1.0", action: {name, surfaceId, sourceComponentId, timestamp, context}}` to
`/api/action`, with the inbox item's ID as `surfaceId`. `InboxItemView` builds the surface once
per item, so a refresh of the inbox does not wipe what the user typed.

New kinds of inbox items need no app change as long as they use these components; their badge
word comes from `KindBadge` in `Inbox.swift`.

# How do pages stay current?

- **Inbox**: `AppModel.runInbox` long-polls `/api/inbox?since=&wait=50` while the scene is
  active (`RootView`'s `.task(id:)`), and retries after 5 seconds on errors.
- **Other pages**: `.polling(every:)` from `UI/Common.swift` runs a load in a loop while the view
  is on screen: conversation 3 s, Agents 4 s, Containers 5 s, Sessions and MCP 10 s, Usage 60 s.
  Lists also have pull to refresh.
- **Conversation**: `/api/chat` with a byte `cursor`; new entries are appended, `reset` replaces
  them. `ChatView.turns` groups entries into turns as the web UI does: your message, then the
  answer with its steps as one collapsed trace line.
- **Host worker operations**: `HostJobs.start` queues, `HostJobs.wait` or `JobLogView` follow
  `/api/containers/job` every 0.8 to 1 second until the job is done or failed.

# How do notifications reach the code?

`AppDelegate` is the `UNUserNotificationCenter` delegate. On launch it registers the
categories and, when signed in and allowed, registers for remote notifications again.
`didRegisterForRemoteNotificationsWithDeviceToken` goes to `PushManager.didRegister`, which posts
the token to the broker. Actions arrive in `userNotificationCenter(_:didReceive:)`: Allow, Deny
and Reply send the action directly with the stored client; anything else sets
`AppModel.tab = .inbox` and `inboxPath = [itemId]`. See [Notifications](../architecture/notifications.md).

# How do I try a change?

1. Build: `xtool dev build`, or `xtool dev` to install on the phone.
2. Sign in to a test broker, not your real stack, and feed it requests by hand as marathon's
   test broker page shows, so you can see every inbox kind.
3. Check light and dark mode, the largest Dynamic Type size, and a phone in landscape.
4. For notifications, a development build goes through Apple's sandbox; the test broker needs
   the APNs key too.

# What do I check before calling a change done?

- It builds with `xtool dev build` and runs on a phone.
- It follows the [conventions](conventions.md) and [Design](design.md): tokens, Plex, Lucide,
  sentence case, the state words, errors that say what to do.
- Docs in `docs/` describe the new behaviour, and `docs/log.md` has a line for it.

# Citations

1. `Sources/Marathon/App/AppModel.swift`, `MarathonApp.swift`: state, tabs, inbox loop.
2. `Sources/Marathon/Core/BrokerClient.swift`, `JSONValue.swift`, `Models.swift`: the client and models.
3. `Sources/Marathon/A2UI/A2UISurface.swift`, `A2UISurfaceView.swift`: the renderer.
4. `Sources/Marathon/UI/Common.swift`: `polling(every:)` and the shared components.
5. `Sources/Marathon/Features/Chat/ChatView.swift`: cursor and turns.
6. `Sources/Marathon/Features/Containers/HostJobs.swift`: operations.
