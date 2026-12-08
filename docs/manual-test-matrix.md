# Manual test matrix and risks

Sections M1–M14 cover the `apply` CLI with `pmset disablesleep` (root); T0–T7 cover the Sleepwalker app.

Tests that need the user (physical lid/charger) and/or root. **They have not been run.** Run them from the repository
root after `swift build -c release`. Expected baseline before and after: `SleepDisabled = No`,
AC `sleep 0`/`displaysleep 10`, battery `sleep 1`/`displaysleep 2`.

## Helper commands

```sh
B=$PWD/.build/release/sleepwalker
sudo $B apply --log $PWD/.sleepwalker/apply.jsonl --state-dir $PWD/.sleepwalker   # terminal 1 (root)
$B observe --enabled --log $PWD/.sleepwalker/observe.jsonl                  # terminal 2 (no root)
ioreg -r -k AppleClamshellState -d 1 | grep -E '"SleepDisabled"|"AppleClamshellState"'
pmset -g assertions | grep -i sleepwalker
pmset -g log | grep -E " Sleep | Wake |DarkWake" | tail -20
sudo pmset disablesleep 0        # manual recovery if something is left behind
```

For Hermes/Paseo, check from another machine (ping/ssh/real message) as well as the logs.

## Matrix

| ID | Steps | Expected | Spec criterion |
| --- | --- | --- | --- |
| M1 | Without `apply`: open/close lid, plug/unplug with `observe` running | `clamshell_state_change`/`power_source_changed` and `state_change` events within 1 s; baseline unchanged | 1, source validation |
| M2 | `apply` with lid open + AC | `SleepDisabled = Yes`, `controller_start outcome=ready` | 1, 2 |
| M3 | M2, then unplug with lid open; wait >2 min without touching | `SleepDisabled = No`, `sleepwalker` assertion present, display turns off, system does not sleep | 2, 9 |
| M4 | M3, then close the lid (battery) | System sleeps: `pmset -g log` shows a clamshell `Sleep` | 4 |
| M5 | Lid open + AC, close the lid | Stays awake with the lid closed; Hermes replies; Paseo keeps running | 3 |
| M6 | M5, then unplug with lid closed | `disablesleep 0`; **check whether it sleeps on its own**. If not, repeat with `--sleepnow-on-closed-battery` | 5, §7 |
| M7 | Asleep with lid closed (M4), plug in | Document whether it wakes and applies `active_lid_closed`; not blocking | 6 |
| M8 | Open the lid after sleep | `system_has_powered_on` and policy for the current power source | 7 |
| M9 | AC at 100 % / optimized charging | `power = external`, active | 8 |
| M10 | During M5: Ctrl-C, then repeat with `kill -TERM` | `stop ... cleanup=["disablesleep=0"]`, `SleepDisabled = No` | 11 |
| M11 | During M5: `sudo kill -9 <pid>` | `SleepDisabled` **stays Yes**; relaunching `apply` → `outcome=recovered_stale`, then `No` | 11 |
| M12 | `sudo pmset disablesleep 1` before `apply`; afterwards `sudo pmset disablesleep 0` | `apply` exits 3 with `conflict` and touches nothing | §8 conflicts |
| M13 | After M11 without relaunching: restart | Document whether `SleepDisabled` persists across restart | 11 |
| M14 | With `apply` active on AC: Apple menu > Sleep | Document whether `disablesleep` also blocks manual sleep | §3 |

## Sleepwalker app (no root)

Check state in Diagnostics and with `pmset -g log | grep -E " Sleep | Wake " | tail`. All pending except T0.

| ID | Levels (open / closed) | Steps | Expected |
| --- | --- | --- | --- |
| T0 | On charger / On charger | Open the app, Quit; open, `kill -9`, reopen | Done: assertion and marker; cleanup; `recovered_stale` |
| T1 | On charger / On charger | Close the lid on charger for 3 min | Awake (Discord/ping keep working) |
| T2 | On charger / On charger | T1, then unplug with lid closed | `Clamshell Sleep` within seconds |
| T3 | Always / On charger | Battery, lid open, 3 min without touching | Display turns off, no sleep |
| T4 | Always / Always | Battery, close the lid for 3 min | Awake; heat warning visible in the panel |
| T5 | No / No | Close the lid on charger | Normal sleep |
| T6 | On charger / On charger | Restart with the app open | After restart, close the lid without opening the app: does it sleep? |
| T7 | — | Turn on "Open at login", log out and back in | The app starts with the saved levels |
| T8 | On charger / On charger | Close the lid on battery, wait for sleep, plug in without opening; wait 3 h | `PreventSystemSleep` held; no `Entering Sleep state` after the plug-in |
| T9 | On charger / On charger | As T8, but open the lid for a few seconds after plugging in and close it; wait 3 h | Same as T8; `Entering DarkWake state` is acceptable |

## Risks of persistent `disablesleep`

- `disablesleep` is not in `man pmset`: it is undocumented and its behavior may change between releases.
- It is global and outlives the process: if `apply` dies from `kill -9`, a panic, power loss or a forced quit, the Mac
  does not sleep **even with the lid closed on battery** until `apply` is relaunched or `sudo pmset disablesleep 0` runs.
- Persistence across restart is unverified (M13). There is no automatic reconciliation at boot: no daemon is installed.
- Thermal and battery risk: do not carry the Mac closed and awake in a bag; keep it ventilated.
- It may also block manual sleep (M14, unverified).
- `sudo` on a user-writable binary amounts to running unprotected code as root; acceptable only for this local test.
  A final helper must be root-owned and use authenticated communication.
- After removing `disablesleep` with the lid already closed, macOS might not sleep until the lid is reopened/closed (M6).
