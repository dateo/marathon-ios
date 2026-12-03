---
type: Reference
title: "App Store listing"
description: "Every field App Store Connect asks for before review, filled in and ready to paste: name, subtitle, description, keywords, URLs, category, age rating, App Privacy, export compliance and the App Review notes."
tags: [developer, app-store, release, listing]
aliases: [store listing, app store connect, metadata, review notes]
status: stable
timestamp: "2026-12-03T15:00:00Z"
generated: {by: docs-agent/1, at: "2026-12-03T15:00:00Z"}
sources:
  - Info.plist
  - docs/privacy-policy.md
  - Sources/Marathon/Core/DemoStack.swift
---

# App Store listing

The fields App Store Connect asks for, filled in for marathon for iOS. Paste them in
[App Store Connect › Apps](https://appstoreconnect.apple.com/apps) › marathon › the version
(iOS App, 1.0). Character limits are Apple's; every text below fits. The steps around it are in
[How do I release the app?](release.md).

# App information

| Field | Value |
|---|---|
| Name (30) | `marathon by dateo` |
| Subtitle (30) | `Answer your coding agents` |
| Primary category | Developer Tools |
| Secondary category | Productivity |
| Content rights | Does not contain, show or access third-party content |
| Age rating | Answer "None" or "No" to every question: 4+ |
| Privacy policy URL | https://github.com/dateo/marathon-ios/blob/main/docs/privacy-policy.md |
| Bundle ID, SKU | `com.dateo.marathon`, `marathon-ios` |

# Version information

| Field | Value |
|---|---|
| Support URL | https://github.com/dateo/marathon-ios/issues |
| Marketing URL | https://github.com/dateo/marathon-ios |
| Copyright | `2026 dateo` |
| Version | `1.0.0` (from `CFBundleShortVersionString`) |

**Promotional text** (170):

```text
Your coding agents keep working; you answer what they ask from your phone. Requests, conversations, the terminal and usage of your own marathon stack.
```

**Keywords** (100, comma-separated, no spaces after commas). Only words that are not already in the
name or subtitle (App Store search covers those), and no other companies' product names:

```text
ai,llm,developer,devops,inbox,terminal,tmux,docker,self-hosted,notifications,sso,push,automation
```

**Which text goes where:** the promotional text is shown first and can be changed at any time
without review, but search ignores it; the description is the full text, changed only with a new
version, and search ignores it too; the keywords are hidden and only for search.

**Description** (4000):

```text
marathon runs your coding agents in Docker on your own machine and collects everything they wait for in one inbox. This app is that inbox on your iPhone.

ANSWER FROM YOUR PHONE
- Decisions, questions and finished turns with their open points, answered with native controls.
- Notifications that answer: allow or deny a command, or reply with the next prompt, right from the lock screen, behind Face ID.
- Swipe to allow, deny or dismiss.

WATCH YOUR AGENTS
- Every agent and session with what it does right now and the step it is on.
- Conversations: read and write, stop a turn, resume a session.
- The agent's terminal with a key bar for Esc, Tab, Ctrl, the arrows and the tmux prefix.
- Sessions, usage and plan limits, teams and channels.

RUN THE STACK
- MCP servers and containers: check, update, restart, logs.

YOURS
- The app talks only to your own stack: sign in with single sign-on or the stack's inbox token. Nothing goes to dateo; no analytics, no tracking.
- No stack yet? Try the demo with sample data.

marathon and this app are open source (Apache-2.0): https://github.com/dateo/marathon
```

**What's New in This Version** (for 1.0.0): `The first release.`

# Screenshots

The app is iPhone only (`UIDeviceFamily` = 1 in `Info.plist`), so App Store Connect asks for no
iPad screenshots. On an iPad it runs in an iPhone-sized window.

Required: the 6.9-inch display (1320 × 2868) and, until Apple drops it, the 6.5-inch display
(1284 × 2778); see Apple's
[screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications).
Take them from **Try the demo** on an iPhone of that size (side button + volume up), so no real
data shows:

1. Inbox with the three sample requests.
2. A decision, opened (Allow and Deny).
3. Agents with the faces and states.
4. A conversation with steps and a table.
5. The terminal with the key bar.

# App Privacy

[App Store Connect › App Privacy](https://developer.apple.com/app-store/app-privacy-details/):
**Data Not Collected**. The app stores the stack's address and sign-in on the phone only and sends
data only to the user's own stack, which is not operated by dateo; see the
[privacy policy](../privacy-policy.md). Dictation stays **Data Not Collected**: the audio is turned
into text on the phone (on-device recognition only) and is neither stored nor sent.

# Export compliance

Answered by `ITSAppUsesNonExemptEncryption` = false in `Info.plist`: the app uses only the
encryption built into iOS. App Store Connect does not ask again. Background:
[Complying with encryption export regulations](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations).

# App Review information

| Field | Value |
|---|---|
| Sign-in required | No |
| Contact | Your name, phone and e-mail (only Apple sees them) |

**Notes** (paste as they are):

```text
marathon for iOS is the companion app of marathon, an open-source stack that runs coding agents on the user's own server (https://github.com/dateo/marathon). It connects only to a server address the user enters or scans; there are no accounts with us.

To review without a server: on the sign-in screen tap "Try the demo". Every page then runs on sample data inside the app: answer the sample requests in the Inbox, open the Agents, a conversation, the terminal (More: Containers, MCP servers, Teams, Channels, Settings).

NSAllowsArbitraryLoads: users reach their own stack over a VPN or local network, usually by IP address and plain HTTP. The app connects to no other server.

Push notifications are sent by the user's own server through APNs when an agent needs an answer.
```

# Before you press Submit for Review

- The build from `Scripts/release-appstore.sh` is processed and selected under **Build**.
- TestFlight: the build installs, **Try the demo** works, and against your own stack a test
  notification arrives.
- All fields above are filled in; Apple's
  [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) (2.1: the app
  must be complete and reviewable; the demo covers it) and
  [Submit for review](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-for-review).

# Citations

1. `Info.plist`: the version, the iPhone-only device family (`UIDeviceFamily`), the export compliance answer (`ITSAppUsesNonExemptEncryption`) and the plain-HTTP exception.
2. `docs/privacy-policy.md`: the privacy policy URL and the App Privacy answer.
3. `Sources/Marathon/Core/DemoStack.swift`: **Try the demo**, the sample data the reviewer and the screenshots use.
