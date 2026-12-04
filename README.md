<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/brand/marathon-wordmark-by-dateo-dark.svg">
    <img src="docs/images/brand/marathon-wordmark-by-dateo-light.svg" alt="marathon by dateo" width="360">
  </picture>
</p>

<p align="center"><strong>Answer your agents from your iPhone, even from the lock screen.</strong></p>

<p align="center">
  <a href="https://github.com/dateo/marathon-ios/actions/workflows/ci.yml"><img src="https://github.com/dateo/marathon-ios/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Apache--2.0-1f5fd1" alt="License: Apache-2.0"></a>
  <a href="docs/developer/openssf-baseline.md"><img src="https://img.shields.io/badge/OpenSSF%20Baseline-Level%201-1f5fd1" alt="OpenSSF Baseline Level 1"></a>
  <img src="https://img.shields.io/badge/iOS-17%2B-1f5fd1" alt="iOS 17 or newer">
  <img src="https://img.shields.io/badge/Swift-6-1f5fd1" alt="Swift 6">
</p>

marathon for iOS is the native iPhone app for [marathon](https://github.com/dateo/marathon), the
self-hosted stack that runs up to 64 coding agents in Docker and collects everything they wait
for in one inbox. The app answers that inbox, shows what every agent and session does, lets you
read and write their conversations, opens an agent's terminal, and shows usage, MCP servers and
containers. When a new request lands, the stack alerts the phone through Apple's push service,
and a decision can be allowed or denied right from the notification. The app talks only to your
own stack, through the same API as marathon's web UI. It is open source (Apache-2.0) and builds on
Linux with [xtool](https://github.com/xtool-org/xtool), without Xcode.

## What it does

### Answer from your phone

- **The inbox, natively.** Each request names its session. Decisions, questions, finished turns with their open points,
  `ask_user` questions, interrupted sessions and startup questions. Every request is the
  broker's [A2UI](docs/developer/developer-guide.md#how-is-an-inbox-request-rendered) v1.0
  surface, drawn with native controls: text fields, choices as chips or a list, and the answer
  buttons at the bottom, the primary one first.
- **Notifications that answer.** A decision has **Allow** and **Deny**, a finished turn has
  **Reply** with the next prompt; both ask for Face ID or the passcode first. Any other
  notification opens its request.
- **Swipe to answer.** In the list, swipe a decision to allow or deny it, or a finished turn to
  dismiss it (an interrupted session too).
- **Always current.** While the app is open the inbox is live; the badge counts the open
  requests, and alerts for requests answered elsewhere disappear.

### Watch your agents

- **Agents.** Every agent in its colour, every session with a face that shows its mood, its state
  (Working, Needs you, Idle, Background, Sleeping …), what it does in plain words, the step of its
  task list it is on, and its reported runs. Answer, open the terminal or stop a session with a
  swipe; resume the sessions a container restart stopped; sign an agent in to its account; see
  which model a local agent runs.
- **Rename sessions.** Give a session your own name from the conversation or the Sessions tab;
  an empty name brings back its own title.
- **Conversations.** Your messages, the agent's answers as Markdown with code you can copy, and
  the steps it took as one line you can open, with the screenshots its tools took. Write the next
  prompt with photos, the camera or files attached, stop a turn, or resume an ended session by
  writing to it. A message sent while the agent works shows as queued until it reads it.
- **Session details and files.** The issues and merge requests a session worked on, the files it
  read and changed, the skills and MCP servers it used; files open in a viewer with Markdown and
  HTML previews.
- **Artifact library.** The published artifacts of every account in the stack, opened from the
  stack's own copy.
- **Terminal.** The agent's tmux in the app, through the stack's host worker, with a key bar for
  Esc, Tab, Ctrl, the arrows and the tmux prefix, and a sheet of tmux shortcuts. Detach ends only
  the view; tmux and the agent keep running.
- **Sessions and usage.** All sessions, running and ended, with search and filters; resume or
  delete ended ones. Usage for today, 7 or 30 days: cost per day by agent, plan limits as meters,
  models and the most expensive sessions, as an estimate at API list prices.

### Run the stack

- **MCP servers.** The stack's MCP servers with their status in every agent; switch one on or
  off for all agents, check now, or remove a server an agent added itself.
- **Containers.** State, image freshness and configuration of every service; check for updates,
  update, restart, show logs, update all and apply the configuration, with the output followed
  live. Operations that end sessions ask first.
- **New sessions.** Start a session on any agent from the Inbox or Agents tab: in a folder, with a
  first prompt, continuing one of the agent's earlier sessions, or in a team. It opens in the
  terminal.
- **Teams.** Agents that work together through phei: make standing teams from agents, choose a
  leader and how it may start sessions, add running sessions to a team or take them out.
- **Channels.** How phei reaches you: the channels it runs, what each can do, and whether it
  stays in your infrastructure.
- **Local model.** Choose the model the local agents run on the stack's own model server.

### Sign in your way

- **Try it first.** **Try the demo** on the sign-in screen opens every page with sample data on
  the phone, no stack needed.

- **Single sign-on first.** When the stack has OIDC set up, **Sign in with SSO** opens your
  provider in the system sign-in sheet; the stack hands the app a one-time code that only this
  app can redeem (PKCE). The address is kept, so a later sign-in is one tap.
- **Sign-in code.** Scan the QR code stackctl shows, paste its link, or type the address. Where
  the stack allows it, the link's inbox token signs in directly.
- **Kept on the phone only.** The address and the token or session stay in the keychain, on
  this device.

## Quick start

On Linux or macOS with xtool set up and the iPhone connected by USB:

```bash
git clone https://github.com/dateo/marathon-ios.git
cd marathon-ios
xtool setup        # once: Apple ID sign-in and the iOS SDK
xtool dev          # build, sign and install on the connected iPhone
```

Then make the stack reachable from the phone (a VPN such as WireGuard), allow the phone's address
in `BROKER_ALLOW`, open the app and choose **Sign in with SSO**, or **Scan sign-in code** and scan
the code stackctl shows (Inbox tab, `W`). Allow notifications when the app asks. The full
walkthrough is in [Install the app with xtool](docs/how-to/install-the-app-with-xtool.md),
[Sign in](docs/how-to/sign-in.md) and [Get notifications](docs/how-to/get-notifications.md).

## Requirements

| You need | For |
|---|---|
| A running [marathon](https://github.com/dateo/marathon) stack | everything the app shows; the app has no data of its own |
| An iPhone with iOS 17 or newer | running the app |
| [xtool](https://github.com/xtool-org/xtool) with a Swift 6 toolchain, on Linux or macOS | building, signing and installing without Xcode |
| An Apple ID; for notifications a paid Apple Developer team | signing; the `aps-environment` entitlement |
| A network path from the phone to the stack, best a VPN | the broker speaks plain HTTP |
| A host worker on the stack (`stackctl serve` or stackctl open) | Containers, session resume and delete, MCP changes and the terminal |
| An APNs key on the stack (`BROKER_APNS_*`) | notifications |

## Everyday commands

| Command | Does |
|---|---|
| `xtool dev` | Build, sign and install on the connected iPhone |
| `xtool dev build` | Build only |
| `python3 -I Scripts/generate_assets.py --brand … --lucide …` | Regenerate the marathon mark and the Lucide icons as SwiftUI shapes |
| `Scripts/render_app_icon.sh …/marathon-app-icon.svg` | Render `Resources/AppIcon.png` from the brand master |

## How it fits together

- **The app** (SwiftUI, `Sources/Marathon/`) calls the session-broker's UI API (`/api/…`) with
  `Authorization: Bearer`: the stack's inbox token or the session the broker issued after SSO.
- **The session-broker** (in marathon) holds the inbox, answers the app's long poll, and sends a
  push through Apple for every new request.
- **The host worker** (stackctl on the stack's host) runs container operations, session resume
  and delete, MCP list changes and the terminal for the app, as it does for the web UI.

The [architecture overview](docs/architecture/overview.md) has the Mermaid diagrams: the parts,
the [sign-in](docs/architecture/sign-in.md), [notifications](docs/architecture/notifications.md)
and the [security model](docs/architecture/security.md). All documentation is in
[docs/](docs/index.md), an [OKF](https://github.com/GoogleCloudPlatform/knowledge-catalog/blob/main/okf/SPEC.md)
bundle.

## Codebases

marathon for iOS is this repository. The stack it talks to, with the session-broker, stackctl and
the web UI, is [marathon](https://github.com/dateo/marathon); the stack's side of push and SSO is
documented there. The mark and the icons are generated from marathon's brand masters and
lucide-react, see [Assets](docs/developer/assets.md). The terminal uses
[SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) as a Swift package.

## Security in short

The app talks only to the stack you sign in to. Anyone holding the stack's inbox token or an SSO
session can approve commands in your agents and open their terminal, so the app keeps either in
the keychain, readable after the first unlock and never leaving this device, and sends it only as
a Bearer header. The broker speaks plain HTTP, so reach it over a VPN and keep the phone's address
in `BROKER_ALLOW`. Allow, Deny and Reply on a notification need Face ID or the passcode. See
[Security model](docs/architecture/security.md). Report vulnerabilities privately, as
[SECURITY.md](SECURITY.md) explains.

## Contributing

Questions, bugs and proposals go into [GitHub issues](https://github.com/dateo/marathon-ios/issues);
[CONTRIBUTING.md](CONTRIBUTING.md) explains how to report a bug and how a change gets in.

```bash
xtool dev build    # does it compile
xtool dev          # try it on the phone, against a test broker
```

The [developer guide](docs/developer/developer-guide.md) explains the parts of the app and how to
try a change; the interface follows the dateo Design System, see
[Design](docs/developer/design.md) and the [conventions](docs/developer/conventions.md).

## License

marathon for iOS is licensed under the [Apache License 2.0](LICENSE) (Apache-2.0); see
[NOTICE](NOTICE). The fonts, icons and libraries it includes keep their own licences, listed in
[THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md). Releases up to v1.0.0 were published under the
GNU Affero General Public License v3.0 (AGPL-3.0-only).

marathon is a dateo project.
