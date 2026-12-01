/// Non-root inhibitions: lid (clamshell) sleep and idle sleep.
public protocol InhibitionActuator: AnyObject {
    func setLidSleepPrevented(_ on: Bool) throws
    func setIdleSleepPrevented(_ on: Bool) throws
}

public enum InhibitionStart: String, Equatable, Sendable {
    case clean
    case recoveredStale = "recovered_stale"
}

/// Applies `PolicyDecision`s owning only what it created. Lid-sleep prevention outlives the
/// process (observed after `kill -9`), so a marker is written before enabling it and the next
/// start reverts it. The idle assertion is process-scoped and needs no marker.
public final class InhibitionController {
    private let actuator: InhibitionActuator
    private let store: OwnershipStore
    public private(set) var preventsLidSleep = false
    public private(set) var preventsIdleSleep = false

    public init(actuator: InhibitionActuator, store: OwnershipStore) {
        self.actuator = actuator
        self.store = store
    }

    /// Start/boot reconciliation: revert a lid-sleep prevention left by a crashed run.
    public func start() throws -> InhibitionStart {
        guard store.marked else { return .clean }
        try actuator.setLidSleepPrevented(false)
        try store.clear()
        return .recoveredStale
    }

    public func apply(_ d: PolicyDecision) throws {
        if d.preventLidSleep && !preventsLidSleep {
            try store.mark() // marker first: a crash right after enabling stays recoverable
            do {
                try actuator.setLidSleepPrevented(true)
            } catch {
                try? store.clear()
                throw error
            }
            preventsLidSleep = true
        } else if !d.preventLidSleep && preventsLidSleep {
            try actuator.setLidSleepPrevented(false)
            preventsLidSleep = false
            try store.clear()
        }
        if d.preventIdleSleep != preventsIdleSleep {
            try actuator.setIdleSleepPrevented(d.preventIdleSleep)
            preventsIdleSleep = d.preventIdleSleep
        }
    }

    /// Re-sends an owned lid-sleep prevention. macOS can reset it (observed: clamshell sleeps hours
    /// after it was applied), so callers repeat this on system events and periodically.
    public func reassert() throws {
        guard preventsLidSleep else { return }
        try actuator.setLidSleepPrevented(true)
    }

    /// Removes only this controller's inhibitions. A failed lid release keeps the marker so
    /// the next start retries it. Returns performed actions, including failures.
    public func cleanup() -> [String] {
        var done: [String] = []
        if preventsLidSleep {
            do {
                try actuator.setLidSleepPrevented(false)
                preventsLidSleep = false
                try store.clear()
                done.append("lid=false")
            } catch {
                done.append("lid=false FAILED: \(error)")
            }
        }
        if preventsIdleSleep {
            do {
                try actuator.setIdleSleepPrevented(false)
                preventsIdleSleep = false
                done.append("idle=false")
            } catch {
                done.append("idle=false FAILED: \(error)")
            }
        }
        return done
    }
}

/// Detects, after waking, that the lid closed into sleep while this app was preventing it.
public enum LidSleepAudit {
    public static func violated(lastSleepReason: String?, wasPreventingLidSleep: Bool) -> Bool {
        wasPreventingLidSleep && lastSleepReason == "Clamshell Sleep"
    }
}
