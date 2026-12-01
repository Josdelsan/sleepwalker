import Foundation
import SleepwalkerCore
import SleepwalkerSystem

let usage = """
usage:
  sleepwalker status  [--enabled]
  sleepwalker observe [--enabled] [--duration SEC] [--log FILE] [--reconcile-seconds SEC]
  sleepwalker apply   [--dry-run] [--duration SEC] [--log FILE] [--state-dir DIR]
                      [--reconcile-seconds SEC] [--sleepnow-on-closed-battery]

status/observe only read sensors and never change power settings.
apply enforces server mode ON (pmset disablesleep + idle assertion); needs root unless --dry-run.
"""

let defaultStateDir = ".sleepwalker"

struct Options {
    var command = ""
    var enabled = false
    var dryRun = false
    var sleepNowOnClosedBattery = false
    var duration: Double?
    var logPath: String?
    var stateDir = defaultStateDir
    var reconcileSeconds: Double = 60
}

func fail(_ message: String, code: Int32 = 64) -> Never {
    FileHandle.standardError.write(Data("sleepwalker: \(message)\n".utf8))
    exit(code)
}

func parse(_ args: [String]) -> Options {
    var o = Options()
    guard let cmd = args.first, ["status", "observe", "apply"].contains(cmd) else { fail("missing command\n\(usage)") }
    o.command = cmd
    var it = args.dropFirst().makeIterator()
    func value(_ flag: String) -> String {
        guard let v = it.next() else { fail("\(flag) needs a value") }
        return v
    }
    func seconds(_ flag: String) -> Double {
        guard let v = Double(value(flag)), v > 0 else { fail("\(flag) needs a positive number") }
        return v
    }
    while let a = it.next() {
        switch a {
        case "--enabled" where cmd != "apply": o.enabled = true
        case "--dry-run" where cmd == "apply": o.dryRun = true
        case "--sleepnow-on-closed-battery" where cmd == "apply": o.sleepNowOnClosedBattery = true
        case "--state-dir" where cmd == "apply": o.stateDir = value(a)
        case "--duration" where cmd != "status": o.duration = seconds(a)
        case "--reconcile-seconds" where cmd != "status": o.reconcileSeconds = seconds(a)
        case "--log" where cmd != "status": o.logPath = value(a)
        default: fail("unknown option \(a) for \(cmd)\n\(usage)")
        }
    }
    if cmd == "apply" { o.enabled = true }
    return o
}

/// Writes JSONL to stdout and, optionally, appends to a 0600 log file.
final class JSONLWriter {
    private var file: FileHandle?
    init(path: String?) {
        guard let path else { return }
        let dir = URL(fileURLWithPath: path).deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
        } catch { fail("cannot create log directory \(dir.path): \(error)", code: 73) }
        if !FileManager.default.fileExists(atPath: path) {
            guard FileManager.default.createFile(atPath: path, contents: nil, attributes: [.posixPermissions: 0o600])
            else { fail("cannot create log \(path)", code: 73) }
        }
        guard let h = FileHandle(forWritingAtPath: path) else { fail("cannot open log \(path)", code: 73) }
        h.seekToEndOfFile()
        file = h
    }
    func write(_ r: LogRecord) {
        guard let line = try? r.jsonLine() else { return }
        let data = Data((line + "\n").utf8)
        FileHandle.standardOutput.write(data)
        file?.write(data)
    }
}

let opts = parse(Array(CommandLine.arguments.dropFirst()))

if opts.command == "status" {
    let s = Sensors.read()
    let d = PolicyEngine.decide(enabled: opts.enabled, lid: s.lid, power: s.power)
    let r = LogRecord(timestamp: LogRecord.now(), event: "status", enabled: opts.enabled, snapshot: s, decision: d)
    print(try! r.jsonLine())
    exit(s.lid == .unknown || s.power == .unknown || s.sleepDisabled == nil ? 2 : 0)
}

if opts.command == "apply" && !opts.dryRun && geteuid() != 0 {
    let exe = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL.path
    let cwd = FileManager.default.currentDirectoryPath
    fail("""
    apply changes global power settings and needs root. Not elevating automatically.
    Exact command for an authorized manual test (run from \(cwd)):
      sudo \(exe) apply --log \(cwd)/\(defaultStateDir)/apply.jsonl --state-dir \(cwd)/\(defaultStateDir)
    """, code: 77)
}

let writer = JSONLWriter(path: opts.logPath)
var tracker = ChangeTracker()
var lastNotification: String?

func record(_ event: String, _ s: SensorSnapshot, changed: [String]? = nil, message: String? = nil) {
    let d = PolicyEngine.decide(enabled: opts.enabled, lid: s.lid, power: s.power)
    writer.write(LogRecord(timestamp: LogRecord.now(), event: event, enabled: opts.enabled,
                           snapshot: s, decision: d, changed: changed, message: message))
}

// apply wiring
var controller: ApplyController?
var dryActuator: DryRunActuator?

func controllerSnapshot(_ real: SensorSnapshot) -> SensorSnapshot {
    guard let dry = dryActuator else { return real }
    var s = real
    s.sleepDisabled = real.sleepDisabled.map { $0 || dry.simulatedSleepDisabled }
    return s
}

func shutdown(_ reason: String, code: Int32) -> Never {
    let actions = controller?.cleanup() ?? []
    record("stop", Sensors.read(), message: "\(reason); cleanup=\(actions)")
    exit(code)
}

func evaluate(trigger: String) {
    let s = Sensors.read()
    let changed = tracker.update(s)
    if !changed.isEmpty { record("state_change", s, changed: changed, message: "trigger=\(trigger)") }
    guard let controller else { return }
    do {
        try controller.reconcile(controllerSnapshot(s))
    } catch {
        record("controller_error", s, message: "\(error)")
        shutdown("controller error", code: 1)
    }
}

// Coalesce bursts of notifications into one fresh, coherent read.
var evaluationPending = false
func schedule(trigger: String) {
    lastNotification = trigger
    guard !evaluationPending else { return }
    evaluationPending = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
        evaluationPending = false
        evaluate(trigger: lastNotification ?? trigger)
    }
}

let initial = Sensors.read()
record("start", initial, message: "command=\(opts.command)\(opts.dryRun ? " dry-run" : "")")

if opts.command == "apply" {
    let logLine: (String) -> Void = { msg in record("action", Sensors.read(), message: msg) }
    let actuator: PowerActuator
    if opts.dryRun {
        let dry = DryRunActuator(log: logLine)
        dryActuator = dry
        actuator = dry
    } else {
        actuator = SystemActuator(log: logLine)
    }
    let store: FileOwnershipStore
    // A dry-run marker must never be mistaken for proof that a real run set SleepDisabled.
    let stateURL = URL(fileURLWithPath: opts.stateDir)
    do { store = try FileOwnershipStore(directory: opts.dryRun ? stateURL.appendingPathComponent("dry-run") : stateURL,
                                         fileName: "disablesleep.owner") }
    catch { fail("state dir: \(error)", code: 73) }
    let c = ApplyController(actuator: actuator, store: store, sleepNowOnClosedBattery: opts.sleepNowOnClosedBattery)
    do {
        let outcome = try c.start(controllerSnapshot(initial))
        record("controller_start", initial, message: "outcome=\(outcome.rawValue) marker=\(store.url.path)")
    } catch {
        record("controller_error", initial, message: "\(error)")
        exit(3)
    }
    controller = c
}

var signalSources: [DispatchSourceSignal] = []
for sig in [SIGINT, SIGTERM, SIGHUP] {
    signal(sig, SIG_IGN)
    let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    src.setEventHandler { shutdown("signal \(sig)", code: 0) }
    src.resume()
    signalSources.append(src)
}

let observer = SystemObserver { schedule(trigger: $0) }
do { try observer.start() } catch {
    record("observer_error", Sensors.read(), message: "\(error)")
    shutdown("observer failed", code: 1)
}

evaluate(trigger: "initial")

// Slow fallback reconciliation, not the primary mechanism (missed notifications, SleepDisabled changes).
let reconcileTimer = DispatchSource.makeTimerSource(queue: .main)
reconcileTimer.schedule(deadline: .now() + opts.reconcileSeconds, repeating: opts.reconcileSeconds)
reconcileTimer.setEventHandler { evaluate(trigger: "periodic_reconcile") }
reconcileTimer.resume()

if let duration = opts.duration {
    DispatchQueue.main.asyncAfter(deadline: .now() + duration) { shutdown("duration elapsed", code: 0) }
}

CFRunLoopRun()
