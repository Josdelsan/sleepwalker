import Foundation
import IOKit
import IOKit.ps
import IOKit.pwr_mgt
import SleepwalkerCore

/// IOKit message values; the C macros (IOMessage.h, IOPM.h) are not importable into Swift.
/// iokit_common_msg(m) = sys_iokit(0x38 << 26) | sub_iokit_common(0) | m
/// iokit_family_msg(sub_iokit_powermanagement = 13 << 14, 0x100) for kIOPMMessageClamshellStateChange.
enum IOMsg {
    static let canSystemSleep: UInt32 = 0xE000_0270
    static let systemWillSleep: UInt32 = 0xE000_0280
    static let systemWillNotSleep: UInt32 = 0xE000_0290
    static let systemHasPoweredOn: UInt32 = 0xE000_0300
    static let systemWillPowerOn: UInt32 = 0xE000_0320
    static let clamshellStateChange: UInt32 = 0xE003_4100
}

public enum Sensors {
    public static func rootDomain() -> io_service_t {
        IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
    }

    public static func boolProperty(_ entry: io_registry_entry_t, _ key: String) -> Bool? {
        guard entry != 0,
              let value = IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        else { return nil }
        return (value as? NSNumber)?.boolValue
    }

    /// One coherent reading; anything unreadable is reported as unknown/nil, never guessed.
    public static func read() -> SensorSnapshot {
        let root = rootDomain()
        defer { if root != 0 { IOObjectRelease(root) } }
        let lid: LidState = boolProperty(root, "AppleClamshellState").map { $0 ? .closed : .open } ?? .unknown
        return SensorSnapshot(lid: lid, power: powerSource(), sleepDisabled: boolProperty(root, "SleepDisabled"))
    }

    /// IOPMrootDomain "Last Sleep Reason", e.g. "Clamshell Sleep"; nil when unavailable.
    public static func lastSleepReason() -> String? {
        let root = rootDomain()
        defer { if root != 0 { IOObjectRelease(root) } }
        guard root != 0 else { return nil }
        return IORegistryEntryCreateCFProperty(root, "Last Sleep Reason" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? String
    }

    public static func powerSource() -> PowerSource {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(blob)?.takeUnretainedValue() as String?
        else { return .unknown }
        switch type {
        case "AC Power": return .external   // includes dock/display power and 100 %/optimized charging
        case "Battery Power": return .battery
        default: return .unknown            // "UPS Power" is ambiguous on a laptop: fail safe
        }
    }
}

/// Event-driven observation on the main run loop: power-source changes, IOPMrootDomain interest
/// (clamshell), and system sleep/wake. `onEvent` receives a short event name.
public final class SystemObserver {
    private let onEvent: (String) -> Void
    private var powerRunLoopSource: CFRunLoopSource?
    private var interestPort: IONotificationPortRef?
    private var interestNotifier: io_object_t = 0
    private var systemPowerPort: IONotificationPortRef?
    private var systemPowerNotifier: io_object_t = 0
    fileprivate var rootPort: io_connect_t = 0

    public init(onEvent: @escaping (String) -> Void) { self.onEvent = onEvent }

    public func start() throws {
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        let loop = CFRunLoopGetMain()

        guard let ps = IOPSNotificationCreateRunLoopSource({ ctx in
            Unmanaged<SystemObserver>.fromOpaque(ctx!).takeUnretainedValue().onEvent("power_source_changed")
        }, ctx)?.takeRetainedValue() else { throw ObserverError("IOPSNotificationCreateRunLoopSource failed") }
        powerRunLoopSource = ps
        CFRunLoopAddSource(loop, ps, .defaultMode)

        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { throw ObserverError("IONotificationPortCreate failed") }
        interestPort = port
        CFRunLoopAddSource(loop, IONotificationPortGetRunLoopSource(port).takeUnretainedValue(), .defaultMode)
        let root = Sensors.rootDomain()
        defer { if root != 0 { IOObjectRelease(root) } }
        guard root != 0 else { throw ObserverError("IOPMrootDomain not found") }
        let kr = IOServiceAddInterestNotification(port, root, "IOGeneralInterest", { ctx, _, type, _ in
            let name = type == IOMsg.clamshellStateChange ? "clamshell_state_change" : String(format: "root_domain_msg_0x%08x", type)
            Unmanaged<SystemObserver>.fromOpaque(ctx!).takeUnretainedValue().onEvent(name)
        }, ctx, &interestNotifier)
        guard kr == KERN_SUCCESS else { throw ObserverError("IOServiceAddInterestNotification failed: \(kr)") }

        rootPort = IORegisterForSystemPower(ctx, &systemPowerPort, { ctx, _, type, arg in
            let me = Unmanaged<SystemObserver>.fromOpaque(ctx!).takeUnretainedValue()
            switch type {
            case IOMsg.canSystemSleep, IOMsg.systemWillSleep:
                // Never veto or delay system sleep: acknowledge immediately.
                IOAllowPowerChange(me.rootPort, Int(bitPattern: arg))
                me.onEvent(type == IOMsg.canSystemSleep ? "can_system_sleep" : "system_will_sleep")
            case IOMsg.systemWillNotSleep: me.onEvent("system_will_not_sleep")
            case IOMsg.systemWillPowerOn: me.onEvent("system_will_power_on")
            case IOMsg.systemHasPoweredOn: me.onEvent("system_has_powered_on")
            default: break
            }
        }, &systemPowerNotifier)
        guard rootPort != 0, let sysPort = systemPowerPort else { throw ObserverError("IORegisterForSystemPower failed") }
        CFRunLoopAddSource(loop, IONotificationPortGetRunLoopSource(sysPort).takeUnretainedValue(), .defaultMode)
    }
}

public struct ObserverError: Error, CustomStringConvertible {
    public let description: String
    init(_ d: String) { description = d }
}
