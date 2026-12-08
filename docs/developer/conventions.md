---
type: Reference
title: "Conventions"
description: "The rules the app's code and docs follow: the dateo Design System through Theme tokens, IBM Plex and Lucide, no SF Symbols, wording and state words, security rules, commit messages and the documentation format."
tags: [developer, conventions, design, security, docs]
status: stable
timestamp: "2026-12-03T12:00:00Z"
generated: {by: docs-agent/1, at: "2026-12-03T12:00:00Z"}
sources:
  - Package.swift
  - Sources/Marathon/Brand/Theme.swift
  - Sources/Marathon/Brand/BrandViews.swift
  - Sources/Marathon/UI/Common.swift
  - Sources/Marathon/Core/BrokerClient.swift
  - Sources/Marathon/Core/Keychain.swift
  - Scripts/generate_assets.py
---

# Conventions

# How are dependencies chosen and pinned?

- As few as possible: SwiftUI and Apple's frameworks. The one package is SwiftTerm, for the
  terminal, pinned with `exact:` in `Package.swift`.
- A new package is pinned to an exact version released at least two weeks ago, and listed with
  its licence in `THIRD-PARTY-NOTICES.md`; `make licences` copies that file into the app, which
  shows it under More › Settings › Licences (`make check` fails until the copy matches).
- The design tokens and IBM Plex come from the DateoTokens Swift package (`github.com/dateo/ui`,
  generated from the dateo Design System's `tokens.json`). The repository is private, so the package
  is vendored in `Vendor/DateoTokens` from a release tag (`Vendor/update-dateo-tokens.sh`, never
  edited by hand). Never type a colour, radius or
  spacing value into the app. Icons are not a package: Lucide is converted into Swift by `Scripts/generate_assets.py`
  ([Assets](assets.md)). The script uses only Python's standard library.

# Which design rules apply?

- The app follows the dateo Design System, see [Design](design.md).
- **Colours only from `Theme`**, each token with its light and dark value. No colour literals in
  views, no system colours for content. The one exception is the terminal's UIKit view and key
  bar, which take the dark token values as hex because they stay dark in both themes.
- **Type only from the `Font` styles in `Theme.swift`**: IBM Plex Sans for the interface, IBM
  Plex Mono for data (paths, IDs, code, logs). They scale with Dynamic Type.
- **Icons only from Lucide**, through `IconView`, `Label(_:lucide:)` or `Lucide.uiImage`. **No SF
  Symbols**: they are not part of the design system, and the app must look like the web UI.
  A missing icon is added to `ICONS` in the generator, never drawn by hand.
- **The mark only from `MarathonMark`**, generated from marathon's brand masters; never redraw,
  recolour or retype it.
- The shared components in `UI/Common.swift` (StatusBadge, EmptyState, Banner,
  `DateoButtonStyle`, Card, SectionHeader) before anything new. One primary button per region.
- Agents always in their identity colour, `Theme.agentColor` (agent N is `chart-N`).
- Touch targets at least 44 pt (`Theme.targetTouch`); inputs use 16-point text.

# How is the interface worded?

- Sentence case for titles, tabs, buttons and headers.
- The web UI's state words (Decision, Question, Needs you, Working, Idle, …), from `KindBadge`;
  colour is never the only signal.
- Errors and empty states say what happened, what it means and what to do, in full sentences.
  Never just "failed" or "Error: …".
- No exclamation marks or emoji; `…` for "in progress", `›` for paths through the app.

# Which security rules must every change keep?

- The token or SSO session lives only in the keychain item (`Keychain.swift`,
  after first unlock, this device only), never in `UserDefaults`, files or logs.
- Requests to the broker go through `BrokerClient` (Bearer header, no cookies). A new endpoint
  is one the broker's UI API already has; the app never talks to anything else but the stack
  and the sign-in sheet.
- No logging of tokens, session values, device tokens or request bodies. The app has no
  `print` or `Logger` calls; keep it that way.
- Notification actions that answer a request carry `authenticationRequired`.
- A 401 always ends the session through `AppModel.sessionEnded`.

# How do we stay compatible with the stack?

The app and the stack update separately. New fields from the broker are optional when decoded
(`decodeIfPresent`, defaults), unknown inbox kinds show their kind as the badge, and an A2UI
component the app does not know is skipped. Features that need a newer broker check for it
first, as the sign-in checks `ssoApp` in `/api/node`.

# How are commits written?

- Conventional prefixes: `feat:`, `fix:`, `docs:`, `chore:`; a short subject in plain words,
  then a body that says what changes for the user and why.
- No tooling attribution, generator notes or trailers in commit messages, pull requests, code
  or docs (the docs' OKF `generated` key is the exception, see below).
- `main` changes through pull requests; the history is not rewritten.

# How are the docs written?

- English, plain words, question-shaped headings with the answer first; every section stands
  on its own.
- The `docs/` folder is an [OKF](https://github.com/GoogleCloudPlatform/knowledge-catalog/blob/main/okf/SPEC.md)
  bundle: every page has YAML frontmatter with `type`, `title`, a one-sentence `description`,
  `tags`, `status`, `timestamp` and `generated` (and `aliases` where people search other words);
  code-derived pages list `sources` and end with `# Citations`. `generated` is OKF's record of
  how a page was written, `{by: docs-agent/1, at: "<time>"}`; it is the one place for it, the
  commit rule below still holds for everything else. `index.md` files list the pages (only the root one has
  frontmatter, `okf_version`); `log.md` records changes under `## YYYY-MM-DD` headings, newest
  first.
- How-to pages follow "Before you start", "Steps", "How do I check it worked?", "What if it does
  not work?", "Limitations".
- Diagrams are Mermaid code blocks, without `;` in messages (it ends a statement on GitHub).
- The stack's side (broker settings, endpoints) is documented in marathon and linked, not
  copied.
- `README.md` stays plain Markdown without frontmatter and links into `docs/`.

# Citations

1. `Package.swift`: the pinned dependency.
2. `Sources/Marathon/Brand/Theme.swift`, `Sources/Marathon/Brand/BrandViews.swift`, `Sources/Marathon/UI/Common.swift`: the design tokens and shared views the design rules name.
3. `Sources/Marathon/Core/BrokerClient.swift`, `Sources/Marathon/Core/Keychain.swift`: the security rules for requests and stored secrets.
4. `Scripts/generate_assets.py`: the generated icon and mark sources.
