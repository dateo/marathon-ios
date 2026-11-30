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
        // The terminal emulator for the agents' tmux (MIT). Needs Swift 6.2 or newer.
        .package(url: "https://github.com/migueldeicaza/SwiftTerm", exact: "1.99.3"),
    ],
    targets: [
        .target(
            name: "Marathon",
            dependencies: [.product(name: "SwiftTerm", package: "SwiftTerm")],
            // IBM Plex Sans and Mono (SIL OFL 1.1), the dateo Design System's typefaces.
            resources: [.copy("Resources/Fonts")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
