import Testing
@testable import SleepwalkerCore

final class FakeInhibitions: InhibitionActuator {
    var calls: [String] = []
    var store: FakeStore?
    var failLidOn = false
    var failLidOff = false

    func setLidSleepPrevented(_ on: Bool) throws {
        if (on && failLidOn) || (!on && failLidOff) { throw FakeFailure() }
        calls.append("lid=\(on) marked=\(store?.marked ?? false)")
    }
    func setIdleSleepPrevented(_ on: Bool) throws { calls.append("idle=\(on)") }
}

struct FakeFailure: Error {}

func decision(lid: Bool, idle: Bool) -> PolicyDecision {
    PolicyDecision(keepAwake: lid || idle, preventLidSleep: lid, preventIdleSleep: idle,
                   effective: .activeLidOpen, reason: "test")
}

struct InhibitionControllerTests {
    func make(marked: Bool = false) -> (InhibitionController, FakeInhibitions, FakeStore) {
        let store = FakeStore(marked: marked)
        let act = FakeInhibitions()
        act.store = store
        return (InhibitionController(actuator: act, store: store), act, store)
    }

    @Test func markerLeftByCrashedRunIsRevertedAtStart() throws {
        let (c, act, store) = make(marked: true)
        #expect(try c.start() == .recoveredStale)
        #expect(act.calls == ["lid=false marked=true"])
        #expect(store.marked == false)
    }

    @Test func cleanStartTouchesNothing() throws {
        let (c, act, _) = make()
        #expect(try c.start() == .clean)
        #expect(act.calls.isEmpty)
    }

    @Test func lidSleepPreventionIsMarkedBeforeApplyingAndIdempotent() throws {
        let (c, act, store) = make()
        try c.apply(decision(lid: true, idle: true))
        #expect(act.calls == ["lid=true marked=true", "idle=true"])
        #expect(store.marked)
        try c.apply(decision(lid: true, idle: true))
        #expect(act.calls.count == 2)
    }

    @Test func releasingLidSleepPreventionClearsMarkerAfterwards() throws {
        let (c, act, store) = make()
        try c.apply(decision(lid: true, idle: false))
        try c.apply(decision(lid: false, idle: false))
        #expect(act.calls == ["lid=true marked=true", "lid=false marked=true"])
        #expect(store.marked == false)
        #expect(c.preventsLidSleep == false)
    }

    @Test func idleOnlyNeverTouchesMarker() throws {
        let (c, act, store) = make()
        try c.apply(decision(lid: false, idle: true))
        try c.apply(decision(lid: false, idle: false))
        #expect(act.calls == ["idle=true", "idle=false"])
        #expect(store.marked == false)
    }

    @Test func failedActivationLeavesNoOwnershipClaim() {
        let (c, act, store) = make()
        act.failLidOn = true
        #expect(throws: FakeFailure.self) { try c.apply(decision(lid: true, idle: false)) }
        #expect(store.marked == false)
        #expect(c.preventsLidSleep == false)
    }

    @Test func cleanupReleasesOnlyOwnInhibitions() throws {
        let (idle, idleAct, _) = make()
        #expect(idle.cleanup().isEmpty)
        try idle.apply(decision(lid: false, idle: true))
        #expect(idle.cleanup() == ["idle=false"])
        #expect(idleAct.calls == ["idle=true", "idle=false"])

        let (both, _, store) = make()
        try both.apply(decision(lid: true, idle: true))
        #expect(both.cleanup() == ["lid=false", "idle=false"])
        #expect(store.marked == false)
    }

    @Test func failedReleaseKeepsMarkerForRecoveryAndIsReported() throws {
        let (c, act, store) = make()
        try c.apply(decision(lid: true, idle: false))
        act.failLidOff = true
        let result = c.cleanup()
        #expect(result.count == 1)
        #expect(result[0].hasPrefix("lid=false FAILED"))
        #expect(store.marked)
    }
}

struct ReassertTests {
    func make() -> (InhibitionController, FakeInhibitions, FakeStore) {
        let store = FakeStore()
        let act = FakeInhibitions()
        act.store = store
        return (InhibitionController(actuator: act, store: store), act, store)
    }

    @Test func ownedLidSleepPreventionIsResentEvenWhenUnchanged() throws {
        let (c, act, _) = make()
        try c.apply(decision(lid: true, idle: false))
        try c.reassert()
        try c.reassert()
        #expect(act.calls == ["lid=true marked=true", "lid=true marked=true", "lid=true marked=true"])
    }

    @Test func reassertDoesNothingWhenNotOwned() throws {
        let (c, act, _) = make()
        try c.apply(decision(lid: false, idle: true))
        try c.reassert()
        #expect(act.calls == ["idle=true"])
    }

    @Test func failedReassertKeepsOwnershipAndMarkerForCleanup() throws {
        let (c, act, store) = make()
        try c.apply(decision(lid: true, idle: false))
        act.failLidOn = true
        #expect(throws: FakeFailure.self) { try c.reassert() }
        #expect(c.preventsLidSleep)
        #expect(store.marked)
    }
}

struct LidSleepAuditTests {
    @Test func clamshellSleepWhilePreventingIsAViolation() {
        #expect(LidSleepAudit.violated(lastSleepReason: "Clamshell Sleep", wasPreventingLidSleep: true))
    }

    @Test func otherReasonsOrNotPreventingAreNotViolations() {
        #expect(!LidSleepAudit.violated(lastSleepReason: "Clamshell Sleep", wasPreventingLidSleep: false))
        #expect(!LidSleepAudit.violated(lastSleepReason: "Maintenance Sleep", wasPreventingLidSleep: true))
        #expect(!LidSleepAudit.violated(lastSleepReason: nil, wasPreventingLidSleep: true))
    }
}
