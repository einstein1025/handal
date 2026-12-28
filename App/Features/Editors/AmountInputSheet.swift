import SwiftUI

/// 금액 하나만 입력받는 시트 (예산 정하기, 실적 목표, 할부 수수료 등).
/// 제목 + 설명 + 큰 금액 + 빠른 입력 칩 + AmountKeypad + 확인 버튼. 시트 높이와 손잡이는 스스로 정한다.
/// 확인을 누르면 `onSave` 를 부른 뒤 스스로 닫힌다.
///
///     .sheet(isPresented: $isEditingBudget) {
///         AmountInputSheet(title: "매달 예산", message: "한 달에 쓸 돈을 정해 보세요",
///                          initialAmount: budget, confirmTitle: "저장") { store.setDefaultBudget($0) }
///     }
struct AmountInputSheet: View {
    private let title: String
    private let message: String?
    private let confirmTitle: String
    private let allowsZero: Bool
    private let maxAmount: Won
    private let quickAmounts: [Won]
    private let onSave: (Won) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var amount: Won
    @State private var shakeCount = 0
    @State private var limitToken = 0
    @State private var showsLimitNotice = false

    @ScaledMetric(relativeTo: .largeTitle) private var amountSize: CGFloat = 34

    /// - Parameters:
    ///   - title: 시트 제목 ("매달 예산")
    ///   - message: 제목 아래 설명 (선택, 여러 줄)
    ///   - initialAmount: 처음 보여 줄 금액
    ///   - confirmTitle: 확인 버튼 글자
    ///   - allowsZero: 0원도 저장할 수 있는지 (false 면 0원일 때 버튼이 흐려진다)
    ///   - maxAmount: 최대 금액
    ///   - quickAmounts: 빠른 입력 칩 금액 (기본 +1만 +5만 +10만 +50만)
    ///   - onSave: 확인을 눌렀을 때 (그 뒤 시트가 닫힌다)
    init(
        title: String,
        message: String? = nil,
        initialAmount: Won = 0,
        confirmTitle: String = "저장",
        allowsZero: Bool = true,
        maxAmount: Won = 999_999_999,
        quickAmounts: [Won] = [10_000, 50_000, 100_000, 500_000],
        onSave: @escaping (Won) -> Void
    ) {
        let safeMax = max(0, maxAmount)
        self.title = title
        self.message = message
        self.confirmTitle = confirmTitle
        self.allowsZero = allowsZero
        self.maxAmount = safeMax
        self.quickAmounts = quickAmounts
        self.onSave = onSave
        self._amount = State(initialValue: min(max(0, initialAmount), safeMax))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 20)
                .padding(.top, 24)
            Spacer(minLength: 16)
            amountDisplay
                .padding(.horizontal, 20)
            Spacer(minLength: 16)
            EditorKeypadPanel(
                amount: $amount,
                maxAmount: maxAmount,
                quickAmounts: quickAmounts,
                confirmTitle: confirmTitle,
                isConfirmEnabled: canConfirm,
                onExceed: handleExceed,
                onConfirm: confirm
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
    }

    // MARK: Parts

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let message, !message.isEmpty {
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            GlyphCircleButton("xmark", label: "닫기") {
                dismiss()
            }
            .padding(.top, -6)
            .padding(.trailing, -6)
        }
    }

    private var amountDisplay: some View {
        VStack(spacing: 8) {
            HStack(spacing: 3) {
                Text(amountText)
                    .font(.system(size: amountSize, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(amount > 0 ? Theme.textPrimary : Theme.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: Double(amount)))
                EditorBlinkingCaret(height: amountSize * 0.9)
            }
            // 숫자가 굴러가는 동안 옆의 커서도 함께 밀린다
            .animation(Theme.quick, value: amount)
            .modifier(EditorShakeEffect(animatableData: CGFloat(shakeCount), travel: reduceMotion ? 0 : 7))

            Text(helperText)
                .font(.footnote.weight(showsLimitNotice ? .semibold : .regular))
                .foregroundStyle(showsLimitNotice ? Theme.dangerText : Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(WonFormat.full(amount))
    }

    // MARK: Text

    private var amountText: String {
        WonFormat.number(amount) + "원"
    }

    private var helperText: String {
        if showsLimitNotice {
            return "최대 " + WonFormat.full(maxAmount) + "까지 입력할 수 있어요"
        }
        if amount >= 10_000 {
            return WonFormat.koreanUnits(amount)
        }
        if amount == 0 && !allowsZero {
            return "금액을 입력해 주세요"
        }
        return " "
    }

    private var canConfirm: Bool {
        allowsZero || amount > 0
    }

    // MARK: Actions

    private func handleExceed() {
        withAnimation(.linear(duration: 0.4)) {
            shakeCount += 1
        }
        showsLimitNotice = true
        limitToken += 1
        let token = limitToken
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if token == limitToken {
                withAnimation(Theme.quick) {
                    showsLimitNotice = false
                }
            }
        }
    }

    private func confirm() {
        guard canConfirm else { return }
        onSave(amount)
        dismiss()
    }
}
