import AppKit
import SwiftUI

enum DiagnosticsWindow {
    static let id = "diagnostics"
}

/// Owns the model so termination paths (Quit, logout, signals) can remove the app's inhibitions.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = PanelModel()
    let updater = UpdaterModel()
    private var signalSources: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        for sig in [SIGINT, SIGTERM, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { [weak self] in
                self?.model.shutdown()
                exit(0)
            }
            source.resume()
            signalSources.append(source)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.shutdown()
    }
}

struct MenuBarIcon: View {
    @ObservedObject var model: PanelModel
    @ObservedObject var updater: UpdaterModel
    var body: some View {
        Image(nsImage: MenuBarImage.make(symbol: model.presentation.menuBarSymbol,
                                         updateAvailable: updater.availableVersion != nil))
    }
}

@main
struct SleepwalkerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            StatusFirstPanel(model: delegate.model, updater: delegate.updater)
        } label: {
            MenuBarIcon(model: delegate.model, updater: delegate.updater)
        }
        .menuBarExtraStyle(.window)

        Window("Sleepwalker Diagnostics", id: DiagnosticsWindow.id) {
            DiagnosticsView(model: delegate.model, updater: delegate.updater)
        }
        .windowResizability(.contentSize)
    }
}
