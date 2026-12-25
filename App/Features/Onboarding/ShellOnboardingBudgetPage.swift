import SwiftUI

/// 온보딩 2단계: 매달 기본 예산.
///
/// - 위: 제목 + 큰 금액 + "100만원 · 하루 약 32,200원".
/// - 아래(고정): 자주 쓰는 금액 버튼 한 줄 → 금액 키패드 → 버튼.
///   버튼은 금액이 있으면 "다음", 없으면 "나중에 정할게요"(누르면 건너뛴다) — 막힌 버튼이 없다.
/// - iPhone SE 처럼 세로가 짧으면 설명 문장을 빼서 금액이 키패드 위에서 잘리지 않게 하고,
///   그래도 모자라면(큰 글자) 위쪽만 스크롤된다.
/// - "건너뛰기"는 OnboardingView 의 위쪽 막대에도 있다.
struct ShellOnboardingBudgetPage: View {
    @Binding private var amount: Won
    private let daysInMonth: Int
    private let onNext: () -> Void
    private let onSkip: () -> Void

    /// - Parameters:
    ///   - amount: 입력 중인 예산
    ///   - daysInMonth: 이번 달 날 수 (하루 예산 계산용)
    ///   - onNext: 금액을 정하고 "다음"을 눌렀을 때
    ///   - onSkip: 금액 없이 "나중에 정할게요"를 눌렀을 때
    init(amount: Binding<Won>, daysInMonth: Int, onNext: @escaping () -> Void, onSkip: @escaping () -> Void) {
        self._amount = amount
        self.daysInMonth = daysInMonth
        self.onNext = onNext
        self.onSkip = onSkip
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            topContent(isCompact: false)
            topContent(isCompact: true)
            ScrollView {
                topContent(isCompact: true)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomBar
        }
    }

    // MARK: - Top

    private func topContent(isCompact: Bool) -> some View {
        VStack(alignment: .leading, spacing: isCompact ? 20 : 28) {
            ShellOnboardingHeadline(
                title: "한 달 예산을\n정해 볼까요?",
                message: isCompact ? nil : "남은 금액과 하루에 쓸 수 있는 돈을 알려 드려요. 언제든 바꿀 수 있어요."
            )
            amountSection
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, isCompact ? 8 : 16)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
    }

    private var amountSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("매달 예산")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
            AmountText(
                amount,
                size: 40,
                weight: .bold,
                color: amount == 0 ? Theme.textTertiary : Theme.textPrimary,
                minimumScale: 0.5
            )
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(helperText)
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(amount == 0 ? Theme.textSecondary : Theme.accentText)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .animation(Theme.quick, value: amount)
        }
        .accessibilityElement(children: .combine)
    }

    /// "100만원 · 하루 약 32,200원" (입력 전에는 안내 문장)
    private var helperText: String {
        guard amount > 0 else { return "아래에서 고르거나 직접 입력해 주세요" }
        let units = WonFormat.koreanUnits(amount)
        let perDay = (amount / max(daysInMonth, 1)) / 100 * 100
        guard perDay > 0 else { return units }
        return units + " · 하루 약 " + WonFormat.full(perDay)
    }

    // MARK: - Bottom

    private var bottomBar: some View {
        VStack(spacing: 12) {
            presetRow
            AmountKeypad(amount: $amount)
                .padding(.horizontal, -8)
            nextButton
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(Theme.background)
    }

    /// 자주 쓰는 금액 (한 줄에 같은 너비로)
    private var presetRow: some View {
        HStack(spacing: 8) {
            ForEach(shellBudgetPresets) { preset in
                presetButton(preset)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func presetButton(_ preset: ShellBudgetPreset) -> some View {
        let isSelected = amount == preset.amount
        return Button {
            Haptics.selection()
            amount = preset.amount
        } label: {
            Text(preset.title)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(isSelected ? Theme.accentText : Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(isSelected ? Theme.accentSoft : Theme.elevated, in: Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(isSelected ? Theme.accentStrong : Color.clear, lineWidth: 1.2)
                }
                .padding(.vertical, 3)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
        .animation(Theme.quick, value: isSelected)
        .accessibilityLabel(preset.spokenTitle)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// 금액이 있으면 "다음", 없으면 "나중에 정할게요" (눌러도 막히지 않는다)
    private var nextButton: some View {
        let hasAmount = amount > 0
        let title: String = hasAmount ? "다음" : "나중에 정할게요"
        return Button {
            if hasAmount {
                onNext()
            } else {
                onSkip()
            }
        } label: {
            Text(title)
        }
        .buttonStyle(FilledActionButtonStyle(isProminent: hasAmount))
        .animation(Theme.quick, value: hasAmount)
    }
}

// MARK: - Presets data

private struct ShellBudgetPreset: Identifiable {
    let amount: Won
    /// 버튼 글자 ("100만")
    let title: String
    var id: Won { amount }

    /// VoiceOver 가 읽는 이름 ("100만원")
    var spokenTitle: String { title + "원" }
}

private let shellBudgetPresets: [ShellBudgetPreset] = [
    ShellBudgetPreset(amount: 500_000, title: "50만"),
    ShellBudgetPreset(amount: 1_000_000, title: "100만"),
    ShellBudgetPreset(amount: 1_500_000, title: "150만"),
    ShellBudgetPreset(amount: 2_000_000, title: "200만"),
    ShellBudgetPreset(amount: 3_000_000, title: "300만")
]
