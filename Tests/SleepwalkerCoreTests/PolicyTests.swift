import Testing
@testable import SleepwalkerCore

struct PolicyTests {
    @Test func disabledImposesNothingRegardlessOfSensors() {
        for lid in [LidState.open, .closed, .unknown] {
            for power in [PowerSource.external, .battery, .unknown] {
                let d = PolicyEngine.decide(enabled: false, lid: lid, power: power)
                #expect(d.keepAwake == false)
                #expect(d.preventLidSleep == false)
                #expect(d.preventIdleSleep == false)
                #expect(d.effective == .disabled)
            }
        }
    }

    @Test func lidOpenExternalPreArmsDisableSleepSoClosingDoesNotSleep() {
        let d = PolicyEngine.decide(enabled: true, lid: .open, power: .external)
        #expect(d.keepAwake)
        #expect(d.preventLidSleep)
        #expect(d.preventIdleSleep)
        #expect(d.effective == .activeLidOpen)
    }

    @Test func lidOpenBatteryUsesOnlyIdleAssertionSoClosingStillSleeps() {
        let d = PolicyEngine.decide(enabled: true, lid: .open, power: .battery)
        #expect(d.keepAwake)
        #expect(d.preventLidSleep == false)
        #expect(d.preventIdleSleep)
        #expect(d.effective == .activeLidOpen)
    }

    @Test func lidClosedExternalKeepsDisableSleep() {
        let d = PolicyEngine.decide(enabled: true, lid: .closed, power: .external)
        #expect(d.keepAwake)
        #expect(d.preventLidSleep)
        #expect(d.effective == .activeLidClosed)
    }

    @Test func lidClosedBatteryRemovesAllInhibitions() {
        let d = PolicyEngine.decide(enabled: true, lid: .closed, power: .battery)
        #expect(d.keepAwake == false)
        #expect(d.preventLidSleep == false)
        #expect(d.preventIdleSleep == false)
        #expect(d.effective == .sleepAllowed)
    }

    @Test func unknownSensorWhileEnabledFailsSafeToNoInhibitionAndError() {
        for (lid, power) in [(LidState.unknown, PowerSource.external), (.open, .unknown), (.unknown, .unknown)] {
            let d = PolicyEngine.decide(enabled: true, lid: lid, power: power)
            #expect(d.keepAwake == false)
            #expect(d.preventLidSleep == false)
            #expect(d.preventIdleSleep == false)
            #expect(d.effective == .error)
        }
    }
}
