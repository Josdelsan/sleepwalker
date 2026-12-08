import SleepwalkerCore
import SwiftUI

/// What happens now and on closing the lid, then the two levels. Everything else is behind the More menu.
struct StatusFirstPanel: View {
    @ObservedObject var model: PanelModel
    @ObservedObject var updater: UpdaterModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let p = model.presentation
        VStack(alignment: .leading, spacing: 14) {
            header(p)

            LevelPicker(title: "Awake with the lid closed", symbol: "laptopcomputer.slash",
                        selection: $model.lidClosed)
            if model.lidClosed == .always {
                WarningLabel(text: "Drains and gets hot. Never put it in a bag.", symbol: "thermometer.high")
            }
            LevelPicker(title: "Awake with the lid open", symbol: "laptopcomputer",
                        selection: $model.lidOpen)
            if model.lidOpen == .always && model.lidClosed != .always {
                WarningLabel(text: "Uses more power on battery.", symbol: "battery.25percent")
            }
        }
        .padding(14)
        .frame(width: 320)
        .animation(.smooth, value: model.lidClosed)
        .animation(.smooth, value: model.lidOpen)
    }

    private func header(_ p: StatusPresentation) -> some View {
        HStack(spacing: 12) {
            Image(systemName: p.symbol)
                .font(.system(size: 20))
                .foregroundStyle(p.tint)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.breathe, isActive: p.awakeNow && !reduceMotion)
                .frame(width: 44, height: 44)
                .glassEffect(.regular.tint(p.tint.opacity(0.2)), in: .circle)
            VStack(alignment: .leading, spacing: 3) {
                Text(p.title).font(.headline)
                    .contentTransition(.opacity)
                statusLine("Now", p.nowText, awake: p.awakeNow)
                statusLine("On close", p.onCloseText, awake: p.awakeOnClose)
            }
            Spacer(minLength: 4)
            MoreMenu(model: model, updater: updater)
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .fixedSize(horizontal: false, vertical: true)
        .animation(.smooth, value: p.title)
        .animation(.smooth, value: p.awakeNow)
        .animation(.smooth, value: p.awakeOnClose)
    }

    private func statusLine(_ label: String, _ text: String, awake: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: awake ? "sun.max.fill" : "moon.fill")
                .foregroundStyle(awake ? Color.orange : Color.secondary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 14)
            Text("\(label):").foregroundStyle(.secondary)
            Text(text)
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
    }
}
