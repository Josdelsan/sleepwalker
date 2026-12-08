<div align="center">

<img src="assets/icon-rounded.png" alt="Sleepwalker icon" width="128">

# Sleepwalker

**Your MacBook looks asleep. It keeps working.**

![macOS 26+](https://img.shields.io/badge/macOS-26%2B-3c3c3c)
![Swift 6](https://img.shields.io/badge/Swift-6-3c3c3c)
![No root](https://img.shields.io/badge/Root-not%20required-3c3c3c)
[![License: MIT](https://img.shields.io/badge/License-MIT-3c3c3c)](LICENSE)

</div>

Sleepwalker is a menu bar app that keeps a MacBook awake so it can work as a server, even with the lid closed.
Processes keep running and the network stays up, while the display is still free to turn off and the session to lock.
It needs no administrator rights and installs no privileged helper.

## Screenshots

The panel says what the Mac will do now and when you close the lid.

<table>
  <tr>
    <th width="25%">Off</th>
    <th width="25%">Server mode on charger</th>
    <th width="25%">Server mode on battery</th>
    <th width="25%">Always awake</th>
  </tr>
  <tr>
    <td width="25%"><img src="assets/screenshots/off.jpg" alt="Both levels at No: the Mac sleeps as usual" width="100%"></td>
    <td width="25%"><img src="assets/screenshots/charger.jpg" alt="On charger: stays awake with the lid open and closed" width="100%"></td>
    <td width="25%"><img src="assets/screenshots/battery.jpg" alt="On battery: stays awake open, sleeps on close" width="100%"></td>
    <td width="25%"><img src="assets/screenshots/always.jpg" alt="Always awake on battery, with a heat and drain warning" width="100%"></td>
  </tr>
</table>

"Server mode" here means lid closed "On charger" and lid open "Always".

<details>
<summary>Diagnostics window</summary>
<br>
<img src="assets/screenshots/diagnostics.png" alt="Diagnostics window with sensors, policy and service state" width="520">
</details>

## Features

- **One setting per lid position.** Choose when to stay awake with the lid closed and with the lid open.
- **Follows the charger.** The decision is re-evaluated when you plug in, unplug, open or close the Mac.
- **Honest status.** The panel says what happens now and what will happen when you close the lid.
- **Diagnostics.** Sensor readings, applied policy and a count of lid closes that were not prevented.
- **Open at login**, and a diagnostic command line tool.
- **Updates from the menu.** It checks GitHub once a day and installs a new version only when you ask.
- **One dependency.** Plain Swift, SwiftUI and IOKit, plus [Sparkle](https://sparkle-project.org) for updates.

| Level | On charger | On battery |
| --- | --- | --- |
| No | Sleeps as usual | Sleeps as usual |
| On charger | Stays awake | Sleeps as usual |
| Always | Stays awake | Stays awake |

Both settings start at "No", so nothing changes until you choose. The lid open level is never lower than the lid
closed one.

## Installation

Sleepwalker needs a Mac with Apple Silicon and macOS 26 or later.

1. Download the DMG from the [latest release](https://github.com/Josdelsan/sleepwalker/releases/latest).
2. Open it and drag Sleepwalker into Applications.
3. Open Sleepwalker. macOS blocks it the first time, because the app is not notarized by Apple.
4. Go to **System Settings > Privacy & Security** and click **Open Anyway**.

Sleepwalker appears in the menu bar. When a new version is out, the menu bar icon gets a dot and the panel's **⋯** menu
offers the update; no window opens on its own. Version 0.1.0
has no updater, so replace it by hand once.

To uninstall it, turn off "Open at login", quit and delete the app.

### Build from source

You need the Command Line Tools with Swift 6 (tested with Swift 6.4.2 on macOS 27.2.1).

```sh
git clone https://github.com/Josdelsan/sleepwalker.git
cd sleepwalker
./scripts/package.sh      # creates dist/Sleepwalker.app and the DMG
open dist/Sleepwalker.app
```

## Before you rely on it

> [!WARNING]
> A closed MacBook that stays awake drains its battery and gets hot. Keep it ventilated and never carry it awake in
> a bag.

- Keeping the Mac awake with the lid closed uses an **undocumented macOS request**, which a system update could
  change or remove.
- Behavior with the lid closed **on battery is not verified**.
- Lid-close sleep has been observed on charger during real use, with an unknown cause. The app re-sends its request
  periodically and counts failures in Diagnostics.
- If the app crashes, the lid request stays active. Reopen the app to revert it, or run
  `.build/release/clamshell-probe --hold 0`.

Details are in the [technical notes](docs/technical-notes.md).

## Command line

The command line tool is not part of the DMG: build it with `swift build -c release`.

```sh
.build/release/sleepwalker status     # lid, power source and decision as one JSON line
.build/release/sleepwalker observe    # log changes without touching power settings
```

See [usage](docs/usage.md) for every command, including `apply`, which requires root.

## Development

```sh
swift build
swift test -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
```

- The `-plugin-path` flag avoids an intermittent Command Line Tools failure ("plugin for module 'TestingMacros' not
  found") in incremental builds.
- The Command Line Tools ship no `SwiftUIMacros` plugin, so do not use `@State`; view state lives in
  `ObservableObject`s.
- The app target is named `SleepwalkerApp` so its product does not collide with the `sleepwalker` CLI on a
  case-insensitive file system.

Every push and pull request to `main` is tested and packaged. A push also publishes a release when
`CFBundleShortVersionString` in `Packaging/Info.plist` has no release yet.

The release carries the DMG and `appcast.xml`, signed with the `SPARKLE_PRIVATE_KEY` repository secret. Its public half
is `SUPublicEDKey` in `Info.plist`. Keep a copy of the private key: without it, installed apps cannot be updated.

## Documentation

- [Usage](docs/usage.md): the app and the CLI.
- [Specification](docs/specification.md): goal, interface, power policy, safety and acceptance criteria.
- [Technical notes](docs/technical-notes.md): macOS mechanisms, observed behavior and known limits.
- [Manual test matrix](docs/manual-test-matrix.md): tests that need a physical lid or charger, and their risks.

## Contributing

Contributions are welcome. Open an issue to report a bug or suggest a feature, or fork the repository and submit a
pull request.

## License

Sleepwalker is released under the [MIT License](LICENSE).
