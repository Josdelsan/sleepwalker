import Foundation
import SleepwalkerCore
import SleepwalkerSystem
import ServiceManagement

enum ServiceState {
    case operational, error
}

/// App state: real sensors in, policy decision out to the non-root controller.
/// Levels persist in UserDefaults; launch at login is read from `SMAppService` (source of truth).
/// Command Line Tools ship no SwiftUIMacros plugin, so view state lives in ObservableObjects, not `@State`.
@MainActor
final class PanelModel: ObservableObject {
    @Published var lidClosed: StayAwake {
        didSet {
            if lidOpen < lidClosed { lidOpen = lidClosed }
            defaults.set(lidClosed.rawValue, forKey: Keys.lidClosed)
            enforce()
            log("levels_changed")
        }
    }
    @Published var lidOpen: StayAwake {
        didSet {
            if lidClosed > lidOpen { lidClosed = lidOpen }
            defaults.set(lidOpen.rawValue, forKey: Keys.lidOpen)
            enforce()
            log("levels_changed")
        }
    }
    @Published var launchAtLogin: Bool {
        didSet { if !syncingLoginItem { updateLoginItem() } }
    }
    @Published private(set) var snapshot: SensorSnapshot
    @Published private(set) var service: ServiceState = .operational
    @Published private(set) var decision: PolicyDecision
    @Published private(set) var lastChange = Date()
    @Published private(set) var lastError: String?
    @Published private(set) var startOutcome = "—"
    @Published private(set) var lastReassert: Date?
    @Published private(set) var violations = 0
    @Published private(set) var lastViolation: Date?

    let canLaunchAtLogin = Bundle.main.bundleIdentifier != nil
    let markerPath: String
    let logPath: String

    private let defaults: UserDefaults
    private let controller: InhibitionController?
    private let logger: EventLogger?
    private var observer: SystemObserver?
    private var refreshPending = false
    private var fallbackTimer: Timer?
    private var syncingLoginItem = false
    private var shutDown = false
    private var lastReassertLog: Date?

    private enum Keys {
        static let lidOpen = "lidOpenLevel"
        static let lidClosed = "lidClosedLevel"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // First run: everything off (spec §6).
        let settings = PolicySettings(
            lidOpen: StayAwake(rawValue: defaults.integer(forKey: Keys.lidOpen)) ?? .never,
            lidClosed: StayAwake(rawValue: defaults.integer(forKey: Keys.lidClosed)) ?? .never)
        lidClosed = settings.lidClosed
        lidOpen = settings.lidOpen
        launchAtLogin = SMAppService.mainApp.status == .enabled
        let fresh = Sensors.read()
        snapshot = fresh
        decision = PolicyEngine.decide(settings: settings, lid: fresh.lid, power: fresh.power)

        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let support = appSupport.appendingPathComponent("Sleepwalker", isDirectory: true)
        markerPath = support.appendingPathComponent("lidsleep.owner").path
        let logger = try? EventLogger()
        self.logger = logger
        logPath = logger?.url.path ?? "unavailable"
        do {
            let store = try FileOwnershipStore(directory: support, fileName: "lidsleep.owner")
            let c = InhibitionController(actuator: SystemInhibitions(assertionName: "Sleepwalker: keep awake"),
                                         store: store)
            startOutcome = try c.start().rawValue
            controller = c
        } catch {
            controller = nil
            fail("controller start: \(error)")
        }
        if logger == nil { lastError = "event log unavailable" }
        startObserving()
        enforce()
        log("start", message: "outcome=\(startOutcome)")
    }

    var settings: PolicySettings { PolicySettings(lidOpen: lidOpen, lidClosed: lidClosed) }
    var presentation: StatusPresentation {
        StatusPresentation(settings: settings, power: snapshot.power, service: service)
    }
    var activeInhibitions: String {
        guard let controller else { return "—" }
        var parts: [String] = []
        if controller.preventsLidSleep { parts.append("lid closed") }
        if controller.preventsIdleSleep { parts.append("idle") }
        return parts.isEmpty ? "None" : parts.joined(separator: ", ")
    }

    /// Removes this app's inhibitions; called on quit, logout and termination signals.
    func shutdown() {
        guard !shutDown else { return }
        shutDown = true
        let actions = controller?.cleanup() ?? []
        if let failed = actions.first(where: { $0.contains("FAILED") }) { lastError = failed }
        log("stop", message: "cleanup=\(actions)")
    }

    private func enforce() {
        guard !shutDown else { return }
        decision = PolicyEngine.decide(settings: settings, lid: snapshot.lid, power: snapshot.power)
        guard let controller else { return }
        do {
            try controller.apply(decision)
            if service == .error && lastError?.hasPrefix("apply") == true { service = .operational; lastError = nil }
        } catch {
            // Never leave a partial inhibition behind an error (spec §8).
            _ = controller.cleanup()
            fail("apply policy: \(error)")
        }
    }

    /// Re-sends the lid-sleep prevention: macOS may reset it after system events.
    private func reassert() {
        guard !shutDown, let controller, controller.preventsLidSleep else { return }
        do {
            try controller.reassert()
            let now = Date()
            lastReassert = now
            // Keep periodic re-assertions visible in the log without flooding it.
            if lastReassertLog.map({ now.timeIntervalSince($0) >= 1800 }) ?? true {
                lastReassertLog = now
                log("reassert")
            }
        } catch {
            _ = controller.cleanup()
            fail("re-send lid request: \(error)")
        }
    }

    /// After waking: did the lid close into sleep while we were preventing it?
    private func auditLastSleep() {
        let reason = Sensors.lastSleepReason()
        let preventing = controller?.preventsLidSleep ?? false
        if LidSleepAudit.violated(lastSleepReason: reason, wasPreventingLidSleep: preventing) {
            violations += 1
            lastViolation = Date()
            log("lid_sleep_not_prevented", message: "lastSleepReason=\(reason ?? "nil")")
        } else {
            log("wake", message: "lastSleepReason=\(reason ?? "nil") preventingLid=\(preventing)")
        }
    }

    private func log(_ event: String, message: String? = nil) {
        logger?.write(LogRecord(timestamp: LogRecord.now(), event: event, enabled: settings != .off,
                                snapshot: snapshot, decision: decision,
                                message: [message, "levels=\(lidOpen)/\(lidClosed)",
                                          "inhibitions=\(activeInhibitions)"].compactMap { $0 }.joined(separator: " ")))
    }

    private func fail(_ message: String) {
        service = .error
        lastError = message
        log("error", message: message)
    }

    private func updateLoginItem() {
        do {
            if launchAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            lastError = "open at login: \(error.localizedDescription)"
        }
        syncingLoginItem = true
        launchAtLogin = SMAppService.mainApp.status == .enabled
        syncingLoginItem = false
    }

    private func startObserving() {
        let observer = SystemObserver { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event: event) }
        }
        do {
            try observer.start()
            self.observer = observer
        } catch {
            fail("sensor observer: \(error)")
        }
        // Slow fallback for missed notifications; events are the primary mechanism.
        // Also the periodic re-assertion of the lid-sleep prevention.
        fallbackTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh(trigger: "periodic") }
        }
    }

    private func handle(event: String) {
        if event == "system_has_powered_on" { auditLastSleep() }
        scheduleRefresh(trigger: event)
    }

    /// Coalesce bursts of notifications into one fresh, coherent read.
    private func scheduleRefresh(trigger: String) {
        guard !refreshPending else { return }
        refreshPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            MainActor.assumeIsolated {
                self?.refreshPending = false
                self?.refresh(trigger: trigger)
            }
        }
    }

    private func refresh(trigger: String) {
        let fresh = Sensors.read()
        let changed = fresh != snapshot
        if changed {
            snapshot = fresh
            lastChange = Date()
        }
        enforce()
        reassert()
        if changed || trigger != "periodic" { log(changed ? "state_change" : "event", message: "trigger=\(trigger)") }
    }
}
