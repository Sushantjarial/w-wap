// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WWap",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "WWap", targets: ["WWap"]),
    ],
    targets: [
        // Pure logic: styles, rendering, lyrics parsing and fetching.
        .target(name: "WWapCore"),
        // The menu bar app: UI, wallpaper setting, now-playing, live overlay.
        .executableTarget(name: "WWap", dependencies: ["WWapCore"]),
        .testTarget(name: "WWapCoreTests", dependencies: ["WWapCore"]),
    ]
)
