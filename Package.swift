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
    targets: [
        .target(
            name: "Marathon",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
