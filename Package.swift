// swift-tools-version:6.0
import PackageDescription

// The app target is `SleepwalkerApp` (not `Sleepwalker`): on a case-insensitive file system its product
// would collide with the `sleepwalker` CLI in .build/release. When packaged, the executable is named
// Sleepwalker (Sleepwalker.app/Contents/MacOS/Sleepwalker).
let package = Package(
    name: "Sleepwalker",
    platforms: [.macOS("26.0")],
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
        .executableTarget(name: "SleepwalkerApp", dependencies: ["SleepwalkerCore", "SleepwalkerSystem"]),
        .testTarget(name: "SleepwalkerCoreTests", dependencies: ["SleepwalkerCore"]),
    ],
    swiftLanguageModes: [.v5]
)
