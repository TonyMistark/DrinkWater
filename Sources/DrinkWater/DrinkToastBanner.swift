import SwiftUI

/// 面板顶部那条「已记录 30 ml」。
///
/// 单独拆出来只为一件事：能脱离整个面板单独渲染出来看，位置、字体、
/// 深浅底下的对比度都能当场确认，而不是装上去靠余光猜。
struct DrinkToastBanner: View {
    let ml: Int

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text(DrinkFeedback.message(ml: ml))
                .font(.callout.weight(.medium))
                .monospacedDigit()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08)))
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        .accessibilityIdentifier("drink-toast")
    }
}
