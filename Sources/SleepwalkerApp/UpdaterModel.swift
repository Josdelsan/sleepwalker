import AppKit
import Sparkle

/// Checks the appcast of the latest GitHub release once a day and installs only when the user asks:
/// the relaunch drops the inhibitions for a moment, which a closed Mac may not survive unattended.
/// A scheduled check shows no window; the panel offers the update instead.
@MainActor
final class UpdaterModel: NSObject, ObservableObject {
    @Published private(set) var availableVersion: String?
    private var controller: SPUStandardUpdaterController?

    /// False outside Sleepwalker.app (`swift run`), where there is no feed.
    var canUpdate: Bool { controller != nil }

    override init() {
        super.init()
        guard Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil else { return }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self,
                                                  userDriverDelegate: self)
    }

    /// Opens Sparkle's window: the pending update, or the result of a new check.
    func checkForUpdates() {
        NSApplication.shared.activate()
        controller?.checkForUpdates(nil)
    }
}

// Sparkle calls its delegates on the main thread.
extension UpdaterModel: SPUUpdaterDelegate {
    nonisolated func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        let version = item.displayVersionString
        MainActor.assumeIsolated { availableVersion = version }
    }

    nonisolated func updaterDidNotFindUpdate(_ updater: SPUUpdater) {
        MainActor.assumeIsolated { availableVersion = nil }
    }

    nonisolated func updater(_ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice,
                             forUpdate updateItem: SUAppcastItem, state: SPUUserUpdateState) {
        guard choice == .skip else { return }
        MainActor.assumeIsolated { availableVersion = nil }
    }
}

extension UpdaterModel: SPUStandardUserDriverDelegate {
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem,
                                                                          andInImmediateFocus immediateFocus: Bool) -> Bool {
        false
    }
}
