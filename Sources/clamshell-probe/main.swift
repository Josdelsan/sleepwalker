// Experimental probe (spec rootless option): can a non-root process disable clamshell sleep through the
// undocumented IOPMrootDomain user-client selector kPMSetClamshellSleepState (IOPMLibDefs.h:43)?
// Usage: clamshell-probe [--hold SECONDS] [--log FILE]
// Sets the state to 1, holds, then reverts to 0. SIGINT/SIGTERM/SIGHUP revert too. --hold 0 = set and revert at once.
import Foundation
import IOKit

let kPMSetClamshellSleepState: UInt32 = 12
var hold: Double = 5
var logHandle: FileHandle?
var args = CommandLine.arguments.dropFirst().makeIterator()
while let a = args.next() {
    switch a {
    case "--hold": hold = Double(args.next() ?? "") ?? -1
    case "--log":
        let path = args.next() ?? ""
        FileManager.default.createFile(atPath: path, contents: nil, attributes: [.posixPermissions: 0o600])
        logHandle = FileHandle(forWritingAtPath: path)
    default: FileHandle.standardError.write(Data("usage: clamshell-probe [--hold SECONDS] [--log FILE]\n".utf8)); exit(64)
    }
}
guard hold >= 0 else { FileHandle.standardError.write(Data("--hold needs a number >= 0\n".utf8)); exit(64) }

func log(_ s: String) {
    let line = "\(ISO8601DateFormatter().string(from: Date())) euid=\(geteuid()) \(s)\n"
    FileHandle.standardOutput.write(Data(line.utf8))
    logHandle?.write(Data(line.utf8))
}

let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
func prop(_ key: String) -> String {
    guard let v = IORegistryEntryCreateCFProperty(root, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() else { return "unknown" }
    return (v as? NSNumber)?.boolValue == true ? "Yes" : "No"
}
func state() -> String {
    "AppleClamshellCausesSleep=\(prop("AppleClamshellCausesSleep")) AppleClamshellState=\(prop("AppleClamshellState")) SleepDisabled=\(prop("SleepDisabled"))"
}

var conn: io_connect_t = 0
log("before \(state())")
let openKR = IOServiceOpen(root, mach_task_self_, 0, &conn)
log(String(format: "IOServiceOpen kr=0x%08x", openKR))
guard openKR == KERN_SUCCESS else { exit(1) }

func setClamshellDisabled(_ on: Bool) -> kern_return_t {
    var input: [UInt64] = [on ? 1 : 0]
    return IOConnectCallScalarMethod(conn, kPMSetClamshellSleepState, &input, 1, nil, nil)
}

func revertAndExit(_ why: String) -> Never {
    let kr = setClamshellDisabled(false)
    log(String(format: "revert (%@) kr=0x%08x", why, kr))
    Thread.sleep(forTimeInterval: 0.5)
    log("after revert \(state())")
    IOServiceClose(conn)
    exit(kr == KERN_SUCCESS ? 0 : 2)
}

let setKR = setClamshellDisabled(true)
log(String(format: "set disable-clamshell-sleep=1 kr=0x%08x (0xe00002c1 = not privileged)", setKR))
guard setKR == KERN_SUCCESS else { IOServiceClose(conn); exit(3) }
Thread.sleep(forTimeInterval: 0.5)
log("holding \(Int(hold))s \(state())")

var sources: [DispatchSourceSignal] = []
for sig in [SIGINT, SIGTERM, SIGHUP] {
    signal(sig, SIG_IGN)
    let s = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    s.setEventHandler { revertAndExit("signal \(sig)") }
    s.resume()
    sources.append(s)
}
// Heartbeat every 10 s so a closed-lid run leaves evidence of whether the process kept running.
let beat = DispatchSource.makeTimerSource(queue: .main)
beat.schedule(deadline: .now() + 10, repeating: 10)
beat.setEventHandler { log("heartbeat \(state())") }
beat.resume()
DispatchQueue.main.asyncAfter(deadline: .now() + hold) { revertAndExit("hold elapsed") }
dispatchMain()
