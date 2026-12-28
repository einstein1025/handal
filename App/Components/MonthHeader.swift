import SwiftUI

// MARK: - MonthTitleButton

/// 탭 머리글의 달 이름: 작은 "2026년" + 큰 "12월" + ⌄. 누르면 달 고르기를 연다.
/// 캘린더와 가계부가 같은 모양을 쓴다.
///
///     MonthTitleButton(month: router.month) { showsMonthPicker = true }
struct MonthTitleButton: View {
    private let month: MonthKey
    private let action: () -> Void

    @ScaledMetric(relativeTo: .title) private var monthSize: CGFloat = 24

    /// - Parameters:
    ///   - month: 보여 주는 달
    ///   - action: 눌렀을 때 (보통 MonthPickerSheet 열기)
    init(month: MonthKey, action: @escaping () -> Void) {
        self.month = month
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(verbatim: String(month.year) + "년")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .contentTransition(.numericText(value: Double(month.year)))
                Text(DateText.monthShort(month))
                    .font(.system(size: monthSize, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .contentTransition(.numericText(value: Double(month.index)))
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.textTertiary)
                    .accessibilityHidden(true)
            }
            .lineLimit(1)
            // 375pt 폭에서 큰 글자로 "오늘"과 함께 있어도 "20…"으로 잘리지 않을 만큼
            .minimumScaleFactor(0.6)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
        .animation(Theme.snappy, value: month)
        .accessibilityLabel(DateText.monthTitle(month))
        .accessibilityHint("다른 달을 골라요")
    }
}

// MARK: - MonthStepButtons

/// 달 이름 옆의 ‹ › 버튼. `bounds` 끝에서는 흐려지고 눌리지 않는다.
/// 달이 바뀔 때의 가벼운 햅틱은 `MonthPager` 가 준다.
///
///     MonthStepButtons(month: monthBinding, bounds: first...last)
struct MonthStepButtons: View {
    @Binding private var month: MonthKey
    private let bounds: ClosedRange<MonthKey>

    init(month: Binding<MonthKey>, bounds: ClosedRange<MonthKey>) {
        self._month = month
        self.bounds = bounds
    }

    var body: some View {
        HStack(spacing: 0) {
            stepButton(systemImage: "chevron.left", label: "이전 달", delta: -1)
            stepButton(systemImage: "chevron.right", label: "다음 달", delta: 1)
        }
    }

    private func stepButton(systemImage: String, label: String, delta: Int) -> some View {
        let target = month.adding(months: delta)
        let isEnabled = bounds.contains(target)
        return Button {
            withAnimation(Theme.snappy) {
                month = target
            }
        } label: {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(isEnabled ? Theme.textSecondary : Theme.textTertiary.opacity(0.5))
                .frame(width: 34, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.9))
        .disabled(!isEnabled)
        .accessibilityLabel(label)
    }
}
