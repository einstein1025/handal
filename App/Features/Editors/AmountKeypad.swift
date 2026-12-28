import SwiftUI

/// 토스 송금 화면 같은 금액 키패드 (1–9, 00, 0, ⌫). 숫자만 입력되고 시스템 키보드는 쓰지 않는다.
///
/// - 키 높이 52pt 이상, 누를 때마다 가벼운 햅틱.
/// - ⌫ 를 길게 누르면 모두 지운다.
/// - `maxAmount` 를 넘는 입력은 받지 않고 경고 햅틱 + `onExceed` 를 부른다 (금액을 흔들어 보여 줄 때).
/// - 글자 크기는 xLarge 까지만 커진다 (키 모양이 깨지지 않게).
///
///     AmountKeypad(amount: $amount)
///     AmountKeypad(amount: $budget, maxAmount: 99_999_999) { shake() }
struct AmountKeypad: View {
    @Binding private var amount: Won
    private let maxAmount: Won
    private let onExceed: (() -> Void)?

    @State private var tapCount = 0
    @State private var warningCount = 0
    @State private var clearCount = 0

    @ScaledMetric(relativeTo: .title2) private var digitSize: CGFloat = 25
    private let keyHeight: CGFloat = 52

    /// - Parameters:
    ///   - amount: 입력 중인 금액
    ///   - maxAmount: 입력할 수 있는 최대 금액 (기본 999,999,999원)
    ///   - onExceed: 최대 금액을 넘으려 할 때
    init(amount: Binding<Won>, maxAmount: Won = 999_999_999, onExceed: (() -> Void)? = nil) {
        self._amount = amount
        self.maxAmount = max(0, maxAmount)
        self.onExceed = onExceed
    }

    private static let rows: [[EditorKeypadKey]] = [
        [.digit(1), .digit(2), .digit(3)],
        [.digit(4), .digit(5), .digit(6)],
        [.digit(7), .digit(8), .digit(9)],
        [.doubleZero, .digit(0), .backspace],
    ]

    var body: some View {
        VStack(spacing: 4) {
            ForEach(0..<AmountKeypad.rows.count, id: \.self) { rowIndex in
                HStack(spacing: 4) {
                    ForEach(AmountKeypad.rows[rowIndex], id: \.self) { key in
                        keyButton(key)
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: tapCount)
        .sensoryFeedback(.warning, trigger: warningCount)
        .sensoryFeedback(.impact(weight: .medium), trigger: clearCount)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("금액 키패드")
    }

    // MARK: Keys

    @ViewBuilder
    private func keyButton(_ key: EditorKeypadKey) -> some View {
        switch key {
        case .backspace:
            Button {
                press(key)
            } label: {
                keyLabel(key)
            }
            .buttonStyle(EditorKeypadKeyStyle())
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.45)
                    .onEnded { _ in clearAll() }
            )
            .accessibilityLabel("지우기")
            .accessibilityHint("길게 누르면 모두 지워요")
            .accessibilityAction(named: "모두 지우기") {
                clearAll()
            }
        case .digit, .doubleZero:
            Button {
                press(key)
            } label: {
                keyLabel(key)
            }
            .buttonStyle(EditorKeypadKeyStyle())
            .accessibilityLabel(accessibilityName(of: key))
        }
    }

    private func keyLabel(_ key: EditorKeypadKey) -> some View {
        Group {
            switch key {
            case .digit(let value):
                Text(verbatim: String(value))
                    .font(.system(size: digitSize, weight: .medium))
                    .monospacedDigit()
            case .doubleZero:
                Text(verbatim: "00")
                    .font(.system(size: digitSize, weight: .medium))
                    .monospacedDigit()
            case .backspace:
                Image(systemName: "delete.left")
                    .font(.system(size: digitSize * 0.8, weight: .medium))
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .frame(maxWidth: .infinity, minHeight: keyHeight)
        .contentShape(Rectangle())
    }

    private func accessibilityName(of key: EditorKeypadKey) -> String {
        switch key {
        case .digit(let value): return String(value)
        case .doubleZero: return "0 두 개"
        case .backspace: return "지우기"
        }
    }

    // MARK: Input

    private func press(_ key: EditorKeypadKey) {
        switch key {
        case .digit(let value):
            append(multiplier: 10, digit: value)
        case .doubleZero:
            append(multiplier: 100, digit: 0)
        case .backspace:
            if amount != 0 {
                amount = max(0, amount) / 10
            }
            tapCount += 1
        }
    }

    private func append(multiplier: Int, digit: Int) {
        let current = max(0, amount)
        let (shifted, shiftOverflow) = current.multipliedReportingOverflow(by: multiplier)
        let (next, addOverflow) = shifted.addingReportingOverflow(digit)
        if shiftOverflow || addOverflow || next > maxAmount {
            warningCount += 1
            onExceed?()
            return
        }
        if next != amount {
            amount = next
        }
        tapCount += 1
    }

    private func clearAll() {
        guard amount != 0 else { return }
        amount = 0
        clearCount += 1
    }
}

// MARK: - Private

private enum EditorKeypadKey: Hashable {
    case digit(Int)
    case doubleZero
    case backspace
}

/// 누르는 동안 키가 살짝 작아지며 뒤에 옅은 둥근 면이 깔리고, 손을 떼면 튕기며 돌아온다 (iOS 계산기·토스 키패드 느낌)
private struct EditorKeypadKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        EditorKeypadKeyBody(configuration: configuration)
    }
}

private struct EditorKeypadKeyBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.elevated)
                    .opacity(configuration.isPressed ? 1 : 0)
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.9 : 1)
            .animation(configuration.isPressed ? Motion.press : Motion.bounce, value: configuration.isPressed)
    }
}
