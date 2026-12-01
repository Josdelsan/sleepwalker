/// Side effects the controller may perform. The real implementation needs root for `setDisableSleep`/`sleepNow`.
public protocol PowerActuator: AnyObject {
    func setDisableSleep(_ on: Bool) throws
    func setIdleAssertion(_ on: Bool) throws
    func sleepNow() throws
}

/// Persistent proof that *this app* set `SleepDisabled`, so a crashed run can be recovered
/// without ever clearing a foreign setting.
public protocol OwnershipStore: AnyObject {
    var marked: Bool { get }
    func mark() throws
    func clear() throws
}

public enum ControllerError: Error, Equatable, CustomStringConvertible {
    case conflict(String)
    case sensorLost(String)

    public var description: String {
        switch self {
        case .conflict(let m): return "conflict: \(m)"
        case .sensorLost(let m): return "sensor lost: \(m)"
        }
    }
}

public enum StartOutcome: String, Equatable, Sendable {
    case ready
    case recoveredStale = "recovered_stale"
}

/// Applies `PolicyEngine` decisions with server mode ON, owning only what it created.
public final class ApplyController {
    private let actuator: PowerActuator
    private let store: OwnershipStore
    private let sleepNowOnClosedBattery: Bool
    public private(set) var ownsDisableSleep = false
    public private(set) var holdsAssertion = false

    public init(actuator: PowerActuator, store: OwnershipStore, sleepNowOnClosedBattery: Bool) {
        self.actuator = actuator
        self.store = store
        self.sleepNowOnClosedBattery = sleepNowOnClosedBattery
    }

    /// Boot/start reconciliation. Never clears a `SleepDisabled` it cannot prove it owns.
    public func start(_ s: SensorSnapshot) throws -> StartOutcome {
        guard let sleepDisabled = s.sleepDisabled else {
            throw ControllerError.sensorLost("SleepDisabled unreadable; refusing to start")
        }
        switch (sleepDisabled, store.marked) {
        case (true, true):
            try actuator.setDisableSleep(false)
            try store.clear()
            return .recoveredStale
        case (true, false):
            throw ControllerError.conflict("SleepDisabled=1 already set by someone else; not overwriting")
        case (false, true):
            try store.clear()
            return .ready
        case (false, false):
            return .ready
        }
    }

    public func reconcile(_ s: SensorSnapshot) throws {
        guard let sleepDisabled = s.sleepDisabled else {
            _ = cleanup()
            throw ControllerError.sensorLost("SleepDisabled unreadable; own inhibitions removed")
        }
        if !ownsDisableSleep && sleepDisabled {
            throw ControllerError.conflict("SleepDisabled=1 set externally; not managing it")
        }
        if ownsDisableSleep && !sleepDisabled {
            ownsDisableSleep = false
            try store.clear()
            throw ControllerError.conflict("SleepDisabled cleared externally while owned; stopping")
        }

        let decision = PolicyEngine.decide(enabled: true, lid: s.lid, power: s.power)
        // Assertion first: when releasing, it must be gone before an explicit sleep request.
        if decision.preventIdleSleep != holdsAssertion {
            try actuator.setIdleAssertion(decision.preventIdleSleep)
            holdsAssertion = decision.preventIdleSleep
        }
        if decision.preventLidSleep && !ownsDisableSleep {
            try store.mark() // marker first: a crash right after the change stays recoverable
            try actuator.setDisableSleep(true)
            ownsDisableSleep = true
        } else if !decision.preventLidSleep && ownsDisableSleep {
            try actuator.setDisableSleep(false)
            ownsDisableSleep = false
            try store.clear()
            // Removing SleepDisabled with the lid already closed may not trigger clamshell sleep by itself.
            if sleepNowOnClosedBattery && s.lid == .closed && s.power == .battery {
                try actuator.sleepNow()
            }
        }
    }

    /// Removes only this controller's inhibitions. Returns performed actions, including failures.
    public func cleanup() -> [String] {
        var done: [String] = []
        if ownsDisableSleep {
            do {
                try actuator.setDisableSleep(false)
                ownsDisableSleep = false
                try store.clear()
                done.append("disablesleep=0")
            } catch {
                done.append("disablesleep=0 FAILED: \(error)")
            }
        }
        if holdsAssertion {
            do {
                try actuator.setIdleAssertion(false)
                holdsAssertion = false
                done.append("assertion=false")
            } catch {
                done.append("assertion=false FAILED: \(error)")
            }
        }
        return done
    }
}
