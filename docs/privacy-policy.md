---
type: Reference
title: "Privacy policy"
description: "What the iPhone app for marathon stores, what it sends and to whom: the address and sign-in of your own stack stay on the phone and go only to that stack; no analytics, no tracking, no data for dateo."
tags: [privacy, app-store, policy]
aliases: [privacy, data protection, datenschutz]
status: stable
timestamp: "2026-12-03T15:00:00Z"
generated: {by: docs-agent/1, at: "2026-12-03T15:00:00Z"}
sources:
  - Sources/Marathon/Features/Chat/Dictation.swift
  - Sources/Marathon/Core/Keychain.swift
  - Sources/Marathon/App/AppModel.swift
  - Sources/Marathon/Push/PushManager.swift
  - Sources/Marathon/Core/DemoStack.swift
  - Info.plist
---

# Privacy policy

marathon for iOS ("the app") is published by dateo (https://github.com/dateo). It connects your
iPhone to a marathon stack that **you** run. It collects no data for dateo or anyone else: there
is no account with dateo, no analytics, no advertising, no tracking and no third-party SDK.

# What does the app store on the phone?

| Data | Where | Why |
|---|---|---|
| Your stack's address and the inbox token or single sign-on session | The iOS keychain, readable only by the app and only on this phone | To talk to your stack |
| The address of the stack you signed in to last | The app's own settings on the phone | To offer it again on the sign-in screen |

Signing out (More › Settings › Sign out) deletes the token or session. Deleting the app deletes all
of it.

# What does the app send, and to whom?

- **Only to your own stack:** your answers, messages, the actions you take (for example allowing
  a command or restarting a container) and, for push notifications, the phone's device token and
  name. Your stack is a server you or your organisation run; dateo does not operate it and receives
  nothing from it.
- **Apple** delivers push notifications from your stack to the phone (Apple Push Notification
  service), and signs you in through your stack's own provider in the system's sign-in sheet when
  you use single sign-on. Apple's privacy policy applies to that:
  https://www.apple.com/legal/privacy/

The app sends nothing to dateo.

# Which permissions does the app ask for?

| Permission | What for |
|---|---|
| Notifications | Alerts when an agent needs you. Optional. |
| Camera | Scanning the sign-in code your stack shows. The picture is not stored or sent. Optional. |
| Local network | Reaching a stack on your local network or VPN. |
| Microphone and speech recognition | Dictating a message. The audio is turned into text on the phone (Apple's on-device recognition only); it is not stored, and neither the audio nor the text goes anywhere until you send the message to your stack. Optional. |

# What about the demo?

**Try the demo** runs on sample data inside the app. It connects nowhere and stores nothing beyond
the app's own memory while it runs.

# Children

The app is a tool for software developers and is not directed at children.

# Changes and contact

Changes to this policy are made in this file; its history is public:
https://github.com/dateo/marathon-ios/commits/main/docs/privacy-policy.md

Questions: https://github.com/dateo/marathon-ios/issues. Security problems privately:
https://github.com/dateo/marathon-ios/security/advisories/new

# Citations

1. `Sources/Marathon/Core/Keychain.swift`: what the app stores on the phone and how.
2. `Sources/Marathon/App/AppModel.swift`: the connection to the stack the user enters, and signing out.
3. `Sources/Marathon/Push/PushManager.swift`: the device token sent to the user's stack for notifications.
4. `Sources/Marathon/Core/DemoStack.swift`: the demo, which connects nowhere.
5. `Info.plist`: the camera and local network texts, and the plain-HTTP exception.
