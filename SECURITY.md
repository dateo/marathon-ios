# Security policy

marathon for iOS holds the key to a marathon stack: the stack's inbox token or an SSO session,
with which anyone can approve commands in the agents, write into their sessions and open their
terminal. A bug here can hand someone that access.

## Reporting a vulnerability

Please don't open a public issue. Report it privately through GitHub instead, under
**Security › Report a vulnerability** on this repository. Tell us which commit or version is
affected, how to reproduce the problem and what you think an attacker could do with it.

If you cannot use GitHub, e-mail <info+security@dateo.io> instead.

We'll confirm we got the report and tell you how the fix is going. If you want credit in the
advisory, you'll get it.

## Scope

Reports about the code in this repository are in scope: the app, how it keeps the token and the
session, its sign-in, its notification actions, and the scripts.

Bugs in the stack (the session-broker, its web UI, stackctl and the host worker) belong with
[marathon](https://github.com/dateo/marathon/security). Bugs in xtool, SwiftTerm or iOS belong
with their own projects. Problems that only occur when the stack is published beyond loopback or
a VPN without an access list (`BROKER_ALLOW`) are out of scope too;
[Security model](docs/architecture/security.md) explains why.

## Supported versions

The latest release (1.0.x) and the `main` branch receive fixes. Update the app to the latest
version before reporting.
