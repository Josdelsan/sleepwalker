import SleepwalkerCore
import SwiftUI

/// Read-only diagnostics required by spec §2: sensors, effective state, service, reason and last change.
struct DiagnosticsView: View {
    @ObservedObject var model: PanelModel
    @ObservedObject var updater: UpdaterModel

    var body: some View {
        Form {
            Section("Sensors") {
                LabeledContent("Lid", value: model.snapshot.lid.label)
                LabeledContent("Power", value: model.snapshot.power.label)
                LabeledContent("SleepDisabled (pmset)", value: model.snapshot.sleepDisabled.map { $0 ? "Yes" : "No" } ?? "Unknown")
                LabeledContent("Last change") { Text(model.lastChange, style: .relative) }
            }
            Section("Policy") {
                LabeledContent("Lid open", value: model.lidOpen.label)
                LabeledContent("Lid closed", value: model.lidClosed.label)
                LabeledContent("Effective state", value: model.decision.effective.label)
                LabeledContent("Reason") { Text(model.decision.reason).textSelection(.enabled) }
            }
            Section("Service") {
                LabeledContent("Status", value: model.service == .operational ? "Operational" : "Error")
                LabeledContent("App inhibitions", value: model.activeInhibitions)
                LabeledContent("Startup", value: model.startOutcome)
                LabeledContent("Lid request re-sent") {
                    if let date = model.lastReassert { Text(date, style: .relative) } else { Text("—") }
                }
                LabeledContent("Lid closes not prevented") {
                    if let date = model.lastViolation {
                        Text("\(model.violations) (last \(date, style: .relative) ago)").foregroundStyle(.red)
                    } else {
                        Text("0")
                    }
                }
                LabeledContent("Log") { Text(model.logPath).textSelection(.enabled).font(.caption) }
                LabeledContent("Marker") { Text(model.markerPath).textSelection(.enabled).font(.caption) }
                if let error = model.lastError {
                    LabeledContent("Last error") { Text(error).foregroundStyle(.red).textSelection(.enabled) }
                }
            }
            if updater.canUpdate {
                Section("Updates") {
                    LabeledContent("Version",
                                   value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")
                    Button("Check for Updates…", action: updater.checkForUpdates)
                }
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 460, minHeight: 480)
    }
}
