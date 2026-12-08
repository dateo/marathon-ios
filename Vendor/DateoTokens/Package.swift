// swift-tools-version: 5.9
// DateoTokens: the dateo Design System tokens for SwiftUI and UIKit, generated from the guide's
// tokens.json by scripts/build.mjs (Sources/DateoTokens/Tokens.swift), with IBM Plex.
import PackageDescription

let package = Package(
    name: "DateoTokens",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "DateoTokens", targets: ["DateoTokens"]),
    ],
    targets: [
        .target(
            name: "DateoTokens",
            path: "Sources/DateoTokens",
            resources: [.copy("Resources/Fonts")]
        ),
    ]
)
