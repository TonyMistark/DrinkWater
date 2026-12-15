import SwiftUI

// MARK: - 数值设置行

/// 一行可键盘直接输入的数值设置：输入框负责大跨度修改，步进器留给微调。
///
/// 约定：
/// - 只有回车或失焦才把输入写回设置，输入过程中的空值、半截数字不落盘；
/// - 非法输入保持原值，红字给出这一项的合法区间；
/// - 步进器按下即生效，并把输入框同步成合法值、清掉错误提示。
struct NumberSettingRow: View {
    let title: String
    /// 单位，紧跟输入框显示（min / ml / kg）。
    let unit: String
    let setting: NumberSetting
    /// 值为 `emptyValue` 时输入框的占位文案（体重的「未设置」）。
    var placeholder: String = ""
    @Binding var value: Int

    @State private var text: String
    @State private var error: String?
    @FocusState private var focused: Bool

    init(title: String,
         unit: String,
         setting: NumberSetting,
         placeholder: String = "",
         value: Binding<Int>) {
        self.title = title
        self.unit = unit
        self.setting = setting
        self.placeholder = placeholder
        self._value = value
        self._text = State(initialValue: Self.displayText(value.wrappedValue, setting: setting))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(title)
                Spacer(minLength: 8)
                TextField(placeholder, text: $text)
                    .textFieldStyle(.roundedBorder)
                    .font(.callout.monospacedDigit())
                    .multilineTextAlignment(.trailing)
                    .frame(width: 64)
                    .focused($focused)
                    .onSubmit(commit)
                    .onChange(of: focused) { isFocused in
                        if !isFocused { commit() }
                    }
                Text(unit)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Stepper("", value: stepperValue, in: setting.range, step: setting.step)
                    .labelsHidden()
            }

            if let error {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear { text = Self.displayText(value, setting: setting) }
        .onChange(of: value) { newValue in
            // 外部改动（比如「使用建议」一次改两项）要反映到输入框；
            // 正在打字时不抢用户的草稿。
            guard !focused else { return }
            text = Self.displayText(newValue, setting: setting)
        }
        .onChange(of: text) { newText in
            // 改回合法值就收掉红字；写入仍发生在回车 / 失焦时。
            if error != nil, setting.value(from: newText) != nil { error = nil }
        }
    }

    /// 步进器：按下即写回，同时刷新输入框。
    private var stepperValue: Binding<Int> {
        Binding(
            get: { setting.clamp(value) },
            set: { newValue in
                let clamped = setting.clamp(newValue)
                value = clamped
                text = Self.displayText(clamped, setting: setting)
                error = nil
            }
        )
    }

    /// 回车 / 失焦时唯一写入口。非法输入只提示、不动数据。
    private func commit() {
        guard let parsed = setting.value(from: text) else {
            error = setting.rangeHint
            return
        }
        error = nil
        value = parsed
        text = Self.displayText(parsed, setting: setting)
    }

    /// 体重的 0 表示「没填」，输入框留空让占位文案说话。
    private static func displayText(_ value: Int, setting: NumberSetting) -> String {
        value == setting.emptyValue ? "" : String(value)
    }
}
