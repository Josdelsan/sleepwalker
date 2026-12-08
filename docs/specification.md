# Sleepwalker — functional specification

## 1. Goal

Sleepwalker keeps a MacBook working as a server: CPU and processes running, network connectivity up, and able to receive and answer messages from services such as Hermes and Paseo while the lid is open, or closed on external power. A network interface that merely appears connected, or occasional wakes, is not enough: services keep accepting connections during the active states. By default the Mac sleeps normally when it is closed and running on battery; the user may choose another level (§3).

The display state is independent and does not affect server mode: the display may turn off completely and the session may lock without interrupting processes or the network. Sleepwalker neither prevents display sleep nor changes its timer.

"On charger, sleep is kept" means **kept awake, without sleeping**. The policy affects the whole system, not only Hermes and Paseo.

## 2. Interface

A native macOS app in Swift/SwiftUI, reachable from the menu bar, with a Liquid Glass look consistent with the system. It uses native components and materials rather than imitating glass with arbitrary transparency, and respects light/dark mode, reduced transparency, contrast and accessibility.

The panel is compact. Top to bottom:

1. **Status**: an icon for the power source (charger / battery / unknown), a headline saying whether the Mac stays awake now, and one line with the power source and what closing the lid does. The lid is assumed open while the panel is visible. If the controller fails or a sensor is unknown, the error is shown instead.
2. **Lid closed**: No / Charger (on charger) / Always.
3. **Lid open**: No / Charger / Always. Never lower than the lid-closed level: raising one or lowering the other adjusts the other automatically.

A "More" menu next to the status holds the rarely used actions: **Open at Login** (registers/unregisters the app's automatic launch, without changing the levels or granting administrative rights), diagnostics, check for updates and quit. A pending update adds a dot to the menu button and becomes its first entry.

There is no master switch: both levels at "No" mean disabled and remove all of the app's inhibitions.

Diagnostics (secondary window): lid, power source, effective state (disabled / active, lid open / active, lid closed / sleep allowed / error), service state (operational / error), reason for the applied policy, last change, last re-send of the lid request, and the count of lid closes that were not prevented.

Quit removes the app's inhibitions; closing the panel only hides the interface.

The display may turn off and the session may lock in every active state. The app never requires the display to stay on or the session to stay unlocked.

## 3. Power policy

Each lid position has a level:

| Level | On external power | On battery |
| --- | --- | --- |
| No | Normal macOS sleep | Normal macOS sleep |
| On charger | Prevent sleep | Normal macOS sleep |
| Always | Prevent sleep | Prevent sleep |

With the lid open, idle sleep is prevented; display and lock behave normally. With the lid closed, lid-close sleep is prevented and processes keep running. If the lid-closed level does not keep the Mac awake on the current power source, macOS sleeps on close.

With both levels at "No", the app imposes no policy of its own, regardless of lid and power. On first run both levels are "No".

The "server mode" preset used by the CLI equals lid open "Always" and lid closed "On charger".

"External" means external power as detected by macOS, including power from a dock or display. It does not mean "battery charging": it also works at 100 % or with optimized charging.

"Never sleep" means preventing automatic sleep during normal operation. It does not guarantee availability against shutdown, restart, critically low battery, thermal protection or system intervention. Whether the mechanism also blocks manual sleep is unverified.

Warnings: with lid open "Always" the panel warns about battery drain; with lid closed "Always" it warns about drain and heat and about not carrying the Mac closed in a bag.

## 4. States

```mermaid
flowchart TD
    OFF["Server mode OFF\nNormal macOS control"]
    CHECK{"Server mode ON\nEvaluate lid and power"}
    OPEN["Lid open\nAWAKE\nOn charger or battery"]
    CLOSED_AC["Lid closed + charger\nAWAKE"]
    CLOSED_BAT["Lid closed + battery\nSLEEP ALLOWED"]
    OFF -->|Enable| CHECK
    CHECK -->|Lid open| OPEN
    CHECK -->|Closed on external power| CLOSED_AC
    CHECK -->|Closed on battery| CLOSED_BAT
    OPEN -->|Close on charger| CLOSED_AC
    OPEN -->|Close without charger| CLOSED_BAT
    CLOSED_AC -->|Open lid| OPEN
    CLOSED_AC -->|Disconnect power| CLOSED_BAT
    CLOSED_BAT -->|Open and wake| OPEN
    CLOSED_BAT -.->|Connect: only if macOS wakes and delivers the event| CLOSED_AC
    OPEN -->|Disable| OFF
    CLOSED_AC -->|Disable| OFF
    CLOSED_BAT -->|Disable when running again| OFF
```

The diagram describes the "server mode" preset (open "Always", closed "On charger"). General rule: `keep_awake = level(lid).keeps(power)`, with `level(open) ≥ level(closed)`.

The decision is re-evaluated when the lid, power source or levels change, and when the controller starts and on wake. Events that arrive together are coalesced and the decision is made from a current coherent reading, not from stale events.

## 5. Plugging in while asleep with the lid closed

Best-effort: if macOS wakes when power is connected and lets the app run, it switches to closed-on-charger.

The app does not wake a system that is already asleep and does not use periodic wakes to simulate it.

The supported alternative is to open the lid, connect the charger and close it.

## 6. Startup and persistence

- First run: both levels at "No" and open at login off. The app needs no authorization.
- The levels and open at login are remembered independently.
- With open at login on, the app starts at login, restores the levels and re-evaluates the sensors; it does not replay the last power command.
- With open at login off, the app does not start by itself after boot.
- Operation before the first login and during FileVault unlock is out of scope.

## 7. Architecture

- Native SwiftUI interface; the policy, the controller and the sensors live in separate, testable modules (`SleepwalkerCore`, `SleepwalkerSystem`).
- Lid and power are observed through IOKit notifications. A slow periodic reconciliation (60 s) is only a fallback; there are no shell loops or fast polling.
- The app runs without root and has no privileged helper. With the lid closed it uses the undocumented `kPMSetClamshellSleepState` selector of `IOPMrootDomain`, which a non-root process may call, plus a `PreventSystemSleep` assertion, which macOS honors only on external power; with the lid open it uses a `PreventUserIdleSystemSleep` assertion. See [technical-notes.md](technical-notes.md).
- The diagnostic CLI offers a root alternative based on `pmset disablesleep`, which is global and undocumented (see [usage.md](usage.md)).
- Updates use Sparkle with an EdDSA-signed appcast attached to the latest GitHub release. The app checks daily and installs only on the user's request, because the relaunch removes the inhibitions for a moment.
- Sleepwalker never changes `sleep`, `hibernatemode`, thermal settings or battery protections.
- Removing the lid request with the lid closed makes macOS sleep on its own; no explicit sleep request is needed for this mechanism. The CLI's `pmset` mechanism has an optional `--sleepnow-on-closed-battery`.

## 8. Safety and restoration

- With an unknown effective state or a controller error, the interface never shows "protected".
- On loss of sensors or communication, the app removes its own inhibitions when possible and shows the failure.
- Before enabling the lid request the app writes an ownership marker. Since the request outlives the process, the next start reverts it if the marker is still there (recovery after a crash or `kill -9`).
- The CLI records whether a global `SleepDisabled` already existed before it started. If so (no marker), it reports a conflict and touches nothing; it does not overwrite it or attribute it to the app.
- Disabling, quitting and uninstalling remove only the changes that belong to the app, never other parties' settings.
- Policy application is idempotent. The app logs locally without credentials, with minimal permissions on files.
- The lid request is re-sent on every system event and every 60 s, because macOS may reset it. On wake the app audits for a `Clamshell Sleep` that should have been prevented and counts it as a failure.
- Limits: a crash leaves the lid request active until the app is reopened (there is no boot-time daemon), and another app using the same selector is not detected.
- The machine must stay ventilated and must not be carried closed and awake inside a bag.

## 9. Acceptance criteria

1. With both levels at "No" the app imposes no inhibitions of its own; changing levels updates both the shown state and the verified real state.
2. Lid open: no automatic sleep, both on charger and on battery; display and lock keep working.
3. Close on charger: Hermes replies and Paseo keeps running with the lid closed; check power logs as well as testing messages.
4. Close without charger: the system sleeps; observing that a message is slow to arrive is not enough.
5. Unplug with the lid closed: the inhibition is removed and the Mac really sleeps.
6. Plug in with the lid closed and the system already asleep: documented whether it works; not blocking if it requires opening the lid.
7. Open the lid after sleep: the correct policy for the current power source is recovered.
8. Charger connected with the battery at 100 %: stays in active mode.
9. Disconnect power with the lid open: stays awake, as the policy requires.
10. Open at login on/off and level persistence work independently.
11. Disabling, quitting and uninstalling leave no persistent inhibitions of the app's own. Restart, sensor loss, interface crash and controller crash are tested, and any recovery limitation is identified explicitly.
12. The interface shows the confirmed effective state, not only the requested preference.
13. Lid closed "Always" on battery: stays awake and the interface shows the heat and drain warning.

## 10. Out of scope

App Store publication, notarization, remote control, per-app policies, schedules and unattended installation of updates.
