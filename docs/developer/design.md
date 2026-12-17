---
type: Reference
title: "Design: the iOS app"
description: "How the app applies the dateo Design System: the marathon mark and its files, sizes and colours, tokens, type, the LoginPage, the ConversationThread, the tab order and the components."
tags: [design, dateo, brand, ios, swiftui]
aliases: [ui design, dateo design system, brand]
status: stable
timestamp: "2026-11-30T12:00:00Z"
generated: {by: docs-agent/1, at: "2026-11-30T12:00:00Z"}
sources:
  - Sources/Marathon/Brand/Theme.swift
  - Sources/Marathon/Brand/BrandViews.swift
  - Sources/Marathon/UI/Common.swift
  - Sources/Marathon/App/MarathonApp.swift
  - Sources/Marathon/Features/Settings/SignInView.swift
  - Sources/Marathon/Features/Chat/ChatView.swift
  - Sources/Marathon/Features/Usage/UsageView.swift
  - Sources/Marathon/Features/Terminal/TerminalScreen.swift
  - Sources/Marathon/Core/Inbox.swift
  - Scripts/render_app_icon.sh
---

# Design: the iOS app

The app follows the **dateo Design System**, as marathon's web UI and stackctl do: its tokens,
content rules and components, applied natively in SwiftUI. marathon's
[UI design](https://github.com/dateo/marathon/blob/main/docs/developer/ui-design.md) is the
reference for the product; this page says how the app carries it over.

## Brand

marathon is a dateo product. Its mark is **Waypoint m**: a lowercase m in mid-stride, its last
leg lifted and a point where it lands. The app never redraws it: `Scripts/generate_assets.py`
converts the masters from marathon's `docs/images/brand/` into SwiftUI paths
(`MarathonMark.swift`, see [Assets](assets.md)), and `MarathonMark` draws them in the token colours.

**Files and where the app uses them:**

| Use | Kind | Size | Ground |
| --- | --- | --- | --- |
| Top bar of the main tabs, leading edge | small symbol (`.symbolSmall`) | 24 pt high | `nav-bg`, dark colours |
| Sign-in screen, the brand band | wordmark with "by dateo" (`.wordmarkByDateo`) | 40 pt high | `nav-bg`, dark colours |
| Settings, under the last section | wordmark with "by dateo" | 36 pt high | the page, theme colours |
| App icon | `marathon-app-icon.svg`, rendered by `Scripts/render_app_icon.sh` | 1024 px | `brand` tile, square (iOS masks the corners) |
| README | `docs/images/brand/marathon-wordmark-by-dateo-light.svg` and `-dark.svg` | 360 px wide | GitHub's light or dark page |

**Colour.** The m and its point in `brand`, "arathon" in `fg`, "by dateo" in `fg-muted`. On the
dark frame (`onDark`) the dark values in either theme. The app icon is the small cut in white on
a `brand` tile.

**Sizes.** Both lockups stay above the minimum of 120 pt wide (40 pt high is about 136 pt wide,
36 pt about 122 pt); the symbol at 32 pt and below is always the small cut.

**Endorsement.** "by dateo" appears on the sign-in screen and in Settings, as on the web
sign-in page; not in the top bar.

**Don't** recolour, stretch or rotate the mark, retype the wordmark, or set the m next to a
typed "marathon". Don't use the dateo, Testudo or molekai marks for marathon.

## Tokens

Every colour comes from `Theme` (`Sources/Marathon/Brand/Theme.swift`), each with its light and
dark value from the design system's tokens. Never write a colour literal in a view; the terminal
view and its key bar are the exception where UIKit needs the dark values directly, and they use
the same token values.

| Token | Used for |
| --- | --- |
| `bg-page`, `bg-surface`, `bg-subtle`, `bg-sunken` | page ground, lists and cards, neutral badges, code and logs |
| `fg`, `fg-muted`, `fg-subtle` | text; secondary text and inactive tabs; captions, times, paths |
| `brand`, `brand-soft`, `brand-ink` | the one primary action per region, selection, links, the tint; text on `brand` |
| `bg-selected` | the chosen option in a list |
| `success`, `warning`, `danger` (+ `-soft`) | state only, always with a word |
| `border`, `border-strong`, `control-border` | rules, card edges, input edges |
| `nav-bg`, `nav-fg`, `nav-fg-active` | the frame: the top bar in both themes, the sign-in band, the terminal |
| `chart-1` … `chart-8`, `chart-grid` | agents as categories (agent N is `chart-N`, everywhere), the usage chart |

Radii: `radius-sm` 4, `radius-md` 6 (buttons, inputs), `radius-lg` 10 (cards, the prompt card).
Spacing in 4-point steps (`Theme.space(n)`). Touch targets at least 44 pt (`target-touch`).

## Type

IBM Plex Sans for the interface and IBM Plex Mono for data (paths, IDs, code, logs, the
terminal), bundled and registered at launch. Every style scales with Dynamic Type:

| Style | Font | Size |
| --- | --- | --- |
| `pageTitle`, `objectTitle`, `sectionTitle` | Plex Sans SemiBold | 22, 18, 17 |
| `bodyText` | Plex Sans | 16 (inputs too: the phone does not zoom) |
| `tableText`, `tableMedium` | Plex Sans, Medium | 15 |
| `labelText` | Plex Sans Medium | 14 |
| `captionText` | Plex Sans | 13 |
| `kpi` | Plex Sans SemiBold | 28 |
| `data`, `dataSmall` | Plex Mono | 13.5, 12 |

## Icons

Lucide, never SF Symbols: generated shapes (`LucideIcons.swift`) stroked at 2 on the 24 grid with
round caps and joins. Sizes: 14 in badges, 16 in buttons and rows, 20 in lists and the top bar,
24 in empty states. Tab items, menus and swipe actions take the icon as a template image
(`Lucide.uiImage`, `Label(_:lucide:)`).

## Frame and tabs

- **Top bar**: `nav-bg` in both themes, white title in Plex SemiBold, `nav-fg` buttons, the small
  symbol at the leading edge of each tab's first screen.
- **Tab bar**: `bg-surface`, the selected tab in `brand`, the others in `fg-muted`, the Inbox
  badge in `warning`.
- **Tab order**, by the order of tasks: **Inbox** (with the count of open requests), **Agents**,
  **Sessions**, **Usage**, **More**. More holds the stack (**Containers**, **MCP servers**) and
  **Settings**.

## LoginPage

`SignInView` is the design system's LoginPage on a phone: a 96 pt `nav-bg` band with the
reversed lockup, then the form on `bg-surface`, at most 380 pt wide. The title "Sign in" with
"to <stack>" below; banners for a session that ended (warning) or an error (danger); then one
step at a time:

1. **Which stack**: **Sign in with SSO** as the primary button, **Scan sign-in code** and **Paste
   sign-in link** as standard buttons, a hint where stackctl shows the code, a divider "or enter
   the address", the address field in Plex Mono and **Continue**, and a caption about the VPN and
   `BROKER_ALLOW`.
2. **How to sign in**: **Sign in with SSO** first and primary when the stack has it; the divider
   "or with the inbox token", the token field and **Sign in** (primary when there is no SSO);
   **Use another stack**.

The footer shows the stack's address and the app version.

## ConversationThread

`ChatView` is the design system's ConversationThread:

- your messages as `brand` bubbles; the agent's answers as full-width documents (`MarkdownText`,
  code blocks in Plex Mono on `bg-sunken` with Copy; tables fit their columns to the screen and
  scroll sideways only when a column would get too narrow to read);
- the steps an agent took as one collapsed trace line; open, each step with its state and, as
  details, the tool's input and output;
- marker lines between hairlines ("Earlier messages are not shown");
- the prompt card at the bottom: `bg-surface`, `control-border`, `radius-lg`, a 2 pt `brand`
  edge while typing, **Send** as a `brand` square and **Stop** as a danger outline;
- a strip at the top when the session waits in the inbox, on the kind's soft colour;
- the title with the agent's colour square and name under it.

## Terminal

The terminal is part of the frame: `nav-bg` ground, the dark `fg` for text, the dark `brand`
for the caret, Plex Mono 13. The key bar above the keyboard uses Plex Mono Medium 15 on
`nav-bg`, keys at least 40 × 36 pt; **Ctrl** lights up in `brand` while held. Every key has a
spoken name for VoiceOver ("Control B, the tmux prefix").

## Components

| Component | In the app |
| --- | --- |
| StatusBadge | A word on its soft ground with an optional icon; colour is never the only signal |
| EmptyState | A plural title, one sentence, the one thing to do ("No waiting requests") |
| Banner | A bold first sentence says what, the next what it means and what to do |
| Buttons | Primary (one per region), standard (outlined) and danger outline; 44 pt, `radius-md`, label = verb + object |
| Card | `bg-surface`, 1 pt `border`, `radius-lg` |
| KpiTile, meter | Usage: headline figures; plan limits in `brand`, `warning` from 75 %, `danger` from 90 %, the share always printed |
| AgentChip | An agent by name with its `chart-N` colour |

## Content

- Sentence case everywhere ("Send a test notification", "MCP servers").
- No exclamation marks, no emoji; `…` for "in progress"; `›` for paths through the app
  ("More › Settings").
- Errors say what happened and what to do: "This phone may not use the stack inbox. Add its
  address to BROKER_ALLOW on the stack."
- Numbers with thousands separators, compact counts with a non-breaking space (611 k), relative
  times ending in "ago".

## State words

The same words as the web UI and stackctl:

| Where | Words |
| --- | --- |
| Inbox | Decision (`warning`), Question (`brand`), Startup question (`warning`), Interrupted (`danger`), Background, 1 open point / N open points (`warning`), Idle (`success`), Urgent (`danger`) · Sending…, Not delivered |
| Agents, Sessions | Working, Needs you, Background, New, Idle, Sleeping, Ended, Interrupted · Not connected |
| Operations | Queued, Running, Done, Did not finish |
| Notifications | Not registered, Notifications off, Registering…, Registered |

## Review gate

Before a change to the interface is done: light and dark, the largest Dynamic Type size, an
iPhone SE width and a large phone, landscape, and VoiceOver on the changed screen.

# Citations

1. `Sources/Marathon/Brand/Theme.swift`: tokens, radii, spacing, type, the frame's appearance.
2. `Sources/Marathon/Brand/BrandViews.swift`: `IconView`, `MarathonMark`, `AgentChip`.
3. `Sources/Marathon/UI/Common.swift`: StatusBadge, EmptyState, Banner, buttons, Card, Format.
4. `Sources/Marathon/App/MarathonApp.swift`: tabs and their order, the top bar symbol.
5. `Sources/Marathon/Features/Settings/SignInView.swift`: the LoginPage.
6. `Sources/Marathon/Features/Chat/ChatView.swift`: the ConversationThread.
7. `Sources/Marathon/Features/Terminal/TerminalScreen.swift`: the terminal and its key bar.
8. `Sources/Marathon/Features/Usage/UsageView.swift`: KpiTile and meters.
9. `Sources/Marathon/Core/Inbox.swift`, `Features/Agents/AgentsView.swift`: the state words.
