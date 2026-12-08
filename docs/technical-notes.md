# Technical notes

Findings about the macOS mechanisms Sleepwalker relies on.

## Sensor sources (Command Line Tools SDK)

| Data | Read | Notification |
| --- | --- | --- |
| Lid | `IOPMrootDomain` → `AppleClamshellState` (`IOPM.h:207`) | `IOServiceAddInterestNotification` on `IOPMrootDomain`, message `kIOPMMessageClamshellStateChange` = `0xE0034100` (`IOPM.h:439`) |
| Power | `IOPSCopyPowerSourcesInfo` + `IOPSGetProvidingPowerSourceType` (`"AC Power"` → external) | `IOPSNotificationCreateRunLoopSource` (`IOPowerSources.h:342`) |
| `SleepDisabled` | `IOPMrootDomain` → `SleepDisabled` | Slow periodic reconciliation (60 s, fallback only) |
| Sleep/wake | — | `IORegisterForSystemPower`; `CanSystemSleep`/`WillSleep` are acknowledged at once with `IOAllowPowerChange` (`IOMessage.h:137-175`) |

Event bursts are coalesced for 250 ms and the decision is made from a fresh reading. `disablesleep` is not
documented in `man pmset`; `sleepnow` is. Only SDK headers and the local `man pmset` were consulted, not Apple's web
documentation. Power at 100 % `charged` reads as `external`.

## Rootless lid-sleep prevention

`clamshell-probe` calls the undocumented `kPMSetClamshellSleepState` selector (12, `IOPMLibDefs.h:43`) of the
`IOPMrootDomain` user client. `IOServiceOpen` and the call return `kr=0` with `euid=501`: they are accepted without
root.

Observed on charger with only the internal display (`pmset -g log`):

- With the request active, closing the lid did not sleep the Mac. `AppleClamshellCausesSleep` became `No` with the
  lid event.
- Removing the request with the lid closed made the Mac sleep on its own (`Clamshell Sleep`); `sleepnow` is not
  needed for this mechanism.
- Without the probe, closing the lid on charger slept, even though `AppleClamshellCausesSleep` still read `No`. That
  property is not a reliable indicator; `pmset -g log` is the valid evidence.
- The request outlives the process: after `kill -9` the Mac stayed awake with the lid closed. It can be reverted
  without root with `clamshell-probe --hold 0`.
- Unverified: behavior on battery and persistence across restart.

## Behavior observed in real use

- An instance held its idle assertion for about 10 hours, yet `Clamshell Sleep` events still occurred on charger. The
  lid-closed level at each moment was not logged, so the cause is unknown.
- Hypothesis (unverified): macOS resets the `kPMSetClamshellSleepState` request after some event. As mitigation the
  app re-sends the request on every event and every 60 s, and audits on wake for a `Clamshell Sleep` that should have
  been prevented (the "Lid closes not prevented" counter in Diagnostics and the JSONL log show it).
- Re-sending is not sufficient. On macOS 27.2.1 the charger was plugged in with the lid closed, the app sent the
  request at once, and a lid open and close 6 s later still caused a `Clamshell Sleep`. The Mac then stayed in
  DarkWake and kept entering `Maintenance Sleep` for hours, with `PreventUserIdleSystemSleep` held. The audit did not
  count that failure.
- Mitigation (unverified in real use): a `PreventSystemSleep` assertion is held together with the lid request.
  Check it with T8 and T9 of the [manual test matrix](manual-test-matrix.md).

## Known limits

- Unverified in real use: that `disablesleep 1` prevents sleep with the lid closed, that macOS sleeps after it is
  removed with the lid closed (spec §7), whether it persists across restart, and whether it blocks manual sleep.
- No reconciliation at system boot (no daemon): after a crash the lid request stays until the app (or `apply`) is
  relaunched.
- Another app using the same selector is not detected (the state is not readable).
- `--dry-run` simulates its own `SleepDisabled`; it does not detect someone clearing it during the simulation.
- `UPS Power` is treated as unknown (fail-safe). A desktop without a lid → `lid=unknown` → `error`.
- `SMAppService` with an ad-hoc signature is unverified. Accessibility (VoiceOver, contrast, reduced
  transparency/motion, keyboard) is not reviewed.
- `swift test` without `-plugin-path` failed intermittently in incremental builds (macro `TestingMacros` not
  found); with the flag it always passed.
