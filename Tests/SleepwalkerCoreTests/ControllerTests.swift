import Testing
@testable import SleepwalkerCore

final class FakeActuator: PowerActuator {
    var calls: [String] = []
    var store: FakeStore?
    func setDisableSleep(_ on: Bool) throws {
        // Records whether the ownership marker existed at the moment of the global change.
        calls.append("disablesleep=\(on ? 1 : 0) marked=\(store?.marked ?? false)")
    }
    func setIdleAssertion(_ on: Bool) throws { calls.append("assertion=\(on)") }
    func sleepNow() throws { calls.append("sleepnow") }
}

final class FakeStore: OwnershipStore {
    var marked: Bool
    init(marked: Bool = false) { self.marked = marked }
    func mark() throws { marked = true }
    func clear() throws { marked = false }
}

func snap(_ lid: LidState, _ power: PowerSource, _ sd: Bool?) -> SensorSnapshot {
    SensorSnapshot(lid: lid, power: power, sleepDisabled: sd)
}

struct ControllerTests {
    func make(marked: Bool = false, sleepNow: Bool = false) -> (ApplyController, FakeActuator, FakeStore) {
        let store = FakeStore(marked: marked)
        let act = FakeActuator()
        act.store = store
        return (ApplyController(actuator: act, store: store, sleepNowOnClosedBattery: sleepNow), act, store)
    }

    @Test func preexistingForeignSleepDisabledIsAConflictAndUntouched() throws {
        let (c, act, store) = make()
        #expect(throws: ControllerError.self) { try c.start(snap(.open, .external, true)) }
        #expect(act.calls.isEmpty)
        #expect(store.marked == false)
    }

    @Test func staleMarkerFromCrashedRunIsRecoveredAtStart() throws {
        let (c, act, store) = make(marked: true)
        #expect(try c.start(snap(.open, .external, true)) == .recoveredStale)
        #expect(act.calls == ["disablesleep=0 marked=true"])
        #expect(store.marked == false)
    }

    @Test func unreadableSleepDisabledRefusesToStart() {
        let (c, act, _) = make()
        #expect(throws: ControllerError.self) { try c.start(snap(.open, .external, nil)) }
        #expect(act.calls.isEmpty)
    }

    @Test func openExternalMarksOwnershipBeforeSettingDisableSleepAndIsIdempotent() throws {
        let (c, act, _) = make()
        _ = try c.start(snap(.open, .external, false))
        try c.reconcile(snap(.open, .external, false))
        #expect(act.calls == ["assertion=true", "disablesleep=1 marked=true"])
        try c.reconcile(snap(.open, .external, true))
        #expect(act.calls.count == 2)
    }

    @Test func openBatteryUsesOnlyAssertion() throws {
        let (c, act, _) = make()
        _ = try c.start(snap(.open, .battery, false))
        try c.reconcile(snap(.open, .battery, false))
        #expect(act.calls == ["assertion=true"])
    }

    @Test func unplugWhileClosedReleasesAndOptionallyRequestsSleep() throws {
        for sleepNow in [false, true] {
            let (c, act, store) = make(sleepNow: sleepNow)
            _ = try c.start(snap(.closed, .external, false))
            try c.reconcile(snap(.closed, .external, false))
            try c.reconcile(snap(.closed, .battery, true))
            let expected = ["assertion=true", "disablesleep=1 marked=true", "assertion=false", "disablesleep=0 marked=true"]
                + (sleepNow ? ["sleepnow"] : [])
            #expect(act.calls == expected)
            #expect(store.marked == false)
        }
    }

    @Test func sleepDisabledSetByOthersWhileNotOwnedIsConflict() throws {
        let (c, act, _) = make()
        _ = try c.start(snap(.open, .battery, false))
        try c.reconcile(snap(.open, .battery, false))
        #expect(throws: ControllerError.self) { try c.reconcile(snap(.closed, .battery, true)) }
        #expect(act.calls == ["assertion=true"])
    }

    @Test func sleepDisabledClearedByOthersWhileOwnedIsConflictAndOwnershipDropped() throws {
        let (c, act, store) = make()
        _ = try c.start(snap(.open, .external, false))
        try c.reconcile(snap(.open, .external, false))
        #expect(throws: ControllerError.self) { try c.reconcile(snap(.open, .external, false)) }
        #expect(store.marked == false)
        #expect(c.cleanup() == ["assertion=false"])
        #expect(act.calls == ["assertion=true", "disablesleep=1 marked=true", "assertion=false"])
    }

    @Test func lostSleepDisabledReadingWhileOwnedReleasesAndReportsError() throws {
        let (c, act, store) = make()
        _ = try c.start(snap(.open, .external, false))
        try c.reconcile(snap(.open, .external, false))
        #expect(throws: ControllerError.self) { try c.reconcile(snap(.open, .external, nil)) }
        #expect(act.calls.suffix(2) == ["disablesleep=0 marked=true", "assertion=false"])
        #expect(store.marked == false)
    }

    @Test func cleanupRemovesOnlyOwnInhibitions() throws {
        let (c, act, store) = make()
        _ = try c.start(snap(.open, .external, false))
        try c.reconcile(snap(.open, .external, false))
        #expect(c.cleanup() == ["disablesleep=0", "assertion=false"])
        #expect(act.calls.suffix(2) == ["disablesleep=0 marked=true", "assertion=false"])
        #expect(store.marked == false)

        let (idle, idleAct, _) = make()
        _ = try idle.start(snap(.open, .battery, false))
        try idle.reconcile(snap(.open, .battery, false))
        #expect(idle.cleanup() == ["assertion=false"])
        #expect(idleAct.calls == ["assertion=true", "assertion=false"])
    }
}
