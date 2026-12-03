---
type: Troubleshooting
title: "Troubleshoot the app"
description: "Symptom, cause and fix for the problems seen most: xtool cannot find Swift, the sign-in, the 403 for a phone not in BROKER_ALLOW, notifications that do not arrive, and pages that need the host worker."
tags: [troubleshooting, xtool, sign-in, notifications, host-worker]
aliases: [problems, debugging, errors]
status: stable
timestamp: "2026-11-30T12:00:00Z"
generated: {by: docs-agent/1, at: "2026-11-30T12:00:00Z"}
sources:
  - Sources/Marathon/Core/BrokerClient.swift
  - Sources/Marathon/Features/Settings/SignInView.swift
  - Sources/Marathon/Features/Settings/SettingsView.swift
  - Sources/Marathon/Push/PushManager.swift
  - Sources/Marathon/Features/Containers/ContainersView.swift
  - Sources/Marathon/Features/Sessions/SessionsView.swift
  - Sources/Marathon/Features/MCP/MCPView.swift
  - Sources/Marathon/App/AppModel.swift
---

# Troubleshoot the app

Most problems are between the phone and the stack: the VPN, the access list, the sign-in or the
stack's push key. The app's messages say what happened and what to do; the tables below go from
what you see to the fix.

# Where do I look?

| Part | Where |
|---|---|
| The app | Its messages and banners; **More › Settings** for the sign-in and notifications |
| The stack's broker | `docker compose logs session-broker` on the stack's host: sign-ins (`… signed in through OIDC from the app`), `push:` lines, refused requests |
| The host worker | `journalctl --user -u stackctl-serve`, or the stackctl TUI |
| The build | The output of `xtool dev` |

# Why does the build fail?

| What you see | Cause | Fix |
|---|---|---|
| `xtool dev`: "Failed to obtain Swift version" | `swift` is not on the `PATH` of the shell that runs xtool | Load the toolchain's environment, for swiftly `. ~/.local/share/swiftly/env.sh`, check `swift --version`, then run `xtool dev` again |
| The build stops in SwiftTerm with "cannot find type 'TerminalView' in scope" | A SwiftTerm newer than 1.2.5: its manifest leaves out the iOS sources when it runs on Linux (`#if os(Linux)`), and xtool builds on Linux | Keep SwiftTerm pinned to 1.2.5 in `Package.swift`; delete `Package.resolved` and `.build/` after changing the pin |
| Signing fails with an entitlement or capability error | The team cannot sign push, or does not own the bundle ID | Use a paid Apple Developer team, or your own `bundleID` in `xtool.yml` |

# Why can't I sign in?

| What you see | Cause | Fix |
|---|---|---|
| "The stack at … does not answer" | The phone does not reach the broker | Check the VPN and the address; the broker must listen on that interface (`BROKER_BIND`) |
| "This phone may not use the stack inbox" (HTTP 403) | The phone's address is not in `BROKER_ALLOW` | Add the address, or the VPN network, on the stack. The web UI calls the same page "This device may not use the stack inbox" |
| On a stack that allows only SSO, the first screen offered only scanning the code and the address, and the link's token was refused | Older builds of the app (fixed on 2026-11-30): SSO showed only on a second step | Update the app with `xtool dev`. **Sign in with SSO** is now first; scanning the code on such a stack goes straight to the provider |
| "This stack cannot sign in apps through SSO yet" | The broker predates the app's SSO sign-in | Update the stack |
| The sign-in sheet shows the web sign-in page | The app opened the stack at another address than `BROKER_OIDC_REDIRECT_URL` | Use that address in the app |
| "… this stack does not allow your account" | No OIDC allow list matches | Ask the stack's owner for an allowed role or group |
| "Your single sign-on session ended. Sign in again to continue." | The SSO session reached `BROKER_OIDC_SESSION_HOURS` | Sign in again; the address is kept |
| "The stack no longer accepts this token; it may have changed." | `BROKER_TOKEN` changed on the stack | Scan the new sign-in code |

Details: [Sign in](sign-in.md).

# Why do no notifications arrive?

| What you see | Cause | Fix |
|---|---|---|
| **More › Settings**, **The stack sends alerts: Not set up** with "set BROKER_APNS_KEY_FILE, BROKER_APNS_KEY_ID and BROKER_APNS_TEAM_ID together" (broker log: `push: off: set …`) | One of the three values is empty on the stack | Set all three, restart the broker; its log then says `push: APNs on (…)` |
| **This phone: Notifications off** | Notifications are not allowed for the app | **Allow notifications in Settings**, then **Register this phone again** |
| **This phone: Not registered** with "APNs registration failed" | The build cannot use push (free Apple ID, App ID without Push Notifications) | Sign with a paid team; enable Push Notifications for the App ID |
| Test: "Failed: BadDeviceToken" or "DeviceTokenNotForTopic" | The stack's topic or environment does not match this build | `BROKER_APNS_TOPIC` = the bundle ID; **Register this phone again** |
| Notifications arrive, but Allow does nothing | The answer could not be sent; a notification "Answer not sent" says why | Usually the VPN is off: answer in the app once it is back |

Details: [Get notifications](get-notifications.md) and marathon's
[push troubleshooting](https://github.com/dateo/marathon/blob/main/docs/how-to/get-push-notifications-on-iphone.md#troubleshooting).

# Why does a page say it needs the host worker?

| What you see | Cause | Fix |
|---|---|---|
| **Containers**: "No host worker yet" | Neither stackctl nor `stackctl serve` runs on the stack's host | Start it; see marathon's [Run the host worker](https://github.com/dateo/marathon/blob/main/docs/how-to/run-the-host-worker.md) |
| **Sessions**: "No host worker is connected." | The same | The same; resume and delete come back |
| **MCP servers**: the switches are greyed out | The same, or the stack's MCP list has an error | Start the worker; fix the list in stackctl or on the web |
| **Terminal**: "The terminal ended." | The same, or the connection dropped | See [Use the terminal](use-the-terminal.md) |
| **MCP servers**: "… cannot report MCP servers yet" | An agent's image predates the MCP list | Rebuild the agent image once (**More › Containers**, Update) |

# Why does the inbox say "The stack does not answer."?

The long poll to the broker failed: the VPN dropped, the phone changed networks, or the broker
restarts. The app tries again every five seconds and the banner goes away by itself. If it
stays, open the stack's address in Safari on the phone to see whether it answers.

# Citations

1. `Sources/Marathon/Core/BrokerClient.swift`: the 401 and 403 texts.
2. `Sources/Marathon/Features/Settings/SignInView.swift`: the sign-in messages; commits `de3b15b` and `67468ff` for the SSO-first fix.
3. `Sources/Marathon/Features/Settings/SettingsView.swift`, `Sources/Marathon/Push/PushManager.swift`: notification states and the test.
4. `Sources/Marathon/Features/Containers/ContainersView.swift`, `SessionsView.swift`, `MCPView.swift`: the host worker messages.
5. `Sources/Marathon/App/AppModel.swift`: session end texts, the inbox retry.
6. marathon `broker/push.go`: the `push: off` message.
