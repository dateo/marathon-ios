# Developer guide

Building, changing and designing the app's own code.

* [Developer guide](developer-guide.md) - How the app is put together: the layout of Sources/Marathon, AppModel, the broker client, how an A2UI surface is rendered, polling, notifications, and how to try a change.
* [Repository layout](repository-layout.md) - What lives where in the repository: the Swift package, the xtool files, the sources by folder, the scripts and the docs.
* [Conventions](conventions.md) - The rules the app's code and docs follow: the dateo Design System through Theme tokens, IBM Plex and Lucide, no SF Symbols, wording and state words, security rules, commit messages and the documentation format.
* [Design](design.md) - How the app applies the dateo Design System: the marathon mark and its files, sizes and colours, tokens, type, the LoginPage, the ConversationThread, the tab order and the components.
* [How do I release the app?](release.md) - Tag a release, build the App Store version on Linux with xtool, sign it with rcodesign, upload it through the App Store Connect API, and what TestFlight and App Review need.
* [App Store listing](app-store-listing.md) - Every field App Store Connect asks for before review, filled in and ready to paste: name, subtitle, description, keywords, URLs, category, age rating, App Privacy, export compliance and the App Review notes.
* [OpenSSF Baseline Level 1](openssf-baseline.md) - How the app meets each Level 1 control of the OpenSSF Security Baseline: the ruleset, CI, secret scanning, documentation, licence and security contact, and the GitHub settings Scripts/github-settings.sh applies.
* [Assets](assets.md) - How the marathon mark, the Lucide icons and the app icon are generated from marathon's brand masters and lucide-react with generate_assets.py and render_app_icon.sh.
