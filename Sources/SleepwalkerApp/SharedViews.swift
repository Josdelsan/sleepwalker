import AppKit
import SleepwalkerCore
import SwiftUI

struct ToggleRow: View {
    let title: String
    let subtitle: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Toggle(title, isOn: $isOn).toggleStyle(.switch).labelsHidden()
        }
    }
}

struct LevelPicker: View {
    let title: String
    let symbol: String
    @Binding var selection: StayAwake

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol)
            Picker(title, selection: $selection) {
                ForEach(StayAwake.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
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

struct UpdateButton: View {
    let version: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Update to \(version)", systemImage: "arrow.down.circle.fill")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .help("Shows what is new and installs it. Sleepwalker restarts.")
    }
}

struct FooterActions: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        HStack {
            Button("Diagnostics") {
                openWindow(id: DiagnosticsWindow.id)
                NSApplication.shared.activate()
            }
            Spacer()
            Button("Quit") { NSApplication.shared.terminate(nil) }
                .help("Removes the inhibitions and hands sleep control back to macOS")
        }
        .buttonStyle(.glass)
    }
}
