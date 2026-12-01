public enum LidState: String, Codable, Sendable { case open, closed, unknown }
public enum PowerSource: String, Codable, Sendable { case external, battery, unknown }

/// How far the user wants the Mac kept awake in one lid position.
public enum StayAwake: Int, Codable, CaseIterable, Comparable, Sendable {
    case never, onExternalPower, always

    public static func < (a: StayAwake, b: StayAwake) -> Bool { a.rawValue < b.rawValue }

    /// Unknown power never satisfies `.onExternalPower` (fail safe).
    public func keepsAwake(on power: PowerSource) -> Bool {
        switch self {
        case .never: false
        case .onExternalPower: power == .external
        case .always: true
        }
    }
}

/// User policy. The lid-open level is never lower than the lid-closed level:
/// a Mac that stays awake when closed must not idle-sleep while open.
public struct PolicySettings: Equatable, Codable, Sendable {
    public let lidOpen: StayAwake
    public let lidClosed: StayAwake

    public init(lidOpen: StayAwake, lidClosed: StayAwake) {
        self.lidOpen = max(lidOpen, lidClosed)
        self.lidClosed = lidClosed
    }

    public static let off = PolicySettings(lidOpen: .never, lidClosed: .never)
    /// The original spec "server mode" preset: awake while open, and closed only on external power.
    public static let serverMode = PolicySettings(lidOpen: .always, lidClosed: .onExternalPower)
}

public enum EffectiveState: String, Codable, Sendable {
    case disabled
    case activeLidOpen = "active_lid_open"
    case activeLidClosed = "active_lid_closed"
    case sleepAllowed = "sleep_allowed"
    case error
}

/// What the controller must enforce for one coherent sensor reading.
public struct PolicyDecision: Equatable, Codable, Sendable {
    /// The Mac must not sleep in the current lid position and power source.
    public var keepAwake: Bool
    /// Closing the lid must not sleep; armed while open so closing cannot race into clamshell sleep.
    public var preventLidSleep: Bool
    /// Idle sleep must be prevented (process-scoped assertion).
    public var preventIdleSleep: Bool
    public var effective: EffectiveState
    public var reason: String

    public init(keepAwake: Bool, preventLidSleep: Bool, preventIdleSleep: Bool, effective: EffectiveState, reason: String) {
        self.keepAwake = keepAwake
        self.preventLidSleep = preventLidSleep
        self.preventIdleSleep = preventIdleSleep
        self.effective = effective
        self.reason = reason
    }
}

public enum PolicyEngine {
    public static func decide(settings: PolicySettings, lid: LidState, power: PowerSource) -> PolicyDecision {
        guard settings != .off else {
            return PolicyDecision(keepAwake: false, preventLidSleep: false, preventIdleSleep: false,
                                  effective: .disabled, reason: "all levels off: macOS controls sleep")
        }
        // Fail safe: an unreadable sensor must never leave our inhibitions in place.
        guard lid != .unknown, power != .unknown else {
            return PolicyDecision(keepAwake: false, preventLidSleep: false, preventIdleSleep: false,
                                  effective: .error, reason: "sensor unknown (lid=\(lid.rawValue), power=\(power.rawValue)): inhibitions removed")
        }
        let level = lid == .open ? settings.lidOpen : settings.lidClosed
        let awake = level.keepsAwake(on: power)
        let effective: EffectiveState = !awake ? .sleepAllowed : (lid == .open ? .activeLidOpen : .activeLidClosed)
        return PolicyDecision(keepAwake: awake,
                              preventLidSleep: settings.lidClosed.keepsAwake(on: power),
                              preventIdleSleep: awake,
                              effective: effective,
                              reason: "lid \(lid.rawValue) on \(power.rawValue): level \(level) -> \(awake ? "awake" : "sleep allowed")")
    }

    /// Server mode toggle of the original spec, kept for the CLI.
    public static func decide(enabled: Bool, lid: LidState, power: PowerSource) -> PolicyDecision {
        decide(settings: enabled ? .serverMode : .off, lid: lid, power: power)
    }
}
