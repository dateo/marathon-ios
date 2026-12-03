---
type: Howto
title: "How do I release the app?"
description: "From an empty Apple Developer account to an App Store upload on Linux, step by step: the App ID, the Apple Distribution certificate, the App Store profile, signing with rcodesign, uploading through the App Store Connect API, TestFlight and App Review."
tags: [developer, release, app-store, testflight, signing]
aliases: [app store, publish, testflight, rcodesign, upload, certificate, provisioning profile]
status: stable
timestamp: "2026-12-03T12:00:00Z"
generated: {by: docs-agent/1, at: "2026-12-03T12:00:00Z"}
sources:
  - Scripts/release-appstore.sh
  - Scripts/appstore-prepare.py
  - Scripts/build_icon_catalog.sh
  - .github/workflows/ci.yml
  - Release/app-icon-catalog/build-info.txt
  - Release/AppStore.entitlements
  - Info.plist
  - xtool.yml
---

# How do I release the app?

Once per team, create three things in the Apple Developer account (an App ID, an **Apple
Distribution** certificate and an **App Store** profile) and keep them in
`~/.config/marathon/release/`. For every release, raise the version, tag it, and run
`Scripts/release-appstore.sh`: it builds the release IPA with xtool, signs it with rcodesign and
uploads it through the App Store Connect API (`Scripts/upload-appstore.py`). No Mac, no Transporter and no CI runner are needed; the signing material never leaves
your machine.

The guide has two parts: **Part 1** once per team (about 20 minutes), **Part 2** for every release.
The texts for the store listing are ready to paste in [App Store listing](app-store-listing.md);
the privacy policy the listing links to is [docs/privacy-policy.md](../privacy-policy.md).

# Before you start

- A paid Apple Developer team and its Account Holder or Admin role (only they may create
  distribution certificates).
- The app builds on this machine: xtool and a Swift 6 toolchain on the `PATH`
  ([Install the app with xtool](../how-to/install-the-app-with-xtool.md)). With swiftly, load its
  environment in every new terminal: `. ~/.local/share/swiftly/env.sh`.
- xtool set up with the SDK of **Xcode 26 or later**: App Store Connect accepts only builds made
  with the current iOS SDK ([Upcoming requirements](https://developer.apple.com/news/upcoming-requirements/)).
  `xtool sdk status` shows the installed SDK. An older one: download the Xcode 26 `.xip` from
  [Apple's downloads](https://developer.apple.com/download/all/?q=xcode) (no Mac needed) and run
  `xtool sdk install ~/Downloads/Xcode_26*.xip`.
- `openssl`, `python3`, `zip` and `unzip` (on Ubuntu all present or `sudo apt install zip unzip`).

Three things are easy to mix up. Only the middle one signs the app:

| Thing | File | What it is for |
|---|---|---|
| APNs key | `AuthKey_<KEY ID>.p8` (on the stack's host) | The stack sends push notifications. Not used here. |
| **Apple Distribution certificate** | `distribution.p12` | Signs the store build. Created in Part 1. |
| App Store Connect API key | `AuthKey_<KEY ID>.p8` in `~/.appstoreconnect/private_keys/` | Uploads the build. Created in Part 1, step 7. |

# Part 1: once per team

All files go into one private folder:

```bash
install -d -m 0700 ~/.config/marathon/release
```

## 1. Install rcodesign

rcodesign signs for Apple on Linux. One binary, no Rust needed; the checksum is the one the
project publishes for 0.29.0:

```bash
cd /tmp
curl -fsSLO "https://github.com/indygreg/apple-platform-rs/releases/download/apple-codesign%2F0.29.0/apple-codesign-0.29.0-x86_64-unknown-linux-musl.tar.gz"
echo "dbe85cedd8ee4217b64e9a0e4c2aef92ab8bcaaa41f20bde99781ff02e600002  apple-codesign-0.29.0-x86_64-unknown-linux-musl.tar.gz" | sha256sum -c -
tar xzf apple-codesign-0.29.0-x86_64-unknown-linux-musl.tar.gz
install -d ~/.local/bin && install -m 0755 apple-codesign-0.29.0-x86_64-unknown-linux-musl/rcodesign ~/.local/bin/
rcodesign --version          # apple-codesign 0.29.0
```

If `rcodesign` is not found, add `~/.local/bin` to the `PATH`: `export PATH="$HOME/.local/bin:$PATH"`.
rcodesign's own documentation: https://gregoryszorc.com/docs/apple-codesign/stable/

## 2. Register the App ID `com.dateo.marathon`

xtool registers its development installs under an App ID of its own
(`XTL-….com.dateo.marathon`); the App Store needs the plain one.

1. Open [Identifiers › Register a new identifier](https://developer.apple.com/account/resources/identifiers/add/bundleId)
   (Identifiers › **+** › **App IDs** › **App** › Continue).
2. Description `marathon`; Bundle ID **Explicit** `com.dateo.marathon`.
3. Under **Capabilities** tick **Push Notifications**. Continue › Register.

If it says the bundle ID is taken, it is registered already: check under Identifiers that Push
Notifications is ticked and go on.

## 3. Create the certificate request

The private key is made on your machine and never leaves it; Apple only sees the request.

```bash
cd ~/.config/marathon/release
openssl req -new -newkey rsa:2048 -nodes -keyout distribution.key -out distribution.csr -subj "/CN=dateo"
chmod 0600 distribution.key
cp distribution.csr ~/Downloads/          # the browser's file picker does not show ~/.config
```

`distribution.csr` is a **request**, not a certificate: renaming it to `.cer` does not work.
Apple's background: [Create a certificate signing request](https://developer.apple.com/help/account/create-certificates/create-a-certificate-signing-request)
(it shows the Mac's Keychain Access; the `openssl` line above does the same on Linux).

## 4. Get the Apple Distribution certificate (browser)

1. Open [Certificates › Create a New Certificate](https://developer.apple.com/account/resources/certificates/add).
2. In the first section, **Software**, select **Apple Distribution**.
   In the section **Services** select **nothing**: that is where the push certificates are, and
   they cannot sign apps (their file is called `aps.cer`).
3. Continue › **Choose File** › `Downloads/distribution.csr` › Continue › **Download**.
   The file is called **`distribution.cer`**.

Apple's overview of the certificate types:
[Certificates](https://developer.apple.com/help/account/create-certificates/certificates-overview).
Your certificates: [Certificates list](https://developer.apple.com/account/resources/certificates/list).

## 5. Turn it into a `.p12`

```bash
cd ~/.config/marathon/release
mv ~/Downloads/distribution.cer distribution.cer
openssl x509 -inform der -in distribution.cer -out distribution.pem
openssl x509 -in distribution.pem -noout -subject
```

The subject must contain **`CN=Apple Distribution:`**. If it says `Apple Push Services`, step 4
picked a push certificate: revoke it under Certificates and do step 4 again.

```bash
openssl rand -base64 24 > distribution.pass
openssl pkcs12 -export -inkey distribution.key -in distribution.pem -out distribution.p12 -passout file:distribution.pass
chmod 0600 distribution.*
```

## 6. Create the App Store profile (browser)

1. Open [Profiles › Register a New Provisioning Profile](https://developer.apple.com/account/resources/profiles/add).
2. Under **Distribution** choose **App Store Connect**. Continue.
3. App ID: **`com.dateo.marathon`** (not the `XTL-…` one). Continue.
4. Certificate: the **Apple Distribution** certificate from step 4. Continue.
   "No Certificates are available" means step 4 created a different type.
5. Name `marathon App Store` › Generate › **Download**.

```bash
mv ~/Downloads/*.mobileprovision ~/.config/marathon/release/marathon_AppStore.mobileprovision
ls -la ~/.config/marathon/release/
```

The folder now holds `distribution.key`, `.csr`, `.cer`, `.pem`, `.p12`, `.pass` and
`marathon_AppStore.mobileprovision`. Your profiles:
[Profiles list](https://developer.apple.com/account/resources/profiles/list).

## 7. Prepare the upload (only for uploading)

1. **App record:** [App Store Connect › Apps](https://appstoreconnect.apple.com/apps) › **+** ›
   New App: platform iOS, name `marathon by dateo`, bundle ID `com.dateo.marathon`, SKU
   `marathon-ios` ([Add a new app](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app)).
   Then fill in the listing from [App Store listing](app-store-listing.md).
2. **API key:** [Users and Access › Integrations › App Store Connect API](https://appstoreconnect.apple.com/access/integrations/api) ›
   **+**, role **App Manager** ([Creating API keys](https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api)). Note the **Key ID** and the **Issuer ID**, download the key once:

   ```bash
   install -d -m 0700 ~/.appstoreconnect/private_keys
   mv ~/Downloads/AuthKey_<KEY ID>.p8 ~/.appstoreconnect/private_keys/
   ```

   The **App Store Connect API** key is not the APNs key (`AuthKey_…` under Keys in the developer
   account, used by the broker for push): the API key comes from App Store Connect › Integrations.
3. **No Transporter needed.** `Scripts/upload-appstore.py` uploads through the App Store Connect
   API's [build uploads](https://developer.apple.com/documentation/appstoreconnectapi/build-uploads)
   with Python and openssl only. Apple's overview of uploads:
   [Upload builds](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds).

# Part 2: every release

1. **Version.** In `Info.plist` raise `CFBundleShortVersionString` (the version people see) and
   always `CFBundleVersion` (App Store Connect refuses a build number it has seen). Merge it.
2. **Tag** on `main` and push the tag; then GitHub › Releases › Draft a new release from it:

   ```bash
   git switch main && git pull
   git tag -a v1.0.0 -m "marathon for iOS 1.0.0"
   git push origin v1.0.0
   ```

3. **Build and sign, without uploading** (checks everything before you upload):

   ```bash
   . ~/.local/share/swiftly/env.sh
   cd ~/src/github.com/dateo/marathon-ios
   Scripts/release-appstore.sh --no-upload
   ```

   The script reads `distribution.p12`, `distribution.pass` and
   `marathon_AppStore.mobileprovision` from `~/.config/marathon/release/`. To use other files,
   set `DIST_P12`, `DIST_P12_PASSWORD_FILE` or `PROFILE` to their paths, or
   `MARATHON_RELEASE_DIR` to another folder holding all three.

   It prints `release: profile read`, builds, adds what Xcode would add (a line like
   `release: iOS 26.1 SDK (…), Xcode 2610 (…)`), signs and ends with
   `release: xtool/Marathon-<version>-<build>.ipa`.

   xtool builds on Linux without Xcode's last steps, so `Scripts/appstore-prepare.py` adds them:
   the SDK version in the binary and the `DT…` build keys in `Info.plist` from xtool's Xcode SDK,
   and the icon catalog from `Release/app-icon-catalog` (When the app icon changes).

4. **Upload:** the same command without `--no-upload`, with the API key's IDs:

   ```bash
   ASC_KEY_ID=<KEY ID> ASC_ISSUER_ID=<ISSUER ID> \
   Scripts/release-appstore.sh
   ```

   Replace `<KEY ID>` and `<ISSUER ID>` with the values from step 2 of Before you start, without
   the angle brackets. It ends with `upload: COMPLETE` and `upload: done`. An IPA that is already
   signed is uploaded on its own with:

   ```bash
   ASC_KEY_ID=<KEY ID> ASC_ISSUER_ID=<ISSUER ID> \
   python3 -I Scripts/upload-appstore.py xtool/Marathon-<version>-<build>.ipa
   ```

5. **TestFlight.** When Apple has processed the build (minutes to an hour) it shows under
   App Store Connect › TestFlight ([TestFlight](https://developer.apple.com/testflight/)). Install it, check sign-in, a push notification and the terminal.
6. **Submit for review** with the texts from [App Store listing](app-store-listing.md)
   ([Submit for review](https://developer.apple.com/help/app-store-connect/manage-submissions-to-app-review/submit-for-review)).

# When the app icon changes

App Store Connect requires an icon catalog (`Assets.car`), and only Xcode's `actool` compiles it.
The compiled catalog is kept in `Release/app-icon-catalog/`, so a release needs nothing else. When
`Resources/AppIcon.png` changes, the `test` check fails until the catalog is compiled again:

1. Open the pull request with the new icon › **Checks** › ci › **Summary** › **Artifacts** ›
   `app-icon-catalog` (signed in to GitHub). The `ios` job compiled it on GitHub's macOS runner
   from the new `AppIcon.png` with `Scripts/build_icon_catalog.sh`; no Mac of your own is needed,
   nothing is signed there.
2. Replace the folder. The artifact already holds its record (`source.sha256`, `catalog.sha256`,
   `build-info.txt`):

   ```bash
   rm -rf Release/app-icon-catalog
   unzip ~/Downloads/app-icon-catalog.zip -d Release/app-icon-catalog
   git add Release/app-icon-catalog && git commit -m "chore: icon catalog for the new app icon"
   ```

# Why is the icon catalog in Git?

`Release/app-icon-catalog/Assets.car` is a compiled binary, which the OpenSSF Baseline (OSPS-QA-05.02)
asks to keep out of Git unless it can be reviewed. It stays in Git because the release is built
and signed on Linux, where `actool` does not exist, and the CI artifact it comes from expires
after 90 days and needs a GitHub sign-in to download. Building it at release time would make
every release depend on a recent macOS CI run.

Instead, the binary is reproducible and checked:

- `Scripts/build_icon_catalog.sh` is the whole build: `actool` with fixed arguments on
  `Resources/AppIcon.png`. Anyone with Xcode can run it, and the `ios` job runs it on every pull
  request and says whether its `Assets.car` is byte-identical to the one in Git.
- `source.sha256` names the `AppIcon.png` the catalog was made from, `catalog.sha256` every file
  it holds, and `build-info.txt` the Xcode that compiled it (the current one: Xcode 26.3, 17C529,
  which `Assets.car` also names inside).
- The `test` job fails if the icon changed without a new catalog, if a file differs from
  `catalog.sha256`, or if the folder holds a file the record does not list.
  `Scripts/appstore-prepare.py` checks both hash files again before the catalog goes into a
  release build.

# What does App Review need?

Every field, ready to paste, is in [App Store listing](app-store-listing.md). In short:

| Item | What to give |
|---|---|
| Sign-in for the reviewer | No account: in **App Review Information** write "Tap **Try the demo** on the sign-in screen". The demo runs every page on sample data on the phone. |
| Privacy policy URL | https://github.com/dateo/marathon-ios/blob/main/docs/privacy-policy.md ([docs/privacy-policy.md](../privacy-policy.md)) |
| App Privacy | Data Not Collected. |
| Plain HTTP | `NSAllowsArbitraryLoads` is set because stacks are reached over a VPN by IP address. Say so in the review notes: the app connects only to a server its user enters. |
| Export compliance | Answered by `ITSAppUsesNonExemptEncryption` = false in `Info.plist`. |
| Screenshots | 6.9-inch and 6.5-inch iPhone screenshots of the demo ([specifications](https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications)). |
| Category, age rating | Developer Tools; 4+. |

# How do I check it worked?

- `openssl x509 -in ~/.config/marathon/release/distribution.pem -noout -subject` contains
  `CN=Apple Distribution:`.
- The script ends with `release: xtool/Marathon-<version>-<build>.ipa`, and after an upload with
  "uploaded"; the build appears under App Store Connect › TestFlight.
- The TestFlight build shows More › Settings › Alerts through: Apple (production), and **Send a
  test notification** arrives.

# What if it does not work?

| What you see | What it means | What to do |
|---|---|---|
| The file picker does not show `distribution.csr` | `~/.config` is a hidden folder | `cp ~/.config/marathon/release/distribution.csr ~/Downloads/` (step 3), or Ctrl+H in the picker |
| `mv: cannot stat …/distribution.cer` | Apple has not issued the certificate yet | Do step 4 in the browser first; the terminal steps come after the download |
| `Could not find certificate from distribution.cer` | The file is the request (`.csr`) renamed, not a certificate | Delete it; upload the `.csr` in step 4 and use the downloaded `.cer` |
| Subject says `Apple Push Services`, the file was `aps.cer` | A push certificate (Services) instead of Apple Distribution (Software) | Revoke it; step 4 with **Software › Apple Distribution** |
| Profile page: "No Certificates are available" | No Apple Distribution certificate exists | Step 4 |
| `release: … does not exist` | A file of Part 1 is missing or has another name | `ls -la ~/.config/marathon/release/` against step 6 |
| `release: … is not a provisioning profile openssl can read` | The download is not a profile, or broken | Download the profile again (step 6) |
| "the profile is for …" | The profile is for another App ID (for example `XTL-…`) or team | Step 6 with App ID `com.dateo.marathon` |
| "this is a development or ad hoc profile" | Wrong profile type | Step 6, type **App Store Connect** |
| "the profile has no production push" | The App ID lacks Push Notifications, or the profile is older than that | Tick Push Notifications (step 2), then regenerate the profile |
| `Error: incorrect password given when decrypting PFX data` | rcodesign cannot read the AES-encrypted `.p12` OpenSSL 3 writes; scripts from before this fix passed it on | Update the checkout (`git pull`); the script now unpacks the `.p12` with openssl first. Nothing to redo |
| `release: cannot open … with the password in …` | The password file does not belong to this `.p12` | Make the `.p12` again with the same password file (step 5) |
| `xtool: Failed to obtain Swift version` | Swift is not on the `PATH` in this terminal | `. ~/.local/share/swiftly/env.sh` |
| `upload: … answered 401` | Wrong Key ID or Issuer ID, or the APNs key instead of the App Store Connect API key | Check both IDs on the API keys page and `~/.appstoreconnect/private_keys/AuthKey_<KEY ID>.p8` |
| `upload: … answered 403` | The API key's role cannot upload | Create a key with the **App Manager** (or Admin) role |
| `App Store Connect has no app com.dateo.marathon` | The app record is missing | Before you start, step 1 |
| `upload: error: 90725 SDK version issue` or `90534` | The build was made without the current SDK, or before `appstore-prepare.py` existed | `xtool sdk status`; install the Xcode 26 SDK (Before you start), `git pull`, run the script again |
| `upload: error: 90507 Missing Info.plist value … DTPlatformName` | Same: a build from before `appstore-prepare.py` | `git pull`, run the script again |
| `release: xtool's SDK is iOS 18…` | xtool was set up with an older Xcode | Install the Xcode 26 SDK (Before you start) |
| `release: cannot read the Xcode version from the SDK` | The SDK does not say which Xcode it came from | Set `XCODE_VERSION` (26.1 → `2610`) and `XCODE_BUILD` (the build in brackets on [Apple's releases](https://developer.apple.com/news/releases/), e.g. `17B55`) for the Xcode the `.xip` was |
| `upload: error: 91111 Missing app icon`, `90022` or `90023` (icon 120 × 120 or 152 × 152) | The build has no icon catalog | `git pull`; `Release/app-icon-catalog` must hold `Assets.car` |
| `release: no icon catalog in …` | The artifact is not unzipped there | Before you start, the icon catalog |
| `release: … does not match …source.sha256` or `…catalog.sha256`, or `release: no source.sha256 in …` | The catalog is not the one made from the current `AppIcon.png`, or a file in it changed | [When the app icon changes](#when-the-app-icon-changes) |
| `upload: FAILED` with a code about the version or build | The build number was used before | Raise `CFBundleVersion`, build again |
| After revoking certificates, `xtool dev` cannot install | xtool's own development certificate was revoked too | Run `xtool dev` again; if it still fails, sign in again with `xtool auth` so xtool sets up a new development certificate |

# Apple's references

- [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- [Certificates overview](https://developer.apple.com/help/account/create-certificates/certificates-overview)
- [App Store Connect API](https://developer.apple.com/help/app-store-connect/get-started/app-store-connect-api)
- [App privacy details](https://developer.apple.com/app-store/app-privacy-details/)
- [Complying with encryption export regulations](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations)

# Limitations

- The certificate lasts a year and the profile as long as the certificate; renew both (steps 3 to 6)
  before they expire. Keep `~/.config/marathon/release/` backed up: without `distribution.key`
  the certificate cannot be used on another machine.
- Licence: the app is Apache-2.0, which allows publishing it on the App Store under Apple's
  Standard EULA and accepting outside contributions without a licence exception or contributor
  agreement (contributions come in under the same licence, see CONTRIBUTING.md). Ship
  LICENSE and NOTICE with the source; releases up to v1.0.0 stay under AGPL-3.0-only.

# Citations

1. `Scripts/release-appstore.sh`: the release folder, the profile checks, the build, the signing and the upload.
2. `Scripts/appstore-prepare.py`: the SDK version, the `DT…` build keys and the icon catalog with its hash checks.
3. `Scripts/build_icon_catalog.sh`, `.github/workflows/ci.yml`: how the icon catalog is compiled and checked.
4. `Release/app-icon-catalog/build-info.txt`: the Xcode that compiled the current catalog.
5. `Release/AppStore.entitlements`: production push for the App Store build.
6. `Info.plist`, `xtool.yml`: the version, the build number and the bundle ID `com.dateo.marathon`.
