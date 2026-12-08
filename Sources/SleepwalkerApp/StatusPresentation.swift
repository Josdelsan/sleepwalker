import SwiftUI
import SleepwalkerCore

/// What the header shows. The lid is assumed open while the panel is visible.
struct StatusPresentation {
    let title: String
    let symbol: String
    let tint: Color
    let isError: Bool
    let awakeNow: Bool
    let awakeOnClose: Bool
    let nowText: String
    let onCloseText: String

    init(settings: PolicySettings, power: PowerSource, service: ServiceState) {
        let now = PolicyEngine.decide(settings: settings, lid: .open, power: power)
        let closed = PolicyEngine.decide(settings: settings, lid: .closed, power: power)
        isError = service == .error || now.effective == .error
        awakeNow = !isError && now.keepAwake
        awakeOnClose = !isError && closed.keepAwake

        if service == .error {
            // Never present the Mac as protected when the controller cannot confirm it (spec §8).
            title = "Service error"
            symbol = "exclamationmark.triangle.fill"
            tint = .red
            nowText = "Staying awake is not guaranteed"
            onCloseText = "macOS decides when to sleep"
            return
        }
        switch power {
        case .external:
            title = "On charger"
            symbol = "powerplug.portrait.fill"
            tint = .green
        case .battery:
            title = "On battery"
            symbol = "battery.75percent"
            tint = .orange
        case .unknown:
            title = "Power source unknown"
            symbol = "questionmark.circle.fill"
            tint = .red
        }
        nowText = awakeNow ? "Will not sleep" : "Normal macOS sleep"
        onCloseText = awakeOnClose ? "Will stay awake" : "Will sleep"
    }

    /// The compact header: what happens now, then the power source and what closing the lid does.
    var headline: String {
        if isError { return title }
        return awakeNow ? "Staying awake" : "Sleeps as usual"
    }
    var detail: String {
        if isError { return nowText }
        return "\(title) · \(awakeOnClose ? "awake on close" : "sleeps on close")"
    }

    /// Menu bar icon: sun when it will survive closing the lid, half-sun when only while open.
    var menuBarSymbol: String {
        if isError { return "exclamationmark.triangle.fill" }
        if awakeOnClose { return "sun.max.fill" }
        if awakeNow { return "sun.min" }
        return "moon.zzz"
    }
}

extension StayAwake {
    var label: String {
        switch self {
        case .never: "No"
        case .onExternalPower: "On charger"
        case .always: "Always"
        }
    }
}

extension StayAwake {
    var shortLabel: String { self == .onExternalPower ? "Charger" : label }
}

extension LidState {
    var label: String {
        switch self {
        case .open: "Open"
        case .closed: "Closed"
        case .unknown: "Unknown"
        }
    }
}

extension PowerSource {
    var label: String {
        switch self {
        case .external: "External"
        case .battery: "Battery"
        case .unknown: "Unknown"
        }
    }
}

extension EffectiveState {
    var label: String {
        switch self {
        case .disabled: "Disabled"
        case .activeLidOpen: "Active, lid open"
        case .activeLidClosed: "Active, lid closed"
        case .sleepAllowed: "Sleep allowed"
        case .error: "Error"
        }
    }
}
