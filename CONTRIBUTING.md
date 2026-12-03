# Contributing to marathon for iOS

Thanks for helping. This page says where to ask, how to report a bug and how a change gets into
the app.

## Where to ask and discuss

Questions, ideas and problems with using the app go into
[GitHub issues](https://github.com/dateo/marathon-ios/issues). Everything there is public,
including the discussion of proposed changes before anyone writes code. For a larger change, open
an issue first so we can agree on the approach. Problems with the stack itself (the broker, the
web UI, stackctl) belong in [marathon's issues](https://github.com/dateo/marathon/issues).

Security problems are the exception: report them privately, as [SECURITY.md](SECURITY.md) says.

## Reporting a bug

Open an issue and tell us:

- what you did, what you expected and what happened instead;
- the app version (**More › Settings › Version**), the iPhone model and the iOS version;
- the commit of marathon the stack runs (`git rev-parse --short HEAD` in its checkout);
- how the app signs in (SSO or the inbox token) and, for notifications, what **More › Settings ›
  Notifications** shows;
- the broker's log lines if they help (`docker compose logs session-broker`). Remove tokens, host
  names and anything private before you paste them.

We read new issues, label them, ask for what is missing and say whether we plan a fix. Fixes land
on `main`; the issue is closed with a link to the change.

## Making a change

1. Fork the repository and create a branch from `main`.
2. Install the commit hooks once: `make hooks`. They reject tooling attribution in commit
   messages and added lines, environment files, and lines that look like keys or tokens.
3. Make the change. Follow the [conventions](docs/developer/conventions.md) and, for the
   interface, [Design](docs/developer/design.md). The
   [developer guide](docs/developer/developer-guide.md) explains the parts of the app.
4. Build it and try it on a phone, against a test broker rather than your real stack:

   ```bash
   xtool dev build    # compile
   xtool dev          # build, sign and install on the connected iPhone
   ```

5. Update the docs in `docs/` when behaviour changes, and add a line to `docs/log.md`.
6. Open a pull request against `main`. Describe what changes for the user and how you tested it.

`main` is protected: every change arrives through a pull request, and CI must pass (the commit
message check, the secret scan, no build output in Git, the scripts, and the iOS build) before a
maintainer merges it. See [OpenSSF Baseline Level 1](docs/developer/openssf-baseline.md).

Commit messages describe the change in plain words (`fix: …`, `feat: …`, `docs: …`), with no
tooling attribution or trailers; we keep the history readable and do not rewrite `main`.

## Dependencies

The app depends on as little as possible: SwiftUI and Apple's frameworks, plus
[SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) for the terminal. Pin every new Swift
package to an exact version that has been released for at least two weeks, add it to
[THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) and run `make licences` (the app shows the
notices under Settings › Licences), and don't commit build output (`.build/`,
`xtool/`, `*.ipa`).

## Licence

marathon for iOS is licensed under the [Apache License 2.0](LICENSE) (Apache-2.0). Inbound =
outbound: by contributing you agree that your contribution is licensed under the same terms, as
section 5 of the licence describes.
