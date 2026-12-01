import Foundation
import IOKit.pwr_mgt
import SleepwalkerCore

struct ActuatorError: Error, CustomStringConvertible {
    let description: String
}

/// Real side effects. `pmset` changes require root; the idle assertion does not and dies with the process.
final class SystemActuator: PowerActuator {
    private var assertionID: IOPMAssertionID = 0
    private let log: (String) -> Void

    init(log: @escaping (String) -> Void) { self.log = log }

    func setDisableSleep(_ on: Bool) throws { try pmset(["disablesleep", on ? "1" : "0"]) }
    func sleepNow() throws { try pmset(["sleepnow"]) }

    func setIdleAssertion(_ on: Bool) throws {
        if on {
            let kr = IOPMAssertionCreateWithName("PreventUserIdleSystemSleep" as CFString,
                                                 IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                 "sleepwalker: lid open on battery" as CFString, &assertionID)
            guard kr == kIOReturnSuccess else { throw ActuatorError(description: "IOPMAssertionCreateWithName failed: \(kr)") }
        } else if assertionID != 0 {
            let kr = IOPMAssertionRelease(assertionID)
            assertionID = 0
            guard kr == kIOReturnSuccess else { throw ActuatorError(description: "IOPMAssertionRelease failed: \(kr)") }
        }
        log("assertion PreventUserIdleSystemSleep=\(on)")
    }

    private func pmset(_ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        p.arguments = args
        try p.run()
        p.waitUntilExit()
        log("ran /usr/bin/pmset \(args.joined(separator: " ")) -> exit \(p.terminationStatus)")
        guard p.terminationStatus == 0 else {
            throw ActuatorError(description: "pmset \(args.joined(separator: " ")) exited \(p.terminationStatus)")
        }
    }
}

/// Logs intended actions without touching power settings. Simulates its own SleepDisabled so the
/// controller's ownership checks behave as in a real run.
final class DryRunActuator: PowerActuator {
    private(set) var simulatedSleepDisabled = false
    private let log: (String) -> Void
    init(log: @escaping (String) -> Void) { self.log = log }

    func setDisableSleep(_ on: Bool) throws {
        simulatedSleepDisabled = on
        log("DRY-RUN would run /usr/bin/pmset disablesleep \(on ? 1 : 0)")
    }
    func setIdleAssertion(_ on: Bool) throws { log("DRY-RUN would set assertion PreventUserIdleSystemSleep=\(on)") }
    func sleepNow() throws { log("DRY-RUN would run /usr/bin/pmset sleepnow") }
}
