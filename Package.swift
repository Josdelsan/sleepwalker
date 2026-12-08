// swift-tools-version:6.0
import PackageDescription

// The app target is `SleepwalkerApp` (not `Sleepwalker`): on a case-insensitive file system its product
// would collide with the `sleepwalker` CLI in .build/release. When packaged, the executable is named
// Sleepwalker (Sleepwalker.app/Contents/MacOS/Sleepwalker).
let package = Package(
    name: "Sleepwalker",
    platforms: [.macOS("26.0")],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
    ],
    targets: [
        .target(name: "SleepwalkerCore"),
        .target(
            name: "SleepwalkerSystem",
            dependencies: ["SleepwalkerCore"],
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        .executableTarget(
            name: "sleepwalker",
            dependencies: ["SleepwalkerCore", "SleepwalkerSystem"],
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        .executableTarget(name: "clamshell-probe", linkerSettings: [.linkedFramework("IOKit")]),
        .executableTarget(
            name: "SleepwalkerApp",
            dependencies: ["SleepwalkerCore", "SleepwalkerSystem", .product(name: "Sparkle", package: "Sparkle")],
            // scripts/package.sh puts Sparkle.framework in Contents/Frameworks.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(name: "SleepwalkerCoreTests", dependencies: ["SleepwalkerCore"]),
    ],
    swiftLanguageModes: [.v5]
)
