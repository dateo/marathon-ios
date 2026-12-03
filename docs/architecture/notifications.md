---
type: Concept
title: "Notifications"
description: "How a new inbox request becomes a notification on the phone: device registration, the APNs environment, categories and actions, answers from the lock screen, badge and clean-up."
tags: [architecture, notifications, push, apns]
aliases: [push, apns]
status: stable
timestamp: "2026-11-30T12:00:00Z"
generated: {by: docs-agent/1, at: "2026-11-30T12:00:00Z"}
sources:
  - Sources/Marathon/Push/PushManager.swift
  - Sources/Marathon/Push/AppDelegate.swift
  - Sources/Marathon/App/AppModel.swift
  - Sources/Marathon/Features/Settings/SettingsView.swift
  - App.entitlements
  - Info.plist
---

# Notifications

The stack pushes, the app answers. The broker sends an alert through Apple's push service for
every request that enters its inbox; the app registers the phone for that, defines what the
alert can do without opening the app, and keeps the badge and the delivered alerts in line with
the inbox.

```mermaid
sequenceDiagram
  participant A as App
  participant I as iOS
  participant B as session-broker
  participant P as APNs
  A->>I: request authorization (alert, badge, sound)
  A->>I: registerForRemoteNotifications
  I-->>A: device token
  A->>B: POST /api/push/register (token, environment, device, topic)
  Note over B: an agent asks for a decision
  B->>P: push, category MARATHON_PERMISSION
  P-->>I: notification
  I-->>A: Allow (after Face ID or passcode)
  A->>B: POST /api/action permission.allow
```

# How is the phone registered?

1. After a sign-in, `PushManager.enable` asks iOS for permission to show alerts, badges and
   sounds, then registers for remote notifications. `Info.plist` declares the
   `remote-notification` background mode, `App.entitlements` the `aps-environment`.
2. iOS hands the app a device token. The app sends it as hex to `POST /api/push/register` with:
   - `environment`: `development` or `production`, read from the `aps-environment` key of the
     provisioning profile the app was signed with (`embedded.mobileprovision`); `development`
     when there is none. Development builds from `xtool dev` go through Apple's sandbox.
   - `device`: the phone's name;
   - `topic`: the bundle ID, so the broker sends with the right `apns-topic`.
3. On every launch while signed in and allowed, the app registers again, because the token can
   change. **Register this phone again** in Settings does the same by hand.

Sign-out unregisters the token (`POST /api/push/unregister`); a session that only ends does not,
so alerts keep arriving until the next sign-in.

# What can a notification do?

The broker puts a category on each push. The app registers these:

| Category | Actions | Sent as |
|---|---|---|
| `MARATHON_PERMISSION` | **Allow**, **Deny** (destructive) | `permission.allow` with an empty context, `permission.deny` with an empty `reason` |
| `MARATHON_IDLE` | **Reply**, a text field with **Send** | `idle.reply` with the typed text as `prompt`, no open points or choices; empty text sends nothing |
| `MARATHON_YESNO` | **Yes**, **No** | the payload's `quick[0]` or `quick[1]` |
| `MARATHON_PICK2` … `MARATHON_PICK4` | **1** … **4** | the payload's `quick[n]` |
| `MARATHON_IDLE_YESNO` | **Yes**, **No**, **Reply** | `quick[0]`, `quick[1]`; Reply as in `MARATHON_IDLE` |
| `MARATHON_IDLE_PICK2`, `MARATHON_IDLE_PICK3` | **1** … **3**, **Reply** | `quick[n]`; Reply as in `MARATHON_IDLE` |

## Quick answers

iOS shows only the buttons of a category the app registered before the push arrived, so a
button cannot carry a question's own option. The broker therefore picks one of the fixed
categories above and puts, in the payload's `quick` list, the A2UI action each button sends
(`{"name", "context"}`, in button order). The app sends it as it is (`QUICK0` … `QUICK3`),
so the broker alone decides what an answer means. For the numbered categories the alert
body is the question, then one line per option (`1  Both`).

The broker sends quick answers for:

- a finished turn in tmux with exactly one open point that has options: yes/no, or a choice
  of two or three (Reply takes the fourth button);
- the agent's question (`AskUserQuestion`) with one single-choice question of two to four options;
- an `ask_user` question of kind `confirm`, or `choice` with two to four options;
- a startup question with two to four choices.

Anything else keeps its kind's category. iOS shows at most four buttons. A payload with
quick answers over 3,800 bytes is sent without them, because APNs refuses more than 4 KB.

Every action has `authenticationRequired`, so iOS asks for Face ID or the passcode first. The
action is sent from the background with the stored token or session, then the inbox is
reloaded. If sending fails, the app posts a local notification "Answer not sent" with the
reason, which opens the request. A tap on any notification, or on one without actions, opens
the request in the Inbox tab (the push carries its `itemId`).

# What happens while the app is open?

A push that arrives in the foreground shows as a banner, in the list, with sound and badge, and
the app reloads the inbox. With every inbox answer the app sets the badge to the number of open
requests and removes delivered notifications whose `itemId` is no longer in the inbox, so
alerts for requests answered on the web or in the terminal go away.

# How is it checked?

**More › Settings › Notifications** shows the phone's state (Not registered, Notifications off,
Registering…, Registered), the stack's `GET /api/push/status` (whether its key is loaded, its
error, the registered devices with environment, the last 8 characters of the token and the last
error), and **Send a test notification**, which calls `POST /api/push/test` for this phone's token
and shows Apple's answer per device.

# Citations

1. `Sources/Marathon/Push/PushManager.swift`: authorization, registration body, `apsEnvironment`, categories and actions, test.
2. `Sources/Marathon/Push/AppDelegate.swift`: launch registration, foreground presentation, actions and quick answers, "Answer not sent".
3. `Sources/Marathon/App/AppModel.swift`: `syncNotifications`, `signOut`.
4. `Sources/Marathon/Features/Settings/SettingsView.swift`: the status section.
5. `App.entitlements`, `Info.plist`: `aps-environment`, `remote-notification`.
6. marathon `docs/developer/broker-api.md`, "Which endpoints serve the iOS app?": payload, headers and push endpoints.
