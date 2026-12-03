# Documentation update log

## 2026-12-03

* **Update**: Relicensed under the Apache License 2.0 (Apache-2.0); releases up to v1.0.0 stay under AGPL-3.0-only. `LICENSE` holds the Apache-2.0 text, the new `NOTICE` the copyright and the third-party attributions; the README, `CONTRIBUTING.md` (inbound = outbound), `THIRD-PARTY-NOTICES.md`, `security-insights.yml`, `.github/about.json`, the [App Store listing](developer/app-store-listing.md), [How do I release the app?](developer/release.md), the [repository layout](developer/repository-layout.md) and [OpenSSF Baseline Level 1](developer/openssf-baseline.md) say so.

## 2026-12-02

* **Update**: `Scripts/release-appstore.sh` reads the certificate, its password and the profile from `~/.config/marathon/release/` by default, so a release needs only `ASC_KEY_ID` and `ASC_ISSUER_ID`; `DIST_P12`, `DIST_P12_PASSWORD_FILE`, `PROFILE` or `MARATHON_RELEASE_DIR` still choose other files ([How do I release the app?](developer/release.md)).
* **Update**: Questions with a few options can be answered from the notification: **Yes** and **No**, or **1** to **4** with the options numbered in the text. The app registers the categories `MARATHON_YESNO`, `MARATHON_PICK2` … `4`, `MARATHON_IDLE_YESNO` and `MARATHON_IDLE_PICK2` … `3`, and sends the action the broker put in the payload's `quick` list for the button ([notifications](architecture/notifications.md), [Answer from the phone](how-to/answer-from-the-phone.md)).

## 2026-11-30

* **Creation**: [Privacy policy](privacy-policy.md) (the App Store's privacy policy URL) and [App Store listing](developer/app-store-listing.md) with every field ready to paste; [How do I release the app?](developer/release.md) links Apple's pages at every step.
* **Update**: [How do I release the app?](developer/release.md) is now one guide from an empty Apple account to the upload: rcodesign, the App ID `com.dateo.marathon`, the certificate request, the Apple Distribution certificate (Software, not Services), the `.p12`, the App Store profile, the upload setup, then every release; with the mistakes seen in practice as troubleshooting rows.
* **Update**: [Sign in](how-to/sign-in.md) has "Can I try the app without a stack?" (the demo); [How do I release the app?](developer/release.md) points App Review to **Try the demo**; the README mentions it.
* **Creation**: [How do I release the app?](developer/release.md): version 1.0.0 (build 1) in `Info.plist`, the export compliance answer, `Release/AppStore.entitlements` (APNs production) and `Scripts/release-appstore.sh`, which builds, signs and uploads the App Store build on Linux.
* **Creation**: [OpenSSF Baseline Level 1](developer/openssf-baseline.md): the control-by-control evidence, `security-insights.yml`, the CI workflow (commit messages, gitleaks, no build output, scripts, iOS build), the ruleset for `main`, the bug report form, the commit hooks (`make hooks`) and `Scripts/github-settings.sh`, which also sets the GitHub About section from `.github/about.json`. CONTRIBUTING.md and the README badges say so.
* **Creation**: [Work with teams and channels](how-to/work-with-teams-and-channels.md): the app's Teams and Channels pages, starting a session in a team, adding and taking out sessions.
* **Update**: The [glossary](glossary.md) has channel, local agent, standing team, stopped by restart and team; `README.md` lists the faces, renaming, resume after a restart, agent sign-in, Teams, Channels and the local model.
* **Fix**: The terminal's SwiftTerm is pinned to 1.2.5: later releases leave out the iOS sources when their manifest runs on Linux, so `xtool dev` stopped with "cannot find type 'TerminalView' in scope". [Install with xtool](how-to/install-the-app-with-xtool.md), [Troubleshoot](how-to/troubleshoot.md) and the third-party notices say so.
* **Creation**: Set up `docs/` as an OKF bundle, in the structure of marathon's documentation, with [how-to guides](how-to/) (install with xtool, sign in, notifications, answering from the phone, the terminal, troubleshooting), [architecture](architecture/) (overview, sign-in, notifications, security model, with Mermaid diagrams), a [developer guide](developer/) (developer guide, repository layout, conventions, design, assets) and a [glossary](glossary.md).
* **Update**: `README.md` rewritten as the project's front page in the shape of marathon's README, with the marathon wordmark in [images/brand/](images/brand/); `LICENSE` (AGPL-3.0-only), `THIRD-PARTY-NOTICES.md` (IBM Plex, Lucide, SwiftTerm), `CONTRIBUTING.md` and `SECURITY.md` at the repository root.
