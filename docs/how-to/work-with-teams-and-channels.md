---
type: Howto
title: "How do I work with teams and channels?"
description: "Make a standing team from agents, choose its leader and how it may start sessions, add running sessions to it or take them out, start a session in a team, and see which channels phei reaches you through."
tags: [howto, teams, channels, phei]
aliases: [team, leader, spawn, channel]
status: stable
timestamp: "2026-12-03T12:00:00Z"
generated: {by: docs-agent/1, at: "2026-12-03T12:00:00Z"}
sources:
  - Sources/Marathon/Features/Teams/TeamsView.swift
  - Sources/Marathon/Features/Teams/ChannelsView.swift
  - Sources/Marathon/Features/Agents/AgentsView.swift
---

# How do I work with teams and channels?

Open **More › Teams** and tap **+** to make a team from agents. Sessions of those agents join it
when you start them in the team (**New session**, **Team**) or add them from the team's menu.
**More › Channels** shows how phei reaches you.

# Before you start

- The stack runs phei and the broker knows it (`PHEI_URL`, `PHEI_TOKEN`); otherwise both pages
  say that phei is not configured.
- You are signed in ([Sign in](sign-in.md)).

# Steps

1. **Make a team.** **More › Teams**, **+**: a name, the agents in it, and a leader, or
   "No leader (phei picks one)". **Create team**.
2. **Let the leader start sessions.** Open the team's menu (**…**), **Edit**: "Ask me first"
   puts every start in the inbox as a question; "Without asking" lets the leader start them, at
   most the number you set at a time.
3. **Start a session in the team.** **New session** (Inbox or Agents tab), pick the agent, then
   the team under **Team**. The form also offers to continue one of the agent's earlier sessions.
   The session opens in the terminal.
4. **Add or take out a running session.** In the team's menu, **Add a session** lists the running
   sessions of the team's agents that are not in it yet. **Leave** on a member takes it out.
5. **Delete a team.** The team's menu, **Delete**: its sessions leave the team and are told, its
   open tasks are dropped; the agents keep working on their own.
6. **See the channels.** **More › Channels** lists the channels phei runs now, what each can do
   (buttons, free text, forms, threads, …) and its reach: **internal** stays in your
   infrastructure, **external cloud** is a cloud outside it and never used for local agents.

# How do I check it worked?

The team card shows its members with their role (leader or member), what each session does, and
"spawned" with the task for sessions the leader started.

# What if it does not work?

| What you see | What it means | What to do |
|---|---|---|
| "phei is not configured for the broker" | The broker has no `PHEI_URL` or `PHEI_TOKEN` | Run `./scripts/phei-config.py` on the host and recreate the broker |
| "phei: it does not accept the broker's token" | phei and the broker disagree on the token | Run `./scripts/phei-config.py` and recreate phei |
| A team made by its agents has no menu | Teams the agents formed themselves are shown as they are | Make a standing team to edit it |
| "this team does not include … (any more)" when starting a session | The team changed since the form loaded | Pick the agent again so the form reloads |

# Limitations

- Adding a channel is done on the host (`phei/channels.yaml`, `phei/phei.env`, then
  `./scripts/phei-config.py && docker compose up -d --force-recreate phei`), not in the app.

# Citations

1. `Sources/Marathon/Features/Teams/TeamsView.swift`: the Teams page, starting a session in a team, adding and taking out sessions.
2. `Sources/Marathon/Features/Teams/ChannelsView.swift`: the Channels page.
3. `Sources/Marathon/Features/Agents/AgentsView.swift`: where a session shows its team.
