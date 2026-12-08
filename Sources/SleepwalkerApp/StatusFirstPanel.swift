import SleepwalkerCore
import SwiftUI

/// Compact panel: what happens now and on close, the two levels, and everything else behind a menu.
struct StatusFirstPanel: View {
    @ObservedObject var model: PanelModel
    @ObservedObject var updater: UpdaterModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let p = model.presentation
        VStack(alignment: .leading, spacing: 14) {
            header(p)

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                LevelRow(title: "Lid closed", selection: $model.lidClosed)
                LevelRow(title: "Lid open", selection: $model.lidOpen)
            }

            if model.lidClosed == .always {
                WarningLabel(text: "Heats up and drains. Never bag it.", symbol: "thermometer.high")
            } else if model.lidOpen == .always {
                WarningLabel(text: "Uses more battery.", symbol: "battery.25percent")
            }
        }
        .padding(14)
        .frame(width: 320)
        .animation(.smooth, value: model.lidClosed)
        .animation(.smooth, value: model.lidOpen)
    }

    private func header(_ p: StatusPresentation) -> some View {
        HStack(spacing: 10) {
            Image(systemName: p.symbol)
                .font(.system(size: 16))
                .foregroundStyle(p.tint)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.breathe, isActive: p.awakeNow && !reduceMotion)
                .frame(width: 36, height: 36)
                .glassEffect(.regular.tint(p.tint.opacity(0.2)), in: .circle)
                .accessibilityLabel(p.title)
                .help(p.title)
            VStack(alignment: .leading, spacing: 1) {
                Text(p.headline).font(.headline)
                Text(p.detail).font(.caption).foregroundStyle(.secondary)
            }
            .contentTransition(.opacity)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            MoreMenu(model: model, updater: updater)
        }
        .animation(.smooth, value: p.headline)
        .animation(.smooth, value: p.detail)
    }
}
