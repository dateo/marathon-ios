# Documentation update log

## 2026-11-30

* **Fix**: The terminal's SwiftTerm is pinned to 1.2.5: later releases leave out the iOS sources when their manifest runs on Linux, so `xtool dev` stopped with "cannot find type 'TerminalView' in scope". [Install with xtool](how-to/install-the-app-with-xtool.md), [Troubleshoot](how-to/troubleshoot.md) and the third-party notices say so.
* **Creation**: Set up `docs/` as an OKF bundle, in the structure of marathon's documentation, with [how-to guides](how-to/) (install with xtool, sign in, notifications, answering from the phone, the terminal, troubleshooting), [architecture](architecture/) (overview, sign-in, notifications, security model, with Mermaid diagrams), a [developer guide](developer/) (developer guide, repository layout, conventions, design, assets) and a [glossary](glossary.md).
* **Update**: `README.md` rewritten as the project's front page in the shape of marathon's README, with the marathon wordmark in [images/brand/](images/brand/); `LICENSE` (AGPL-3.0-only), `THIRD-PARTY-NOTICES.md` (IBM Plex, Lucide, SwiftTerm), `CONTRIBUTING.md` and `SECURITY.md` at the repository root.
