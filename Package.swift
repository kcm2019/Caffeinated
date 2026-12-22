// swift-tools-version: 5.9
//
// Fallback build route if the Xcode project misbehaves:
//
//     swift build            # debug build of the Caffeinated executable
//     swift build -c release
//     swift test             # unit tests
//
// Caveats vs. the Xcode project:
//   * `swift build` produces a bare executable, not a Caffeinated.app
//     bundle: no Info.plist (so no LSUIElement — it will show a Dock
//     icon, and the caffeinated:// URL scheme is not registered),
//     no bundle ID (Launch at Login and notifications need the bundle).
//   * For real use, build the .app with Xcode / ./build.sh.

import PackageDescription

let package = Package(
    name: "Caffeinated",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .executableTarget(
            name: "Caffeinated",
            path: "Caffeinated",
            exclude: [
                "Info.plist",
                "Caffeinated.entitlements",
            ]
        ),
        .testTarget(
            name: "CaffeinatedTests",
            dependencies: ["Caffeinated"],
            path: "Tests/CaffeinatedTests"
        ),
    ]
)
