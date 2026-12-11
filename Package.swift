// swift-tools-version: 6.0
// Built and installed with xtool (https://github.com/xtool-org/xtool): `xtool dev`.
import PackageDescription

let package = Package(
    name: "Marathon",
    platforms: [.iOS(.v17)],
    products: [
        // xtool packages this library product as the app.
        .library(name: "Marathon", targets: ["Marathon"]),
    ],
    dependencies: [
        // The terminal emulator for the agents' tmux (MIT). Pinned to 1.2.5: later
        // releases choose their sources with `#if os(Linux)` in the manifest, which
        // drops the iOS view when xtool builds on Linux.
        .package(url: "https://github.com/migueldeicaza/SwiftTerm", exact: "1.2.5"),
        // The dateo Design System tokens and IBM Plex (generated from the guide's tokens.json).
        .package(path: "Vendor/DateoTokens"), // dateo/ui v0.1.2, Vendor/update-dateo-tokens.sh
    ],
    targets: [
        .target(
            name: "Marathon",
            dependencies: [
                .product(name: "SwiftTerm", package: "SwiftTerm"),
                .product(name: "DateoTokens", package: "DateoTokens"),
            ],
            // Copies of LICENSE, NOTICE and THIRD-PARTY-NOTICES.md for Settings › Licences.
            // IBM Plex (SIL OFL 1.1) comes with the DateoTokens package. Mermaid (MIT),
            // the web UI's version, draws ```mermaid fences (MermaidBlock).
            resources: [.copy("Resources/Licences"), .copy("Resources/Mermaid")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
