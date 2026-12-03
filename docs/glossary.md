---
type: Reference
title: "Glossary"
description: "The terms used across the app's documentation and interface, from broker and inbox token to A2UI surface and host worker."
tags: [glossary, reference]
status: stable
timestamp: "2026-11-30T12:00:00Z"
generated: {by: docs-agent/1, at: "2026-11-30T12:00:00Z"}
---

# Glossary

| Term | Meaning |
|---|---|
| **A2UI** | A JSON format for agent-made user interfaces ([a2ui.org](https://a2ui.org)). The broker describes every inbox request as an A2UI v1.0 surface; the app draws it with native controls and sends the button's action back. |
| **Agent** | One coding agent container of the stack, numbered 1 to 5, with its own login and tmux. The app shows agent N in its identity colour `chart-N`. |
| **APNs** | Apple Push Notification service. The broker sends a push through it for every new inbox request; the app registers the phone's device token with the broker. |
| **APNs environment** | `development` (sandbox) or `production`, read from the provisioning profile the app was signed with. The app tells the broker which one when it registers. |
| **Broker** | The session-broker of the stack: it holds the inbox, serves the web UI and the UI API (`/api/…`) the app uses, and sends the pushes. |
| **Bundle ID** | `com.dateo.marathon` (`xtool.yml`): the APNs topic and the URL scheme the SSO answer comes back on. |
| **Channel** | A way phei reaches you (its inbox, mail, Matrix, Slack, …). **More › Channels** lists the running ones; *internal* ones stay in your infrastructure, *external cloud* ones never carry local agents' work. |
| **Decision** | An inbox request of kind `permission`: an agent asks to run a tool. Answered with Allow or Deny. |
| **Finished turn** | An inbox request of kind `idle`: an agent ended a turn and waits for the next prompt, sometimes with open points. |
| **Host worker** | stackctl on the stack's host (`stackctl serve` or the open TUI). It runs container operations, session resume and delete, MCP list changes and terminals for the app and the web UI. |
| **Inbox** | Everything the agents wait for, shared by the app, the web UI and stackctl. The first answer wins. |
| **Inbox token** | `BROKER_TOKEN` from the stack's `.env`. The app can sign in with it where the stack allows it; it carries full access to the stack. |
| **Key bar** | The row of keys above the keyboard in the terminal: Esc, Tab, Ctrl, the arrows and the tmux prefix. |
| **Local agent** | A numbered local agent that runs on the stack's own model server instead of a cloud account. It needs no login; **More › Containers › Local model** chooses its model. |
| **Long poll** | A request the broker holds open until something changes: the app asks `/api/inbox?since=<version>&wait=50` and gets an answer as soon as the inbox changes. |
| **One-time code** | What the broker sends back to the app after an SSO sign-in (`com.dateo.marathon://oidc?code=…`). Valid for two minutes, once, and only together with the app's PKCE verifier. |
| **Open point** | One entry of a finished turn's open list; shown as a choice, a text field or a comment. |
| **PKCE** | Proof Key for Code Exchange: the app makes a random verifier, sends only its SHA-256 hash (the challenge) when the sign-in starts, and the verifier when it redeems the one-time code. |
| **Session** | One agent conversation, identified by a UUID. Also the SSO session the broker issues to the app, sent as a Bearer token until it ends. |
| **Sign-in code** | The QR code stackctl shows (Inbox tab, `W`): the stack's address and, as `#token=…`, its inbox token. |
| **SSO** | Single sign-on through the stack's OpenID Connect provider (`BROKER_OIDC_*`), such as Keycloak. |
| **Standing team** | A team you made from agents in **More › Teams**. It can be edited and deleted; a team its agents formed themselves is shown as it is. |
| **Stopped by restart** | Sessions a container restart stopped. The Agents tab lists them under the agent; **Resume** starts each again where it was, the cross forgets it. |
| **Surface** | One A2UI user interface, here one per inbox request. |
| **Team** | Agents that work together through phei: they see each other, hand tasks on and ask the leader first. A leader may start sessions on the team's agents. |
| **Terminal** | The agent's tmux in the app, bridged by the broker to the host worker. |
