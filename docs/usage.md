# Usage

## Sleepwalker app

Once installed in `~/Applications`, find it with Cmd-Space ("Sleepwalker"); it appears as a menu bar icon.

- Lid closed: undocumented `kPMSetClamshellSleepState` request plus a `PreventSystemSleep` assertion, both armed while
  the lid is still open. Lid open: `PreventUserIdleSystemSleep` assertion.
- Quit, logout and SIGINT/SIGTERM/SIGHUP remove its inhibitions. After a crash the lid request stays active until
  the app is reopened, which reverts it thanks to `~/Library/Application Support/Sleepwalker/lidsleep.owner`.
- The lid request is re-sent on every system event and every 60 s, because macOS may reset it. On wake, a
  `Clamshell Sleep` that should have been prevented is counted as a failure in Diagnostics.
- JSONL log: `~/Library/Logs/Sleepwalker/events.jsonl` (start, changes, wakes, failures, re-send every 30 min).
- Levels are stored in UserDefaults (`local.sleepwalker`); "Open at login" uses `SMAppService.mainApp`.
- Updates: checked once a day; the menu bar icon and the panel's "More" button get a dot, and nothing installs until
  you choose "Update to X" in that menu. "Check for Updates…" is there and in Diagnostics. The app restarts, so keep
  the lid open or expect the Mac to be able to sleep.
- Uninstall: turn off "Open at login", Quit, and delete `~/Applications/Sleepwalker.app`.

## CLI

| Command | Effect | Root |
| --- | --- | --- |
| `sleepwalker status [--enabled]` | One JSON line with lid, power, `SleepDisabled` and decision. Exit 2 if any sensor is unknown. | No |
| `sleepwalker observe [--enabled] [--duration S] [--log F] [--reconcile-seconds S]` | Observes IOKit events and logs changes as JSONL. Never changes power settings. | No |
| `sleepwalker apply --dry-run [...]` | Runs the controller, logging `DRY-RUN would ...` actions without touching power settings. | No |
| `sleepwalker apply [--log F] [--state-dir D] [--sleepnow-on-closed-battery]` | Enforces server mode ON until Ctrl-C/SIGTERM/SIGHUP or `--duration`. | **Yes** |

`--enabled` only simulates the preference when computing the decision; `status`/`observe` never change settings.
Without root, `apply` refuses (exit 77) and prints the exact `sudo` command; it never elevates itself.

`apply` mechanisms (the "server mode" preset; to be replaced by the rootless mechanism):

| Lid | Power | Action |
| --- | --- | --- |
| Open | External | `pmset disablesleep 1` (pre-armed so closing does not sleep) + assertion |
| Open | Battery | Process `PreventUserIdleSystemSleep` assertion; `disablesleep 0` |
| Closed | External | `pmset disablesleep 1` + assertion |
| Closed | Battery | No inhibitions; optional `pmset sleepnow` if `disablesleep` was just removed |

Ownership: before `disablesleep 1`, `<state-dir>/disablesleep.owner` (0600) is written. At start, `SleepDisabled=1`
with a marker is restored (previous run crashed); without a marker it is a **conflict** (exit 3, nothing is touched).

If `SleepDisabled = Yes` is left behind, recover manually with `sudo pmset disablesleep 0`.
