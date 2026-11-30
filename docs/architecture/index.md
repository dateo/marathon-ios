# Architecture

How the app is built and talks to the stack: API, sign-in, notifications and security.

* [Architecture overview](overview.md) - The app's parts and how it reaches the stack: the broker's UI API with a Bearer token or SSO session, the long-polled inbox, polling per page, Apple's push service, and the host worker for containers, sessions and the terminal.
* [Sign-in](sign-in.md) - How the app finds a stack and signs in: GET /api/node, single sign-on after RFC 8252 with a PKCE verifier and the broker's one-time code, the inbox token from stackctl's link, and what happens when the session ends.
* [Notifications](notifications.md) - How a new inbox request becomes a notification on the phone: device registration, the APNs environment, categories and actions, answers from the lock screen, badge and clean-up.
* [Security model](security.md) - What the app keeps and how: the keychain item readable after first unlock on this device only, Bearer headers and no cookies, plain HTTP over a VPN and the transport exception, notification actions behind device authentication, and nothing secret in logs.
