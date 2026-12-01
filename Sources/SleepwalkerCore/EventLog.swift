import Foundation

/// One coherent reading of the sensors relevant to the policy.
public struct SensorSnapshot: Equatable, Codable, Sendable {
    public var lid: LidState
    public var power: PowerSource
    /// IOPMrootDomain `SleepDisabled` (set by `pmset disablesleep`); nil when unreadable.
    public var sleepDisabled: Bool?

    public init(lid: LidState, power: PowerSource, sleepDisabled: Bool?) {
        self.lid = lid
        self.power = power
        self.sleepDisabled = sleepDisabled
    }
}

/// Reports which fields changed between consecutive readings.
public struct ChangeTracker {
    private var last: SensorSnapshot?

    public init() {}

    public mutating func update(_ snapshot: SensorSnapshot) -> [String] {
        defer { last = snapshot }
        guard let last else { return ["lid", "power", "sleepDisabled"] }
        var changed: [String] = []
        if last.lid != snapshot.lid { changed.append("lid") }
        if last.power != snapshot.power { changed.append("power") }
        if last.sleepDisabled != snapshot.sleepDisabled { changed.append("sleepDisabled") }
        return changed
    }
}

/// One JSONL log entry. Contains no credentials or user data.
public struct LogRecord: Sendable {
    public var timestamp: String
    public var event: String
    public var enabled: Bool
    public var snapshot: SensorSnapshot
    public var decision: PolicyDecision
    public var changed: [String]?
    public var message: String?

    public init(timestamp: String, event: String, enabled: Bool, snapshot: SensorSnapshot,
                decision: PolicyDecision, changed: [String]? = nil, message: String? = nil) {
        self.timestamp = timestamp
        self.event = event
        self.enabled = enabled
        self.snapshot = snapshot
        self.decision = decision
        self.changed = changed
        self.message = message
    }

    public func jsonLine() throws -> String {
        var obj: [String: Any] = [
            "ts": timestamp,
            "event": event,
            "enabled": enabled,
            "lid": snapshot.lid.rawValue,
            "power": snapshot.power.rawValue,
            "sleepDisabled": snapshot.sleepDisabled.map { $0 as Any } ?? NSNull(),
            "keepAwake": decision.keepAwake,
            "wantPreventLidSleep": decision.preventLidSleep,
            "wantPreventIdleSleep": decision.preventIdleSleep,
            "effective": decision.effective.rawValue,
            "reason": decision.reason,
        ]
        if let changed { obj["changed"] = changed }
        if let message { obj["message"] = message }
        let data = try JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }

    public static func now() -> String {
        ISO8601DateFormatter().string(from: Date())
    }
}
