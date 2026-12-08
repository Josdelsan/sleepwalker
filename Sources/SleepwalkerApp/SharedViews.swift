import AppKit
import SleepwalkerCore
import SwiftUI

struct LevelPicker: View {
    let title: String
    let symbol: String
    @Binding var selection: StayAwake

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol).font(.callout)
            Picker(title, selection: $selection) {
                ForEach(StayAwake.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: .infinity)
        }
    }
}

struct WarningLabel: View {
    let text: String
    let symbol: String

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption)
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Everything used rarely. A pending update adds a dot and becomes the first entry.
struct MoreMenu: View {
    @ObservedObject var model: PanelModel
    @ObservedObject var updater: UpdaterModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Menu {
            if let version = updater.availableVersion {
                Button("Update to \(version)…", action: updater.checkForUpdates)
                Divider()
            }
            Toggle("Open at Login", isOn: $model.launchAtLogin)
                .disabled(!model.canLaunchAtLogin)
            Divider()
            Button("Diagnostics…") {
                openWindow(id: DiagnosticsWindow.id)
                NSApplication.shared.activate()
            }
            if updater.canUpdate {
                Button("Check for Updates…", action: updater.checkForUpdates)
            }
            Divider()
            Button("Quit Sleepwalker") { NSApplication.shared.terminate(nil) }
        } label: {
            Image(systemName: "ellipsis").frame(width: 14, height: 14)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .fixedSize()
        .overlay(alignment: .topTrailing) {
            if updater.availableVersion != nil { Circle().fill(.tint).frame(width: 7, height: 7) }
        }
        .accessibilityLabel(updater.availableVersion == nil ? "More" : "More, update available")
    }
}
