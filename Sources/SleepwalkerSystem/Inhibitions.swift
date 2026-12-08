import Foundation
import IOKit
import IOKit.pwr_mgt
import SleepwalkerCore

public struct InhibitionError: Error, CustomStringConvertible {
    public let description: String
}

/// Non-root inhibitions.
/// - Lid: undocumented IOPMrootDomain user-client selector `kPMSetClamshellSleepState`
///   (IOPMLibDefs.h), which survives the process (`kill -9`), plus a `PreventSystemSleep` assertion.
///   macOS has slept on lid close with the request active, and then kept returning to sleep from
///   DarkWake despite the idle assertion. macOS honors `PreventSystemSleep` only on external power.
/// - Idle: `PreventUserIdleSystemSleep` assertion.
/// Assertions are released automatically when the process dies.
public final class SystemInhibitions: InhibitionActuator {
    private static let kPMSetClamshellSleepState: UInt32 = 12
    private let assertionName: String
    private var connection: io_connect_t = 0
    private var idleAssertionID: IOPMAssertionID = 0
    private var systemAssertionID: IOPMAssertionID = 0

    public init(assertionName: String) { self.assertionName = assertionName }

    deinit { if connection != 0 { IOServiceClose(connection) } }

    public func setLidSleepPrevented(_ on: Bool) throws {
        if on {
            let acquired = systemAssertionID == 0
            try setAssertion("PreventSystemSleep", id: &systemAssertionID, on: true)
            do {
                try sendClamshellRequest(true)
            } catch {
                // A failed enable must leave nothing behind; a failed re-send keeps what is owned.
                if acquired { try? setAssertion("PreventSystemSleep", id: &systemAssertionID, on: false) }
                throw error
            }
        } else {
            // Assertion first, so it cannot hold off the sleep that removing the request triggers.
            try setAssertion("PreventSystemSleep", id: &systemAssertionID, on: false)
            try sendClamshellRequest(false)
        }
    }

    public func setIdleSleepPrevented(_ on: Bool) throws {
        try setAssertion("PreventUserIdleSystemSleep", id: &idleAssertionID, on: on)
    }

    private func sendClamshellRequest(_ on: Bool) throws {
        let conn = try openRootDomain()
        var input: [UInt64] = [on ? 1 : 0]
        let kr = IOConnectCallScalarMethod(conn, Self.kPMSetClamshellSleepState, &input, 1, nil, nil)
        guard kr == KERN_SUCCESS else {
            throw InhibitionError(description: String(format: "kPMSetClamshellSleepState(%d) failed: 0x%08x", on ? 1 : 0, kr))
        }
    }

    private func setAssertion(_ type: String, id: inout IOPMAssertionID, on: Bool) throws {
        if on {
            guard id == 0 else { return }
            let kr = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                 assertionName as CFString, &id)
            guard kr == kIOReturnSuccess else {
                id = 0
                throw InhibitionError(description: String(format: "IOPMAssertionCreateWithName(%@) failed: 0x%08x", type, kr))
            }
        } else if id != 0 {
            let kr = IOPMAssertionRelease(id)
            id = 0
            guard kr == kIOReturnSuccess else {
                throw InhibitionError(description: String(format: "IOPMAssertionRelease(%@) failed: 0x%08x", type, kr))
            }
        }
    }

    private func openRootDomain() throws -> io_connect_t {
        if connection != 0 { return connection }
        let root = Sensors.rootDomain()
        defer { if root != 0 { IOObjectRelease(root) } }
        guard root != 0 else { throw InhibitionError(description: "IOPMrootDomain not found") }
        let kr = IOServiceOpen(root, mach_task_self_, 0, &connection)
        guard kr == KERN_SUCCESS else {
            connection = 0
            throw InhibitionError(description: String(format: "IOServiceOpen(IOPMrootDomain) failed: 0x%08x", kr))
        }
        return connection
    }
}

/// Marker file proving this app enabled a persistent inhibition (mode 0600 in a 0700 directory).
public final class FileOwnershipStore: OwnershipStore {
    public let url: URL

    public init(directory: URL, fileName: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        url = directory.appendingPathComponent(fileName)
    }

    public var marked: Bool { FileManager.default.fileExists(atPath: url.path) }

    public func mark() throws {
        let body = "pid=\(getpid()) ts=\(LogRecord.now())\n"
        guard FileManager.default.createFile(atPath: url.path, contents: Data(body.utf8),
                                             attributes: [.posixPermissions: 0o600])
        else { throw InhibitionError(description: "cannot write ownership marker \(url.path)") }
    }

    public func clear() throws {
        if marked { try FileManager.default.removeItem(at: url) }
    }
}
