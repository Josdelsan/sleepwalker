import Foundation
import IOKit
import IOKit.pwr_mgt
import SleepwalkerCore

public struct InhibitionError: Error, CustomStringConvertible {
    public let description: String
}

/// Non-root inhibitions.
/// - Lid: undocumented IOPMrootDomain user-client selector `kPMSetClamshellSleepState`
///   (IOPMLibDefs.h). Validated on AC power on this Mac; it survives the process (`kill -9`).
/// - Idle: `PreventUserIdleSystemSleep` assertion, released automatically when the process dies.
public final class SystemInhibitions: InhibitionActuator {
    private static let kPMSetClamshellSleepState: UInt32 = 12
    private let assertionName: String
    private var connection: io_connect_t = 0
    private var assertionID: IOPMAssertionID = 0

    public init(assertionName: String) { self.assertionName = assertionName }

    deinit { if connection != 0 { IOServiceClose(connection) } }

    public func setLidSleepPrevented(_ on: Bool) throws {
        let conn = try openRootDomain()
        var input: [UInt64] = [on ? 1 : 0]
        let kr = IOConnectCallScalarMethod(conn, Self.kPMSetClamshellSleepState, &input, 1, nil, nil)
        guard kr == KERN_SUCCESS else {
            throw InhibitionError(description: String(format: "kPMSetClamshellSleepState(%d) failed: 0x%08x", on ? 1 : 0, kr))
        }
    }

    public func setIdleSleepPrevented(_ on: Bool) throws {
        if on {
            guard assertionID == 0 else { return }
            let kr = IOPMAssertionCreateWithName("PreventUserIdleSystemSleep" as CFString,
                                                 IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                 assertionName as CFString, &assertionID)
            guard kr == kIOReturnSuccess else {
                assertionID = 0
                throw InhibitionError(description: String(format: "IOPMAssertionCreateWithName failed: 0x%08x", kr))
            }
        } else if assertionID != 0 {
            let kr = IOPMAssertionRelease(assertionID)
            assertionID = 0
            guard kr == kIOReturnSuccess else {
                throw InhibitionError(description: String(format: "IOPMAssertionRelease failed: 0x%08x", kr))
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
