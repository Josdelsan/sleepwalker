import SleepwalkerCore
import SwiftUI

/// Hero with the current power state and what happens now / on closing the lid; then the options.
struct StatusFirstPanel: View {
    @ObservedObject var model: PanelModel
    @ObservedObject var updater: UpdaterModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let p = model.presentation
        VStack(alignment: .leading, spacing: 16) {
            hero(p)

            VStack(alignment: .leading, spacing: 14) {
                LevelPicker(title: "Awake with the lid closed", symbol: "laptopcomputer.slash",
                            selection: $model.lidClosed)
                if model.lidClosed == .always {
                    WarningLabel(text: "On battery with the lid closed it will not sleep: it drains the battery and gets hot. Do not put it in a bag.",
                                 symbol: "thermometer.high")
                }
                LevelPicker(title: "Awake with the lid open", symbol: "laptopcomputer",
                            selection: $model.lidOpen)
                if model.lidOpen == .always && model.lidClosed != .always {
                    WarningLabel(text: "Uses more power on battery.", symbol: "battery.25percent")
                }
                ToggleRow(title: "Open at login",
                          subtitle: model.canLaunchAtLogin ? "Restores these options when you log in."
                                                           : "Only from Sleepwalker.app.",
                          isOn: $model.launchAtLogin)
                    .disabled(!model.canLaunchAtLogin)
            }
            .animation(.smooth, value: model.lidClosed)
            .animation(.smooth, value: model.lidOpen)

            if let version = updater.availableVersion {
                UpdateButton(version: version, action: updater.checkForUpdates)
            }

            FooterActions()
        }
        .padding(16)
        .frame(width: 340)
    }

    private func hero(_ p: StatusPresentation) -> some View {
        HStack(spacing: 14) {
            Image(systemName: p.symbol)
                .font(.system(size: 26))
                .foregroundStyle(p.tint)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.breathe, isActive: p.awakeNow && !reduceMotion)
                .frame(width: 56, height: 56)
                .glassEffect(.regular.tint(p.tint.opacity(0.2)), in: .circle)
            VStack(alignment: .leading, spacing: 6) {
                Text(p.title).font(.title3.weight(.semibold))
                    .contentTransition(.opacity)
                statusLine("Now", p.nowText, awake: p.awakeNow, symbol: "laptopcomputer")
                statusLine("On close", p.onCloseText, awake: p.awakeOnClose, symbol: "laptopcomputer.slash")
            }
        }
        .animation(.smooth, value: p.title)
        .animation(.smooth, value: p.awakeNow)
        .animation(.smooth, value: p.awakeOnClose)
    }

    private func statusLine(_ label: String, _ text: String, awake: Bool, symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: awake ? "sun.max.fill" : "moon.fill")
                .foregroundStyle(awake ? Color.yellow : Color.secondary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 16)
            Text("\(label):").foregroundStyle(.secondary)
            Text(text)
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
    }
}
