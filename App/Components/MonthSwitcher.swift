import SwiftUI

// MARK: - MonthSwitcher

/// 달 이동 알약: ‹ 2026년 12월 ›. 캘린더, 가계부, 카드·카테고리 창이 모두 이 모양을 쓴다
/// (사용자가 만든 그림, 2026-12-31. 전에는 화면마다 달 이름과 화살표의 자리와 크기가 달랐다).
/// - 보이는 높이는 36, 눌리는 높이는 44. 가로로 자리를 꽉 채우고 달 이름은 늘 가운데에 있다.
/// - 달이 바뀌면 숫자가 굴러가듯 바뀐다.
/// - `onTitleTap`을 주면 달 이름을 눌러 그 동작(보통 MonthPickerSheet 열기)을 한다.
/// - `bounds`를 주면 범위 끝에서 화살표가 흐려지고 눌리지 않는다 (달력 페이지 범위 ±120개월 등).
/// - 햅틱은 `givesFeedback` 일 때만 여기서 준다. 캘린더와 가계부는 `MonthPager` 와 `LedgerPagePager` 가 준다.
///
///     MonthSwitcher(month: $router.month) { showMonthPicker = true }
///     MonthSwitcher(month: $router.month, bounds: first...last)
struct MonthSwitcher: View {
    @Binding private var month: MonthKey
    private let bounds: ClosedRange<MonthKey>?
    private let givesFeedback: Bool
    private let onTitleTap: (() -> Void)?

    /// 보이는 알약의 높이 (기본 글자 크기)
    private static let height: CGFloat = 36

    /// - Parameters:
    ///   - month: 보여 주는 달
    ///   - bounds: 갈 수 있는 달의 범위 (nil 이면 제한 없음)
    ///   - givesFeedback: 달이 바뀔 때 여기서 햅틱을 줄지
    ///   - onTitleTap: 제목을 눌렀을 때 (nil 이면 제목은 눌리지 않는다)
    init(
        month: Binding<MonthKey>,
        bounds: ClosedRange<MonthKey>? = nil,
        givesFeedback: Bool = true,
        onTitleTap: (() -> Void)? = nil
    ) {
        self._month = month
        self.bounds = bounds
        self.givesFeedback = givesFeedback
        self.onTitleTap = onTitleTap
    }

    var body: some View {
        HStack(spacing: 0) {
            arrowButton(systemImage: "chevron.left", label: "이전 달", isEnabled: canStep(-1)) {
                step(-1)
            }
            titleView
                .frame(maxWidth: .infinity)
            arrowButton(systemImage: "chevron.right", label: "다음 달", isEnabled: canStep(1)) {
                step(1)
            }
        }
        .background {
            Capsule()
                .fill(Theme.monthPill)
                .shadow(color: Theme.monthPillShadow, radius: 7, x: 0, y: 2)
                // 눌리는 자리(44)는 보이는 알약(36)보다 위아래로 4pt 씩 넓다
                .padding(.vertical, (44 - MonthSwitcher.height) / 2)
        }
        .sensoryFeedback(.selection, trigger: month) { _, _ in givesFeedback }
    }

    @ViewBuilder
    private var titleView: some View {
        if let onTitleTap {
            Button(action: onTitleTap) {
                titleText
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SoftPressButtonStyle())
            .accessibilityLabel(DateText.monthTitle(month))
            .accessibilityHint("다른 달을 골라요")
        } else {
            titleText
                .frame(minHeight: 44)
        }
    }

    private var titleText: some View {
        Text(DateText.monthTitle(month))
            .font(.callout.weight(.bold))
            .monospacedDigit()
            .foregroundStyle(Theme.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .contentTransition(.numericText(value: Double(month.index)))
            .animation(Motion.settle, value: month)
    }

    private func arrowButton(systemImage: String, label: String, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isEnabled ? Theme.textSecondary : Theme.textTertiary.opacity(0.5))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.86))
        .disabled(!isEnabled)
        .accessibilityLabel(label)
    }

    private func canStep(_ delta: Int) -> Bool {
        guard let bounds else { return true }
        return bounds.contains(month.adding(months: delta))
    }

    private func step(_ delta: Int) {
        guard canStep(delta) else { return }
        withAnimation(Motion.settle) {
            month = month.adding(months: delta)
        }
    }
}

// MARK: - JumpToTodayButton

/// "오늘" / "이번 달" 캡슐 버튼. 다른 날·달을 보고 있을 때(`isActive`) 강조색으로 보이고,
/// 이미 오늘을 보고 있으면 회색으로 차분하게 보인다.
///
///     JumpToTodayButton("이번 달", isActive: router.month != store.currentMonth) {
///         router.goToToday(now: store.now)
///     }
struct JumpToTodayButton: View {
    private let title: String
    private let isActive: Bool
    private let inactiveBackground: Color
    private let isCompact: Bool
    private let action: () -> Void

    /// - Parameters:
    ///   - inactiveBackground: 이미 오늘을 보고 있을 때의 캡슐 바탕. 회색 화면 바탕(`Theme.background`)
    ///     위에서는 `Theme.card`를 넘긴다 (라이트 모드에서 `elevated`는 바탕과 같은 색이라 캡슐이 사라진다).
    ///   - isCompact: 자리가 좁은 머리글에서 쓰는 작은 모양 (캘린더의 "구독"과 같은 크기). 눌리는 높이는 그대로 44pt
    init(
        _ title: String = "오늘",
        isActive: Bool = true,
        inactiveBackground: Color = Theme.elevated,
        isCompact: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.isActive = isActive
        self.inactiveBackground = inactiveBackground
        self.isCompact = isCompact
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(isCompact ? .footnote.weight(.semibold) : .subheadline.weight(.semibold))
                .foregroundStyle(isActive ? Theme.accentText : Theme.textTertiary)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, isCompact ? 11 : 14)
                .padding(.vertical, isCompact ? 4 : 6)
                .frame(minHeight: isCompact ? 28 : 32)
                .background(isActive ? Theme.accentSoft : inactiveBackground, in: Capsule())
                .padding(.vertical, isCompact ? 8 : 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
        .animation(Theme.quick, value: isActive)
    }
}
