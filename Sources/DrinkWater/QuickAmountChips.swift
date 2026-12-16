import SwiftUI

/// 一排常用量按钮。今日面板和提醒卡片共用，尺寸按所在位置给。
///
/// 点一下就直接记这一笔（提醒卡片里同时收掉提醒），不经过输入框——
/// 看到提醒时手边那个杯子是多少就点多少，少一步。
struct QuickAmountChips: View {
    var large: Bool = false
    let onPick: (Int) -> Void

    var body: some View {
        HStack(spacing: large ? 10 : 6) {
            ForEach(QuickAmounts.presets, id: \.self) { ml in
                Button {
                    onPick(ml)
                } label: {
                    Text("\(ml) ml")
                        .font(large ? .callout.weight(.medium) : .caption.weight(.medium))
                        .monospacedDigit()
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.blue)
                .controlSize(large ? .large : .small)
                .accessibilityIdentifier("quick-amount-\(ml)")
            }
        }
    }
}
