// swift-tools-version:5.9
// Engine, rules, rival, storage and text catalogue, built on macOS for fast tests.
// The app itself is built from iPetanque.xcodeproj.
import PackageDescription

let package = Package(
    name: "PetanqueCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "PetanqueCore", targets: ["PetanqueCore"]),
    ],
    targets: [
        .target(
            name: "PetanqueCore",
            path: "iPetanque",
            exclude: ["App.swift", "Assets.xcassets", "Audio", "Design", "Info.plist", "Match", "PrivacyInfo.xcprivacy", "Resources", "Screens"],
            sources: ["Engine", "Storage", "Localization"]
        ),
        .testTarget(
            name: "PetanqueCoreTests",
            dependencies: ["PetanqueCore"],
            path: "iPetanqueTests"
        ),
    ]
)
