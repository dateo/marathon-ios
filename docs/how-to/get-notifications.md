---
type: Howto
title: "How do I get notifications on the phone?"
description: "What the stack and the Apple Developer team need, allowing notifications in the app, checking with Settings › Notifications › Send a test notification, and what each notification can do."
tags: [howto, notifications, push, apns]
aliases: [push, apns, alerts, badge]
status: stable
timestamp: "2026-11-30T12:00:00Z"
generated: {by: docs-agent/1, at: "2026-11-30T12:00:00Z"}
sources:
  - Sources/Marathon/Push/PushManager.swift
  - Sources/Marathon/Push/AppDelegate.swift
  - Sources/Marathon/Features/Settings/SettingsView.swift
  - Sources/Marathon/App/AppModel.swift
  - App.entitlements
  - Info.plist
  - xtool.yml
---

# How do I get notifications on the phone?

The stack sends them, through Apple: its owner sets up an APNs key once, following marathon's
[Get push notifications on your iPhone](https://github.com/dateo/marathon/blob/main/docs/how-to/get-push-notifications-on-iphone.md).
On the phone you only allow notifications when the app asks; the app then registers the phone
with the stack. **More › Settings › Send a test notification** checks the whole path.

# Before you start

- The app is signed by a **paid Apple Developer team**: notifications need the
  `aps-environment` entitlement (`App.entitlements`), which a free Apple ID cannot sign.
- The App ID of the bundle ID (`com.dateo.marathon`, or yours from `xtool.yml`) has the **Push
  Notifications** capability, under **Certificates, Identifiers & Profiles › Identifiers** in
  the Apple Developer account.
- The stack has an APNs key from the same team: `BROKER_APNS_KEY_FILE`, `BROKER_APNS_KEY_ID`
  and `BROKER_APNS_TEAM_ID` set together, and `BROKER_APNS_TOPIC` equal to the bundle ID. The
  broker reaches `api.push.apple.com` and `api.sandbox.push.apple.com`.
- You are signed in to the stack ([Sign in](sign-in.md)).

# Steps

1. **Allow notifications.** Right after the first sign-in the app asks; choose **Allow**.
2. The app registers with Apple, then sends the phone's device token to the stack
   (`POST /api/push/register`) with its name, the bundle ID and the APNs environment. The
   environment comes from the provisioning profile: a development build from `xtool dev` uses
   Apple's sandbox, and the app says so.
3. **Check.** Open **More › Settings**. Under **Notifications**:
   - **This phone** says **Registered**;
   - **The stack sends alerts** says **Yes** (the stack's key is loaded), with the registered
     devices below;
   - **Send a test notification** sends one to this phone and shows **Sent.**, or Apple's reason.

# How do I check it worked?

A test notification appears on the phone, and the next request an agent makes arrives as a
notification titled with the agent's name and the kind (Permission, Question, Turn finished,
…). At the bottom of
**More › Settings**, **Alerts through** says which APNs environment the app uses.

# What can a notification do?

| Notification | Without opening the app |
|---|---|
| Decision (permission) | **Allow** or **Deny**, after Face ID or the passcode |
| Finished turn | **Reply** with the next prompt, after Face ID or the passcode |
| Others | A tap opens the request in the Inbox tab |

When an answer from a notification cannot be sent, a new notification "Answer not sent" says
why, and a tap on it opens the request. While the app is open, new requests show as a banner
and the inbox refreshes. The app's badge counts the open requests, and the app removes alerts
for requests answered elsewhere. More in [Answer from the phone](answer-from-the-phone.md).

# What if it does not work?

| What **More › Settings** shows | What it means | What to do |
|---|---|---|
| **Notifications off** | Notifications are not allowed for the app | **Allow notifications in Settings**, then **Register this phone again** |
| **Not registered**, "APNs registration failed: …" | iOS could not register with Apple | Check that the app was signed by a paid team with push; reinstall with `xtool dev` |
| **Not registered**, "The broker did not take the device: …" | The stack refused the registration | The message says why; a 403 means the phone is not in `BROKER_ALLOW` |
| **The stack sends alerts: Not set up** with "set BROKER_APNS_KEY_FILE, BROKER_APNS_KEY_ID and BROKER_APNS_TEAM_ID together" | The stack's push is off; one of the three is missing | Set all three on the stack and restart the broker |
| Test: "Failed: BadDeviceToken" or "DeviceTokenNotForTopic" | Environment or topic do not match; the stack removed the device | Set `BROKER_APNS_TOPIC` to the bundle ID; **Register this phone again** |
| Test: "Failed: InvalidProviderToken" | Key ID or team ID do not belong to the key | Fix them on the stack |
| Test: "No device is registered with the broker." | The registration did not reach the stack | **Register this phone again** |

The stack's side of each case is in marathon's
[push troubleshooting](https://github.com/dateo/marathon/blob/main/docs/how-to/get-push-notifications-on-iphone.md#troubleshooting).

# Limitations

- Notifications carry the agent name and the request's summary through Apple's servers.
- A notification is sent when a request enters the inbox, not when it changes; the app removes
  alerts of answered requests the next time it refreshes its inbox.
- Signing out unregisters the phone; a session that merely ends does not, so alerts keep
  arriving until you sign in again.

# Citations

1. `Sources/Marathon/Push/PushManager.swift`: permission, registration body, categories and actions, test, `apsEnvironment`.
2. `Sources/Marathon/Push/AppDelegate.swift`: registering on launch, foreground banners, actions, "Answer not sent".
3. `Sources/Marathon/Features/Settings/SettingsView.swift`: the Notifications section and its words.
4. `Sources/Marathon/App/AppModel.swift`: badge and clean-up of delivered notifications.
5. marathon `docs/how-to/get-push-notifications-on-iphone.md`: the stack's settings and APNs errors.
