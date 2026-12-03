---
type: Howto
title: "Assets"
description: "How the marathon mark, the Lucide icons and the app icon are generated from marathon's brand masters and lucide-react with generate_assets.py and render_app_icon.sh."
tags: [developer, assets, brand, icons, lucide]
aliases: [generate assets, app icon, icons, mark]
status: stable
timestamp: "2026-11-30T12:00:00Z"
generated: {by: docs-agent/1, at: "2026-11-30T12:00:00Z"}
sources:
  - Scripts/generate_assets.py
  - Scripts/render_app_icon.sh
  - Sources/Marathon/Brand/MarathonMark.swift
  - Sources/Marathon/Brand/LucideIcons.swift
  - Sources/Marathon/Brand/BrandViews.swift
  - xtool.yml
---

# Assets

The app draws no artwork by hand. The marathon mark and the Lucide icons are converted from their
sources into SwiftUI shapes by `Scripts/generate_assets.py`; the app icon is rendered from the
brand master by `Scripts/render_app_icon.sh`. Both read from a marathon checkout next to this one.

# Before you start

- A marathon checkout at `../marathon`, with the web UI's dependencies installed
  (`npm ci` in `../marathon/broker/webui`), so that lucide-react's icon files exist.
- Python 3 (standard library only).
- For the app icon: Google Chrome or Chromium; set `CHROME` if it is not `google-chrome`.

# How do I regenerate the mark and the icons?

```bash
python3 -I Scripts/generate_assets.py \
  --brand ../marathon/docs/images/brand \
  --lucide ../marathon/broker/webui/node_modules/lucide-react/dist/esm/icons
```

It writes two files into `Sources/Marathon/Brand/` (`--out` changes the folder):

| File | From | Holds |
|---|---|---|
| `MarathonMark.swift` | `marathon-symbol-light.svg`, `marathon-symbol-small-light.svg`, `marathon-wordmark-light.svg`, `marathon-wordmark-by-dateo-light.svg` | `MarathonMarkKind` (symbol, small symbol, wordmark, wordmark with "by dateo"), each master's viewBox, and one path per colour group: the m with its point, "arathon", "by dateo" |
| `LucideIcons.swift` | lucide-react's ESM icon files | `enum Lucide` with every icon in the script's `ICONS` list, each as a path on Lucide's 24-unit grid |

The script converts SVG path data (lines, curves, arcs) and the elements Lucide uses into
`Path` commands. `BrandViews.swift` colours the mark's groups from the tokens and strokes the
icons at width 2 with round caps and joins. Both generated files say "Do not edit"; change the
script or the sources, then run it again.

# How do I add an icon?

1. Find the icon's name on [lucide.dev](https://lucide.dev), for example `keyboard`.
2. Add the name to `ICONS` in `Scripts/generate_assets.py`.
3. Run the script; the icon appears as `Lucide.keyboard` (dashes become camel case).
4. Use it with `IconView(.keyboard, size: 20)`, `Label("…", lucide: .keyboard)` or
   `Lucide.keyboard.uiImage()` where only images work.

# How do I render the app icon?

```bash
Scripts/render_app_icon.sh ../marathon/docs/images/brand/marathon-app-icon.svg
```

It takes the master (the small cut in white on a `brand` tile), removes its corner radius and
scales it to 1024 × 1024, because iOS applies its own corner mask, and has headless Chrome
screenshot it into `Resources/AppIcon.png`. `xtool.yml` points `iconPath` at that file.

# How do I check it worked?

`git diff --stat` shows only the generated files changing, and the app builds. On the phone, the
sign-in screen shows the wordmark with "by dateo", the top bar the small symbol, and the tabs
their icons.

# Limitations

- The wordmark files in `docs/images/brand/` are copies of marathon's masters for the README;
  when marathon's change, copy them again.
- Lucide's licence (ISC, with MIT for the icons that come from Feather) is in
  [THIRD-PARTY-NOTICES.md](../../THIRD-PARTY-NOTICES.md); keep it when the icon set changes.

# Citations

1. `Scripts/generate_assets.py`: `ICONS`, `lucide`, `brand`, the arguments.
2. `Scripts/render_app_icon.sh`: the icon rendering.
3. `Sources/Marathon/Brand/BrandViews.swift`: `IconView`, `MarathonMark`.
4. `xtool.yml`: `iconPath`.
