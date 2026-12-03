---
type: Howto
title: "How do I install the app with xtool?"
description: "Build, sign and install the app on an iPhone from Linux or macOS without Xcode: the Swift toolchain, xtool setup, the bundle ID and what push notifications need from the Apple Developer team."
tags: [howto, install, xtool, build, ios]
aliases: [installation, build, xtool dev, sideload]
status: stable
timestamp: "2026-11-30T12:00:00Z"
generated: {by: docs-agent/1, at: "2026-11-30T12:00:00Z"}
sources:
  - Package.swift
  - xtool.yml
  - Info.plist
  - App.entitlements
  - .bsp/xtool.json
---

# How do I install the app with xtool?

Install a Swift 6 toolchain and [xtool](https://github.com/xtool-org/xtool), run `xtool setup`
once, connect the iPhone and run `xtool dev` in the checkout. xtool builds the Swift package,
signs it with your Apple ID and installs it on the phone.

# Before you start

- Linux or macOS with a Swift 6 toolchain on the `PATH` (`swift --version` answers). On Linux,
  [swiftly](https://www.swift.org/install/linux/) installs one; load its environment in the
  shell you build from (`. ~/.local/share/swiftly/env.sh`).
- xtool installed, see its README.
- An Apple ID. A free one signs the app for seven days; **notifications need a paid Apple
  Developer Program team**, because the app carries the `aps-environment` entitlement
  (`App.entitlements`).
- The iPhone with iOS 17 or newer, connected by USB, unlocked, and trusting the computer.
  Developer Mode must be on (**Settings › Privacy & Security › Developer Mode**).

# Steps

1. **Get the code.**

   ```bash
   git clone https://github.com/dateo/marathon-ios.git
   cd marathon-ios
   ```

2. **Set up xtool once.** `xtool setup` signs in with your Apple ID and installs the iOS SDK.

3. **Check the bundle ID.** `xtool.yml` sets `bundleID: com.dateo.marathon`. It is the APNs topic
   and the URL scheme the SSO sign-in comes back on (`com.dateo.marathon://oidc`). If your team
   cannot use that ID, change it here; then the stack needs `BROKER_APNS_TOPIC` and
   `BROKER_OIDC_APP_REDIRECT` set to match (see [Sign in](sign-in.md) and
   [Get notifications](get-notifications.md)), and the app's own scheme in
   `Sources/Marathon/Core/SSO.swift` must change with it.

4. **Build and install.**

   ```bash
   xtool dev
   ```

   The first build fetches the Swift package dependency (SwiftTerm). xtool signs the app with a
   development profile, so the app uses Apple's sandbox push environment.

5. **Trust the developer** on the phone if iOS asks (**Settings › General › VPN & Device
   Management**), then open **marathon** from the home screen.

# How do I check it worked?

The app opens on the sign-in screen with the marathon wordmark and **Sign in with SSO**. Go on
with [Sign in](sign-in.md).

# What if it does not work?

| What you see | What it means | What to do |
|---|---|---|
| `xtool dev` says "Failed to obtain Swift version" | `swift` is not on the `PATH` of this shell | Load the toolchain's environment first, for swiftly: `. ~/.local/share/swiftly/env.sh`, then check `swift --version` |
| The build fails on a missing SDK | `xtool setup` did not finish | Run `xtool setup` again |
| Signing fails with an entitlement or capability error | The Apple ID's team cannot use push, or the bundle ID belongs to another team | Use a paid team; or change `bundleID` in `xtool.yml` to one your team owns |
| The app opens and closes again after seven days | A free Apple ID's profile expired | Run `xtool dev` again, or use a paid team |

More symptoms: [Troubleshoot the app](troubleshoot.md).

# Limitations

- The app is installed as a development build; there is no App Store or TestFlight build yet.
- Building, signing and installing need the host with the phone attached; they cannot be checked
  from a container without the toolchain.

# Citations

1. `Package.swift`: the Swift package, iOS 17, SwiftTerm and the Swift version it needs, the bundled fonts.
2. `xtool.yml`: bundle ID, product name, Info.plist, entitlements and app icon.
3. `App.entitlements`: `aps-environment`.
4. `Info.plist`: display name, camera and local network texts, background push.
