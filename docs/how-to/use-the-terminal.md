---
type: Howto
title: "How do I use the terminal?"
description: "Open an agent's tmux in the app through the stack's host worker, type with the key bar for Esc, Tab, Ctrl, the arrows and the tmux prefix, and leave without stopping anything."
tags: [howto, terminal, tmux, host-worker]
aliases: [tmux, shell, key bar, swiftterm]
status: stable
timestamp: "2026-11-30T12:00:00Z"
generated: {by: docs-agent/1, at: "2026-11-30T12:00:00Z"}
sources:
  - Sources/Marathon/Features/Terminal/TerminalScreen.swift
  - Sources/Marathon/Features/Agents/AgentsView.swift
  - Sources/Marathon/Features/Chat/ChatView.swift
  - Package.swift
---

# How do I use the terminal?

Tap **Terminal** next to an agent on the **Agents** tab. The app opens the agent's tmux, the same
one you attach to on the host, through the stack's host worker. Type with the phone's keyboard
and the key bar above it; tap **Detach** to leave. tmux and the agent keep running.

# Before you start

- A host worker runs on the stack: `stackctl serve` or the stackctl TUI. Without it the broker
  cannot open a terminal. See marathon's
  [Run the host worker](https://github.com/dateo/marathon/blob/main/docs/how-to/run-the-host-worker.md).
- You are signed in ([Sign in](sign-in.md)).

# Steps

1. **Open the terminal**, in one of three places:
   - **Agents** tab, **Terminal** in an agent's header: the agent's tmux as it is;
   - **Agents** tab, swipe a session to the right, **Terminal**: tmux on the pane that session
     runs in;
   - in a conversation, the terminal button at the top: the session's pane, when known.
2. The screen says "Opening the terminal…" until the host worker has attached; then the
   keyboard opens.
3. **Type.** The key bar above the keyboard has what phone keyboards lack:

   | Key | Sends |
   |---|---|
   | **Esc** | Escape, for example to interrupt the agent |
   | **Tab** | Tab |
   | **Ctrl** | Holds Ctrl for the next key (it lights up while held) |
   | **^C** | Ctrl-C |
   | **^B** | Ctrl-B, the tmux prefix |
   | **← ↑ ↓ →** | The arrow keys |
   | **PgUp**, **PgDn** | Page up and down, for example in tmux's scroll mode |

4. **Look up a tmux key.** The keyboard button at the top opens **tmux shortcuts**: windows,
   panes, scrolling and the agent's own keys. `^b` means Ctrl-b, then the key; on the key bar,
   **^B**, then the key.
5. **Leave** with **Detach** (or `^b d`). Only the view ends.

Turning the phone or opening the keyboard changes the terminal's size; the app tells tmux the
new size.

# How do I check it worked?

The agent's tmux status bar shows at the bottom of the screen, and what you type appears in the
pane. The title shows the agent in its colour and, when opened on a session, its pane.

# What if it does not work?

| What you see | What it means | What to do |
|---|---|---|
| "The terminal ended." with "The connection to the stack ended, or the host worker (stackctl serve) did not open the terminal" | No host worker is connected (the broker refuses the terminal), the worker did not attach within the broker's 15 seconds, or the phone lost the stack | Check that stackctl or `stackctl serve` runs (**More › Containers** shows "No host worker yet" otherwise) and the worker's log (`journalctl --user -u stackctl-serve`), then **Open it again** |
| "The terminal ended." with another reason | The broker or the worker closed the terminal and said why | Act on the reason, then **Open it again** |
| "Detached. tmux keeps running in the agent." | You tapped **Detach** or left the screen | **Open it again** to come back |
| Keys reach the wrong window | tmux is in another window or pane | `^B`, then `w` to pick the window |

More: [Troubleshoot the app](troubleshoot.md).

# Limitations

- A terminal needs the host worker; when it stops, open terminals end.
- Everything typed goes into the agent's container as you; the terminal has the full power of the
  agent's shell. Keep the phone locked.

# Citations

1. `Sources/Marathon/Features/Terminal/TerminalScreen.swift`: the screen, the WebSocket to `/api/term`, resize, the key bar, the shortcuts, the messages.
2. `Sources/Marathon/Features/Agents/AgentsView.swift`, `Sources/Marathon/Features/Chat/ChatView.swift`: where the terminal opens.
3. `Package.swift`: SwiftTerm, the terminal emulator.
4. marathon `broker/term.go` and `docs/architecture/host-worker.md`: the broker's bridge to the host worker.
