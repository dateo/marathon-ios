---
type: Howto
title: "How do I release the app?"
description: "Tag a release on GitHub, build the App Store version on Linux with xtool, sign it with rcodesign and upload it with Transporter, then get it through TestFlight and App Review."
tags: [developer, release, app-store, testflight, signing]
aliases: [app store, publish, testflight, rcodesign, transporter]
status: stable
timestamp: "2026-11-30T12:00:00Z"
sources:
  - Scripts/release-appstore.sh
  - Release/AppStore.entitlements
  - Info.plist
  - xtool.yml
---

# How do I release the app?

Raise the version in `Info.plist`, merge it, tag `vX.Y.Z` on `main`, then run
`Scripts/release-appstore.sh` on your own machine: it builds the release IPA with xtool, signs it
for the App Store with rcodesign and uploads it with Transporter. No Mac and no CI runner are
needed; the signing material never leaves your machine.

# Before you start

Once per machine and team:

- **Tools:** xtool and a Swift 6 toolchain ([Install the app with xtool](../how-to/install-the-app-with-xtool.md));
  [rcodesign](https://github.com/indygreg/apple-platform-rs) (`cargo install apple-codesign`, or a
  release binary); Apple's **Transporter for Linux** (App Store Connect › Help › Transporter;
  installs to `/usr/local/itms`); `openssl`, `zip`, `unzip`, `python3`.
- **App ID** `com.dateo.marathon` with **Push Notifications** (Certificates, Identifiers & Profiles).
- **Apple Distribution certificate** as a `.p12`. On Linux:

  ```bash
  install -d -m 0700 ~/.config/marathon/release && cd ~/.config/marathon/release
  openssl req -new -newkey rsa:2048 -nodes -keyout distribution.key -out distribution.csr -subj "/CN=dateo"
  # upload distribution.csr as an "Apple Distribution" certificate, download distribution.cer
  openssl x509 -inform der -in distribution.cer -out distribution.pem
  openssl pkcs12 -export -inkey distribution.key -in distribution.pem -out distribution.p12
  printf '%s' 'the-password-you-chose' > distribution.pass && chmod 0600 distribution.*
  ```

- **App Store provisioning profile** for `com.dateo.marathon` with that certificate, downloaded to
  `~/.config/marathon/release/`.
- **App Store Connect API key** (Users and Access › Integrations, role App Manager): note the
  key ID and issuer ID, put the key at `~/.appstoreconnect/private_keys/AuthKey_<KEY ID>.p8`.
- **The app record** in App Store Connect: platform iOS, bundle ID `com.dateo.marathon`, SKU
  `marathon-ios`, a name that is still free (for example "marathon by dateo").

None of these files belong in the repository; `.gitignore` refuses `.p8`, `.p12` and profiles.

# Steps

1. **Version.** In `Info.plist` raise `CFBundleShortVersionString` (the version people see) and
   always `CFBundleVersion` (App Store Connect refuses a build number it has seen). Merge.
2. **Tag the release** on `main` and push it:

   ```bash
   git switch main && git pull
   git tag -a v1.0.0 -m "marathon for iOS 1.0.0"
   git push origin v1.0.0
   ```

   Then GitHub › Releases › Draft a new release from the tag, with what changed for users.
3. **Build, sign and upload:**

   ```bash
   DIST_P12=~/.config/marathon/release/distribution.p12 \
   DIST_P12_PASSWORD_FILE=~/.config/marathon/release/distribution.pass \
   PROFILE=~/.config/marathon/release/marathon_AppStore.mobileprovision \
   ASC_KEY_ID=… ASC_ISSUER_ID=… \
   Scripts/release-appstore.sh
   ```

   `--no-upload` stops after signing and leaves `xtool/Marathon-<version>-<build>.ipa`.
4. **TestFlight.** When Apple has processed the build (minutes to an hour), install it through
   TestFlight and check sign-in, a push notification and the terminal against your stack.
5. **Submit for review.** In App Store Connect fill in the listing and submit the build (next
   section).

# What does App Review need?

| Item | What to give |
|---|---|
| Sign-in for the reviewer | No account is needed: in **App Review Information** write "Tap **Try the demo** on the sign-in screen". The demo (`Sources/Marathon/Core/DemoStack.swift`) runs every page on sample data on the phone, which guideline 2.1 accepts in place of a demo account. A stack of your own is not needed for review. |
| Privacy policy URL | A public page saying the app collects no data; the address, token or session stay on the phone and go only to the user's own stack. |
| App Privacy | Data Not Collected. |
| Plain HTTP | `NSAllowsArbitraryLoads` is set because stacks are reached over a VPN by IP address. Say so in the review notes: the app connects only to a server its user enters. |
| Export compliance | Answered by `ITSAppUsesNonExemptEncryption` = false in `Info.plist`. |
| Screenshots | 6.9-inch and 6.5-inch iPhone screenshots of the Inbox, Agents, a conversation and the terminal. |
| Category, age rating | Developer Tools; 4+. |

# How do I check it worked?

- `Scripts/release-appstore.sh` ends with "uploaded", and the build appears under App Store
  Connect › TestFlight.
- The TestFlight build registers for push as `production` (More › Settings › Alerts through:
  Apple (production)), and **Send a test notification** arrives.

# What if it does not work?

| What you see | What it means | What to do |
|---|---|---|
| "the profile is for …" | The profile is for another bundle ID or team | Download the App Store profile of `com.dateo.marathon` |
| "this is a development or ad hoc profile" | The profile is not of type App Store | Create one of type App Store |
| "the profile has no production push" | The App ID lacks Push Notifications, or the profile predates it | Turn on Push Notifications for the App ID, regenerate the profile |
| Transporter: "bundle version must be higher" | The build number was used before | Raise `CFBundleVersion` |
| Transporter: authentication fails | Wrong key ID or issuer ID, or the key file is not where Transporter looks | Check both IDs and `~/.appstoreconnect/private_keys/AuthKey_<KEY ID>.p8` |
| Pushes from a TestFlight build never arrive | The stack's APNs key is fine, but the device registered as development | Install the TestFlight build again; check More › Settings › Alerts through |

# Limitations

- Licence: the app is AGPL-3.0-only. dateo, as the holder of all its copyrights, can publish it on
  the App Store. Accepting outside contributions to App Store builds needs a licence exception or
  a contributor agreement first; that question is with legal.
