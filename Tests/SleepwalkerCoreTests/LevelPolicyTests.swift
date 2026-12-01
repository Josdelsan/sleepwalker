import Testing
@testable import SleepwalkerCore

struct LevelPolicyTests {
    @Test func lidOpenLevelIsRaisedToAtLeastLidClosedLevel() {
        let s = PolicySettings(lidOpen: .never, lidClosed: .onExternalPower)
        #expect(s.lidOpen == .onExternalPower)
        #expect(s.lidClosed == .onExternalPower)
    }

    @Test func allNeverImposesNothing() {
        for lid in [LidState.open, .closed, .unknown] {
            for power in [PowerSource.external, .battery, .unknown] {
                let d = PolicyEngine.decide(settings: .off, lid: lid, power: power)
                #expect(d.effective == .disabled)
                #expect(!d.keepAwake && !d.preventLidSleep && !d.preventIdleSleep)
            }
        }
    }

    @Test func closedOnChargerLevelIsPreArmedWhileOpenOnlyWithCharger() {
        let s = PolicySettings(lidOpen: .onExternalPower, lidClosed: .onExternalPower)
        let ac = PolicyEngine.decide(settings: s, lid: .open, power: .external)
        #expect(ac.keepAwake && ac.preventLidSleep && ac.preventIdleSleep)
        #expect(ac.effective == .activeLidOpen)
        let bat = PolicyEngine.decide(settings: s, lid: .open, power: .battery)
        #expect(!bat.keepAwake && !bat.preventLidSleep && !bat.preventIdleSleep)
        #expect(bat.effective == .sleepAllowed)
    }

    @Test func openAlwaysClosedOnChargerMatchesOriginalServerMode() {
        let s = PolicySettings(lidOpen: .always, lidClosed: .onExternalPower)
        let openBattery = PolicyEngine.decide(settings: s, lid: .open, power: .battery)
        #expect(openBattery.keepAwake && openBattery.preventIdleSleep && !openBattery.preventLidSleep)
        let closedBattery = PolicyEngine.decide(settings: s, lid: .closed, power: .battery)
        #expect(!closedBattery.keepAwake && !closedBattery.preventLidSleep)
        #expect(closedBattery.effective == .sleepAllowed)
        let closedAC = PolicyEngine.decide(settings: s, lid: .closed, power: .external)
        #expect(closedAC.keepAwake && closedAC.preventLidSleep)
        #expect(closedAC.effective == .activeLidClosed)
        #expect(PolicyEngine.decide(enabled: true, lid: .closed, power: .external) == closedAC)
    }

    @Test func closedAlwaysKeepsAwakeOnBatteryWithLidClosed() {
        let s = PolicySettings(lidOpen: .always, lidClosed: .always)
        let d = PolicyEngine.decide(settings: s, lid: .closed, power: .battery)
        #expect(d.keepAwake && d.preventLidSleep && d.preventIdleSleep)
        #expect(d.effective == .activeLidClosed)
    }

    @Test func unknownSensorWithAnyActiveLevelFailsSafe() {
        let s = PolicySettings(lidOpen: .always, lidClosed: .always)
        for (lid, power) in [(LidState.unknown, PowerSource.battery), (.open, .unknown)] {
            let d = PolicyEngine.decide(settings: s, lid: lid, power: power)
            #expect(d.effective == .error)
            #expect(!d.keepAwake && !d.preventLidSleep && !d.preventIdleSleep)
        }
    }
}
