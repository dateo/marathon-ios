---
type: Reference
title: "OpenSSF Baseline Level 1"
description: "How the iPhone app meets each control of the OpenSSF Open Source Project Security Baseline at Level 1, with the evidence and the GitHub settings it depends on."
tags: [security, openssf, baseline, governance, ci]
aliases: [osps baseline, security baseline]
status: stable
timestamp: "2026-12-03T14:15:00Z"
generated: {by: docs-agent/1, at: "2026-12-03T14:15:00Z"}
sources:
  - .github/workflows/ci.yml
  - .github/rulesets/main.json
  - .github/about.json
  - .github/ISSUE_TEMPLATE/bug_report.yml
  - Scripts/hooks/pre-commit
  - Scripts/hooks/commit-msg
  - Scripts/github-settings.sh
  - security-insights.yml
  - Package.swift
  - Package.resolved
  - SECURITY.md
  - CONTRIBUTING.md
  - Scripts/build_icon_catalog.sh
  - Release/app-icon-catalog/catalog.sha256
---

# OpenSSF Baseline Level 1

The app follows Level 1 of the [OpenSSF Open Source Project Security Baseline](https://baseline.openssf.org/)
(OSPS Baseline), version [2026.08.28](https://baseline.openssf.org/versions/2026-08-28.html), as
[marathon](https://github.com/dateo/marathon/blob/main/docs/developer/openssf-baseline.md) does.
[`security-insights.yml`](../../security-insights.yml) states the same facts in machine-readable
form for Baseline tooling.

Most controls are met by files in the repository. Some depend on GitHub settings: those are
written down as code (`.github/rulesets/main.json`, `.github/about.json`) and applied by
`Scripts/github-settings.sh` (see "Which settings does GitHub need?" below).

# How is each control met?

| Control | What it asks | How the app meets it |
|---|---|---|
| OSPS-AC-01.01 | Multi-factor authentication for sensitive actions in the repository | The dateo organisation requires two-factor authentication for its members (organisation setting; `Scripts/github-settings.sh` prints it). |
| OSPS-AC-02.01 | New collaborators get the lowest privileges by default | The organisation's default repository permission is "read" or "none" (the script prints it); maintainers grant more by hand. |
| OSPS-AC-03.01 | No direct commits to the primary branch | Ruleset `main`: changes only through pull requests; CI checks `test` and `ios` must pass. |
| OSPS-AC-03.02 | Deleting the primary branch needs explicit intent | Ruleset `main` blocks deletion and force pushes. |
| OSPS-BR-01.01 | CI sanitises untrusted metadata | `ci.yml` passes the base branch name only through an environment variable, checks it against a safe pattern, and never interpolates PR titles, branch names or commit messages into scripts. |
| OSPS-BR-01.03 | Untrusted code never reaches privileged credentials | Pull requests run on `pull_request` (never `pull_request_target`) with a read-only token, `persist-credentials: false` and no secrets; the iOS build signs nothing. |
| OSPS-BR-03.01 | Project URLs only over encrypted channels | The repository, issues, docs and every link in them use HTTPS (or SSH for Git). Plain `http://` appears only for a stack's address on a VPN or loopback, which the app is told about by its user. |
| OSPS-BR-03.02 | Distribution channels authenticated | The app is distributed as source from GitHub over HTTPS or SSH and built with xtool; Apple signs and distributes builds through its own channels. |
| OSPS-BR-07.01 | No unencrypted secrets in Git | No secret is part of the app (each user signs in to their own stack); `.gitignore` keeps `.p8`, `.p12` and provisioning profiles out; the pre-commit hook (`make hooks`) refuses environment files and lines that look like keys or tokens; CI scans the whole history with gitleaks (pinned, checksum verified); GitHub secret scanning with push protection. |
| OSPS-DO-01.01 | User guides for the basic functionality | [How-to guides](../how-to/): install with xtool, sign in, notifications, answering from the phone, the terminal, teams and channels, troubleshooting. |
| OSPS-DO-02.01 | A guide for reporting defects | [CONTRIBUTING.md](../../CONTRIBUTING.md) "Reporting a bug" and the bug report form in `.github/ISSUE_TEMPLATE/`. |
| OSPS-GV-02.01 | Public discussion of changes and usage problems | [GitHub issues](https://github.com/dateo/marathon-ios/issues), named in CONTRIBUTING.md. |
| OSPS-GV-03.01 | The contribution process is documented | [CONTRIBUTING.md](../../CONTRIBUTING.md) "Making a change". |
| OSPS-LE-02.01 | Source licence meets the OSI or FSF definition | Apache-2.0, approved by both. |
| OSPS-LE-02.02 | Released assets under such a licence | Releases are tags of this repository: the same source under the same licence. |
| OSPS-LE-03.01 | Licence in the repository's LICENSE file | [LICENSE](../../LICENSE) and [NOTICE](../../NOTICE) at the repository root; third-party parts in [THIRD-PARTY-NOTICES.md](../../THIRD-PARTY-NOTICES.md). |
| OSPS-LE-03.02 | Licence included with released assets | Every tag and source archive contains LICENSE, NOTICE (from the Apache-2.0 relicence on) and THIRD-PARTY-NOTICES.md at its root; the app bundles all three and shows them under More › Settings › Licences, so App Store builds carry them too. |
| OSPS-QA-01.01 | Repository publicly readable at a static URL | https://github.com/dateo/marathon-ios. |
| OSPS-QA-01.02 | Public record of all changes, who made them and when | The Git history; the ruleset forbids force pushes, so `main` is never rewritten. |
| OSPS-QA-02.01 | List of direct dependencies | `Package.swift` (SwiftTerm, the only package dependency) with `Package.resolved` pinning its exact revision; the bundled fonts and icon data are listed in THIRD-PARTY-NOTICES.md; the scripts use the Python standard library only. |
| OSPS-QA-04.01 | List of the project's codebases | README "Codebases" and `security-insights.yml`: this repository and [marathon](https://github.com/dateo/marathon), the stack it connects to. |
| OSPS-QA-05.01 | No generated executable artifacts in Git | Build output (`.build/`, `xtool/`, `.ipa`) is ignored; CI fails if it is committed. The generated Swift sources (`Sources/Marathon/Brand/LucideIcons.swift`, `MarathonMark.swift`) are readable source, produced by `Scripts/generate_assets.py`. |
| OSPS-QA-05.02 | No unreviewable binary artifacts in Git | No compiled binaries or libraries; CI rejects executables. One compiled file is kept on purpose: the App Store icon catalog `Release/app-icon-catalog/Assets.car`, which the Linux release needs and only Xcode's `actool` can make. It is reproducible and checked: `Scripts/build_icon_catalog.sh` builds it, `source.sha256`, `catalog.sha256` and `build-info.txt` record its input, its files and the Xcode used, and CI and the release script verify them ([Why is the icon catalog in Git?](release.md#why-is-the-icon-catalog-in-git)). The other binary files are the app icon (`Resources/AppIcon.png`, rendered by `Scripts/render_app_icon.sh`) and the IBM Plex fonts (SIL OFL 1.1), which the control does not cover. |
| OSPS-VM-02.01 | Security contacts in the documentation | [SECURITY.md](../../SECURITY.md): private reports through GitHub's "Report a vulnerability", or by e-mail to <info+security@dateo.io>; `security-insights.yml` names the same contact. |

# Which settings does GitHub need?

Run `GITHUB_TOKEN=… Scripts/github-settings.sh` with a token that may administer the repository
(classic: `repo` and `admin:org` read). It:

1. sets the About section from `.github/about.json` (description, homepage, topics), makes sure
   issues are on, and deletes a pull request's branch once it is merged;
2. creates or updates the ruleset `main` from `.github/rulesets/main.json` (pull requests only,
   CI checks `test` and `ios` required, no deletion, no force push);
3. turns on private vulnerability reporting, which SECURITY.md points to;
4. turns on secret scanning with push protection;
5. prints the organisation's two-factor requirement and default repository permission.

The ruleset requires no approving review, so a single maintainer can merge after CI passes; raise
`required_approving_review_count` when the project has more maintainers. The OSPS Baseline scanner
counts the default branch as protected only with at least one required approval, so it reports
OSPS-AC-03.01 until then, although every direct push is refused.

# How do I check it?

1. The last CI run on `main` passed (`test` and `ios`).
2. `GITHUB_TOKEN=… Scripts/github-settings.sh` says "done", "created", "updated" or "enabled" at
   every step, and the organisation shows two-factor authentication required and a default
   permission of read or none.
3. Settings › General › Social preview: upload marathon's
   `docs/images/brand/marathon-social-preview.png` (GitHub has no API for it).
4. Signed out, the repository page shows the About description and topics, **Security › Report a
   vulnerability** is offered and **Issues › New issue** offers the bug report form.
5. A direct push to `main` is refused.

# What did the last check show?

On 2026-12-03 the settings that the files cannot show were read from the GitHub API
(`gh api`):

- private vulnerability reporting is enabled
  (`repos/dateo/marathon-ios/private-vulnerability-reporting`);
- secret scanning and push protection are enabled (`security_and_analysis` of the repository);
- ruleset `main` (ID 28389705) is active on `~DEFAULT_BRANCH` with no bypass actors
  (OSPS-AC-03.01, OSPS-AC-03.02);
- the dateo organisation requires two-factor authentication (OSPS-AC-01.01) and its default
  repository permission is `read` (OSPS-AC-02.01).

# What keeps it true?

- CI runs on every pull request: the commit message check, the secret scan, the check for build
  output and executables, the scripts and the iOS build fail it.
- New dependencies are pinned in `Package.swift` and `Package.resolved` and listed in
  THIRD-PARTY-NOTICES.md ([conventions](conventions.md)).
- When the Baseline publishes a new version, compare this table with its Level 1 list.

# Citations

- OpenSSF Open Source Project Security Baseline, version 2026.08.28: https://baseline.openssf.org/versions/2026-08-28.html
