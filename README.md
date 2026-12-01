# Sleepwalker

Menu bar app for macOS that keeps a MacBook awake as a server, without root. For each lid position you choose
"No / On charger / Always". It ships with a diagnostic CLI (`sleepwalker`).

Distributed as source only: build it yourself from this repository. There is no App Store or notarized build.
**License:** [MIT](LICENSE).

Requirements: macOS 26+ (Liquid Glass) and Command Line Tools with Swift 6 (tested with Swift 6.4.2 on macOS 27.2.1).
No external dependencies. The Command Line Tools ship no `SwiftUIMacros` plugin, so do not use `@State`; view state
lives in `ObservableObject`s.

## Build and test

```sh
swift build -c release            # .build/release/{sleepwalker,SleepwalkerApp,clamshell-probe}
swift test -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
```

The `-plugin-path` flag avoids an intermittent Command Line Tools failure ("plugin for module 'TestingMacros' not
found") in incremental builds. The app target is named `SleepwalkerApp` so its product does not collide with the
`sleepwalker` CLI on a case-insensitive file system.

There is no packaging script yet; `Packaging/Info.plist` is the `Info.plist` for the app bundle.

## Documentation

- [Usage](docs/usage.md): the app and the CLI.
- [Specification](docs/specification.md): goal, interface, power policy, safety and acceptance criteria.
- [Technical notes](docs/technical-notes.md): macOS mechanisms, observed behavior and known limits.
- [Manual test matrix](docs/manual-test-matrix.md): tests that need a physical lid or charger, and their risks.
