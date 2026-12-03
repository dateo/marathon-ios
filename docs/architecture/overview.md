---
type: Concept
title: "Architecture overview"
description: "The app's parts and how it reaches the stack: the broker's UI API with a Bearer token or SSO session, the long-polled inbox, polling per page, Apple's push service, and the host worker for containers, sessions and the terminal."
tags: [architecture, overview, api, broker]
status: stable
timestamp: "2026-11-30T12:00:00Z"
generated: {by: docs-agent/1, at: "2026-11-30T12:00:00Z"}
sources:
  - Sources/Marathon/App/MarathonApp.swift
  - Sources/Marathon/App/AppModel.swift
  - Sources/Marathon/Core/BrokerClient.swift
  - Sources/Marathon/Push/PushManager.swift
  - Sources/Marathon/Features/Containers/HostJobs.swift
  - Sources/Marathon/Features/Terminal/TerminalScreen.swift
  - Sources/Marathon/UI/Common.swift
---

# Architecture overview

The app is a SwiftUI client of the marathon stack. It keeps no data of its own: everything it
shows comes from the session-broker's UI API (`/api/…`), the same API the web UI uses, and every
answer goes back there. The broker sends a push through Apple for every new inbox request, and the
stack's host worker does the work the broker may not do itself: Docker operations, session resume
and delete, MCP list changes and terminals.

# What talks to what?

```mermaid
flowchart LR
  subgraph phone["iPhone"]
    app["marathon app<br/>SwiftUI"]
    kc[("Keychain<br/>address, token or session")]
    app --- kc
  end
  apns(["Apple Push Notification service"])

  subgraph host["Stack host"]
    subgraph broker["session-broker"]
      ui[":8791 UI listener<br/>/api/..."]
    end
    worker["host worker<br/>stackctl serve"]
    agents["agents<br/>tmux, relay"]
  end

  app -->|"HTTP over a VPN<br/>Authorization: Bearer"| ui
  ui -->|"push for new requests"| apns
  apns -->|"notification"| app
  worker -->|"Bearer BROKER_TOKEN<br/>/host/..."| ui
  worker -->|"docker compose, tmux attach"| agents
  agents -->|"hooks, relay reports"| broker
```

| Part | Where | Does |
|---|---|---|
| The app | `Sources/Marathon/` | Shows the inbox, agents, sessions, conversations, the terminal, usage, MCP servers and containers; answers requests; registers for push. |
| session-broker | marathon `broker/` | Holds the inbox and the agents' activity, serves `/api/…`, sends pushes, bridges terminals. |
| Host worker | marathon `tui/` (`stackctl serve`) | Runs the operations the app queues and attaches tmux for the terminal. |
| APNs | Apple | Delivers the broker's pushes to the phone. |

# How does the app call the broker?

`BrokerClient` sends every request to the stack's address with `Authorization: Bearer <value>`,
where the value is the stack's inbox token or the session the broker issued after SSO (see
[Sign-in](sign-in.md)). It keeps no cookies, so the broker's browser checks (JSON, same-origin)
do not apply; the access list `BROKER_ALLOW` does. Requests time out after 75 seconds, longer
than the longest long poll. A 401 means the token or session is no longer valid: the app goes
back to the sign-in screen and keeps the address. Errors carry the broker's own `{"error"}`
text when it sends one.

| Endpoint | Used for |
|---|---|
| `GET /api/node` | Which stack this is and how it signs in (public) |
| `GET /api/session` | Checking a new sign-in |
| `GET /api/inbox?since=&wait=` | The inbox, long-polled |
| `POST /api/action` | Answers: an A2UI v1.0 action message |
| `GET /api/new-session` | The New session form |
| `GET /api/activity` | Agents and their sessions |
| `GET /api/chat`, `POST /api/chat/send`, `POST /api/chat/interrupt` | Conversations: read, write, Stop |
| `GET /api/sessions` | All sessions, from the host worker |
| `GET /api/usage?tz=` | Usage |
| `GET /api/mcp`, `POST /api/mcp/save`, `/check`, `/remove` | MCP servers |
| `GET /api/containers`, `POST /api/containers/action`, `GET /api/containers/job` | Containers and host worker operations |
| `GET /api/term` (WebSocket) | The terminal |
| `POST /api/push/register`, `/unregister`, `GET /api/push/status`, `POST /api/push/test` | Notifications |
| `GET /api/oidc/login?app=`, `POST /api/oidc/app-session` | SSO sign-in |

The full list with its rules is marathon's
[session-broker HTTP API](https://github.com/dateo/marathon/blob/main/docs/developer/broker-api.md).

# How does the inbox stay live?

`AppModel` long-polls `/api/inbox?since=<version>&wait=50` while the app is in the foreground:
the broker answers at once when the inbox has changed since that version, otherwise after up to
50 seconds. Each answer replaces the list, sets the badge to the number of open requests and
removes delivered notifications of requests that are gone. On an error the app shows "The stack
does not answer." and tries again after five seconds. In the background the loop stops and the
stack's pushes take over.

```mermaid
sequenceDiagram
  participant A as App (AppModel)
  participant B as session-broker
  A->>B: GET /api/inbox
  B-->>A: items, version 41
  A->>B: GET /api/inbox?since=41&wait=50
  Note over B: an agent asks for a decision
  B-->>A: items, version 42
  A->>A: badge, list, clean up notifications
  A->>B: GET /api/inbox?since=42&wait=50
```

The other pages poll while they are on screen: the conversation every 3 seconds, Agents every 4,
Containers every 5, Sessions and MCP servers every 10, Usage every 60. Pull to refresh loads at
once.

# How does an answer get back?

The request's A2UI surface names the action of each button (`permission.allow`,
`idle.reply`, …) and the values it sends. The app posts the action message to `/api/action` with
the item's ID as the surface ID, then reloads the inbox. The broker delivers the answer to the
agent and removes the request; the first answer wins, from wherever it came. See the
[developer guide](../developer/developer-guide.md#how-is-an-inbox-request-rendered).

# What goes through the host worker?

Containers, session resume and delete, MCP list changes and terminals. The app queues an
operation (`POST /api/containers/action`, or `/api/mcp/save`), gets a job back and follows
`/api/containers/job` until it is done or failed, showing the output as it arrives. The broker
refuses an operation no worker picks up. A terminal is a WebSocket the broker joins with the
worker's:

```mermaid
sequenceDiagram
  participant A as App (TerminalScreen)
  participant B as session-broker
  participant W as host worker
  participant T as agent's tmux
  A->>B: WebSocket /api/term?agent&pane&cols&rows, Bearer
  W->>B: GET /host/term-next (long poll)
  B-->>W: agent, pane, size
  W->>T: tmux attach in a pty
  W->>B: WebSocket /host/term
  B-->>A: terminal bytes both ways, resize as JSON text frames
  Note over A,T: Detach closes the app's side only. tmux keeps running.
```

# How do notifications fit in?

The app registers the phone's device token with the broker once signed in and allowed. The
broker sends a push for every new inbox request; the app's notification actions answer through
`/api/action` like the Inbox tab. See [Notifications](notifications.md).

# Where to read next

- [Sign-in](sign-in.md): finding the stack, SSO with PKCE, the inbox token.
- [Notifications](notifications.md): registration, categories, actions, badge.
- [Security model](security.md): what the app keeps and how it protects it.

# Citations

1. `Sources/Marathon/Core/BrokerClient.swift`: Bearer header, no cookies, timeouts, errors, `/api/node`, `/api/inbox`, `/api/action`.
2. `Sources/Marathon/App/AppModel.swift`: `runInbox`, `apply`, `syncNotifications`, `sessionEnded`.
3. `Sources/Marathon/App/MarathonApp.swift`: the inbox loop only while the app is active, the tabs.
4. `Sources/Marathon/UI/Common.swift`: `polling(every:)`; the intervals in each view.
5. `Sources/Marathon/Features/Containers/HostJobs.swift`: queuing and following operations.
6. `Sources/Marathon/Features/Terminal/TerminalScreen.swift`: the terminal WebSocket.
7. marathon `docs/developer/broker-api.md`, `docs/architecture/host-worker.md`: the broker's side.
