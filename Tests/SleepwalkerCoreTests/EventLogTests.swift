import Foundation
import Testing
@testable import SleepwalkerCore

struct EventLogTests {
    let openAC = SensorSnapshot(lid: .open, power: .external, sleepDisabled: false)

    @Test func firstReadingIsReportedAsChangeFromNothing() {
        var tracker = ChangeTracker()
        #expect(tracker.update(openAC) == ["lid", "power", "sleepDisabled"])
    }

    @Test func identicalReadingIsNotAChange() {
        var tracker = ChangeTracker()
        _ = tracker.update(openAC)
        #expect(tracker.update(openAC) == [])
    }

    @Test func onlyChangedFieldsAreReported() {
        var tracker = ChangeTracker()
        _ = tracker.update(openAC)
        let closedBattery = SensorSnapshot(lid: .closed, power: .battery, sleepDisabled: false)
        #expect(tracker.update(closedBattery) == ["lid", "power"])
    }

    @Test func recordEncodesAsSingleJSONLineWithPolicyFields() throws {
        let decision = PolicyEngine.decide(enabled: true, lid: .closed, power: .external)
        let record = LogRecord(timestamp: "2026-11-18T09:00:00Z", event: "state_change", enabled: true,
                               snapshot: SensorSnapshot(lid: .closed, power: .external, sleepDisabled: true),
                               decision: decision, changed: ["lid"])
        let line = try record.jsonLine()
        #expect(!line.contains("\n"))
        let obj = try #require(JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
        #expect(obj["event"] as? String == "state_change")
        #expect(obj["lid"] as? String == "closed")
        #expect(obj["power"] as? String == "external")
        #expect(obj["sleepDisabled"] as? Bool == true)
        #expect(obj["keepAwake"] as? Bool == true)
        #expect(obj["effective"] as? String == "active_lid_closed")
        #expect(obj["changed"] as? [String] == ["lid"])
    }

    @Test func unreadableSleepDisabledIsEncodedAsNullNotFalse() throws {
        let record = LogRecord(timestamp: "t", event: "status", enabled: false,
                               snapshot: SensorSnapshot(lid: .unknown, power: .unknown, sleepDisabled: nil),
                               decision: PolicyEngine.decide(enabled: false, lid: .unknown, power: .unknown))
        let obj = try #require(JSONSerialization.jsonObject(with: Data(try record.jsonLine().utf8)) as? [String: Any])
        #expect(obj["sleepDisabled"] is NSNull)
    }
}
