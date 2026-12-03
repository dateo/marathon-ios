---
type: Reference
title: "Repository layout"
description: "What lives where in the repository: the Swift package, the xtool files, the sources by folder, the scripts and the docs."
tags: [developer, layout, reference]
status: stable
timestamp: "2026-11-30T12:00:00Z"
sources:
  - Package.swift
  - xtool.yml
  - Info.plist
  - App.entitlements
  - .gitignore
  - Scripts/generate_assets.py
  - Scripts/render_app_icon.sh
---

# Repository layout

```text
.
├── Package.swift            the Swift package: target Marathon, iOS 17, SwiftTerm, the fonts
├── xtool.yml                bundle ID com.dateo.marathon, product, Info.plist, entitlements, icon
├── Info.plist               display name, transport exception, camera and local network texts,
│                            background push, orientations
├── App.entitlements         aps-environment (push; needs a paid Apple Developer team)
├── Resources/
│   └── AppIcon.png          1024 × 1024 app icon, rendered by Scripts/render_app_icon.sh
├── Scripts/
│   ├── generate_assets.py   the marathon mark and the Lucide icons as SwiftUI shapes
│   └── render_app_icon.sh   the app icon from marathon-app-icon.svg
├── Sources/Marathon/
│   ├── App/                 MarathonApp (entry, tabs, More), AppModel (connection, live inbox)
│   ├── Core/                BrokerClient, SSO, Keychain, Inbox and Models, JSONValue
│   ├── A2UI/                A2UISurface, A2UISurfaceView: native A2UI v1.0 rendering
│   ├── Push/                PushManager, AppDelegate: APNs, notification actions
│   ├── Features/
│   │   ├── Inbox/           the inbox and one request
│   │   ├── Agents/          agents, their sessions, New session
│   │   ├── Chat/            the conversation (ConversationThread)
│   │   ├── Sessions/        all sessions, resume and delete
│   │   ├── Usage/           usage, plan limits, models, sessions
│   │   ├── MCP/             the stack's MCP servers
│   │   ├── Containers/      containers, HostJobs (host worker operations and their output)
│   │   ├── Terminal/        TerminalScreen: the agent's tmux through SwiftTerm, the key bar
│   │   └── Settings/        Settings, SignInView, QRScannerView
│   ├── Brand/               Theme (tokens, Plex, appearance), BrandViews,
│   │                        MarathonMark.swift and LucideIcons.swift (generated, do not edit)
│   ├── UI/                  Common (StatusBadge, EmptyState, Banner, buttons, Card, Format,
│   │                        polling), MarkdownText
│   └── Resources/Fonts/     IBM Plex Sans and Mono (.ttf) with OFL-IBM-Plex.txt
├── docs/                    this documentation (OKF bundle); images/brand/ has the wordmarks
├── README.md, CONTRIBUTING.md, SECURITY.md
├── LICENSE                  Apache-2.0
├── NOTICE                   copyright and third-party attributions (Apache-2.0 section 4)
└── THIRD-PARTY-NOTICES.md   IBM Plex, Lucide, SwiftTerm
```

# What is not in Git?

`.gitignore` keeps build output and local files out: `.build/`, `.swiftpm/`, `xtool/` (xtool's
work folder), `*.ipa`, `.bsp/` (the build server file xtool writes for editors), `.DS_Store`,
`__pycache__/`, and downloaded toolchain archives (`swiftly-*.tar.gz`).

# Citations

1. `Package.swift`, `xtool.yml`, `Info.plist`, `App.entitlements`: the package and app settings.
2. `.gitignore`: what stays out of Git.
3. `Scripts/`: the generators, see [Assets](assets.md).
