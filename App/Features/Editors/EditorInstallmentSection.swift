import SwiftUI

/// 신용카드 지출의 할부 설정: 개월 칩(일시불 · 2–12개월 · 직접 입력) + 무이자/수수료 + 회차 미리보기.
///
/// - 카드(`Card(padding: 0)`) 안에 가로로 꽉 차게 넣는다. 좌우 여백(20pt)은 스스로 준다.
/// - `months` 가 1 이면 일시불, 2 이상이면 할부.
/// - 미리보기는 저장될 때와 같은 계산(InstallmentCalculator)으로 보여 준다.
struct EditorInstallmentSection: View {
    @Environment(AppStore.self) private var store

    private let amount: Won
    private let purchaseDate: Date
    @Binding private var months: Int
    @Binding private var isInterestFree: Bool
    @Binding private var fee: Won
    private let onInteract: () -> Void

    @State private var isCustom: Bool
    @State private var isEditingFee = false

    /// - Parameters:
    ///   - amount: 할부 전체 금액 (원금)
    ///   - purchaseDate: 산 날 (1회차 달)
    ///   - months: 1 = 일시불, 2...36 = 할부 개월
    ///   - isInterestFree: 무이자인지
    ///   - fee: 유이자일 때 수수료 총액
    ///   - onInteract: 무엇이든 누를 때마다 (금액 키패드 닫기 등)
    init(
        amount: Won,
        purchaseDate: Date,
        months: Binding<Int>,
        isInterestFree: Binding<Bool>,
        fee: Binding<Won>,
        onInteract: @escaping () -> Void = {}
    ) {
        self.amount = amount
        self.purchaseDate = purchaseDate
        self._months = months
        self._isInterestFree = isInterestFree
        self._fee = fee
        self.onInteract = onInteract
        let current = months.wrappedValue
        self._isCustom = State(initialValue: current >= 2 && !Installment.presetMonths.contains(current))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            EditorFieldLabel("할부", trailing: summaryText)
                .padding(.horizontal, Theme.cardPadding)
            chipsRow
            if isInstallment {
                details
                    .padding(.horizontal, Theme.cardPadding)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(Theme.quick, value: isInstallment)
        .animation(Theme.quick, value: isCustom)
        .animation(Theme.quick, value: isInterestFree)
        .sheet(isPresented: $isEditingFee) {
            AmountInputSheet(
                title: "할부 수수료",
                message: "카드사 앱에 나온 수수료 총액을 적어 주세요. 회차마다 나눠서 더해요",
                initialAmount: fee,
                confirmTitle: "확인",
                allowsZero: true,
                quickAmounts: [1_000, 5_000, 10_000, 50_000]
            ) { newFee in
                fee = newFee
            }
            .shellSecurityCurtain()
        }
    }

    // MARK: State

    private var isInstallment: Bool { months >= 2 }

    private var summaryText: String {
        guard isInstallment else { return "일시불" }
        return String(months) + "개월 · " + (isInterestFree ? "무이자" : "유이자")
    }

    // MARK: Chips

    private var chipsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ChipButton("일시불", isSelected: !isInstallment) {
                    choose(1)
                }
                ForEach(Installment.presetMonths, id: \.self) { value in
                    ChipButton(String(value) + "개월", isSelected: !isCustom && months == value) {
                        choose(value)
                    }
                }
                ChipButton("직접 입력", systemImage: "slider.horizontal.3", isSelected: isCustom) {
                    chooseCustom()
                }
            }
            .padding(.horizontal, Theme.cardPadding)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    // MARK: Details

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            if isCustom {
                customMonthsRow
                InsetHairline()
            }
            EditorToggleRow(
                title: "무이자 할부",
                caption: isInterestFree ? "수수료 없이 금액을 똑같이 나눠요" : "수수료를 회차마다 나눠서 더해요",
                isOn: interestFreeBinding
            )
            if !isInterestFree {
                InsetHairline()
                feeRow
            }
            preview
                .padding(.top, 8)
        }
    }

    private var interestFreeBinding: Binding<Bool> {
        Binding(
            get: { isInterestFree },
            set: { newValue in
                onInteract()
                isInterestFree = newValue
            }
        )
    }

    private var customMonthsRow: some View {
        HStack(spacing: 10) {
            Text("할부 개월")
                .font(.body)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 8)
            GlyphCircleButton("minus", label: "한 달 줄이기", diameter: 32) {
                step(-1)
            }
            .disabled(months <= Installment.monthsRange.lowerBound)
            .opacity(months <= Installment.monthsRange.lowerBound ? 0.4 : 1)
            monthsMenu
            GlyphCircleButton("plus", label: "한 달 늘리기", diameter: 32) {
                step(1)
            }
            .disabled(months >= Installment.monthsRange.upperBound)
            .opacity(months >= Installment.monthsRange.upperBound ? 0.4 : 1)
        }
        .frame(minHeight: 52)
    }

    private var monthsMenu: some View {
        Menu {
            Picker("할부 개월", selection: monthsPickerBinding) {
                ForEach(Array(Installment.monthsRange), id: \.self) { value in
                    Text(verbatim: String(value) + "개월")
                        .tag(value)
                }
            }
        } label: {
            Text(verbatim: String(months) + "개월")
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.accent)
                .lineLimit(1)
                .fixedSize()
                .frame(minWidth: 64, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("할부 개월")
        .accessibilityValue(String(months) + "개월")
    }

    private var monthsPickerBinding: Binding<Int> {
        Binding(
            get: { min(max(months, Installment.monthsRange.lowerBound), Installment.monthsRange.upperBound) },
            set: { newValue in
                onInteract()
                months = newValue
                Haptics.selection()
            }
        )
    }

    private var feeRow: some View {
        Button {
            onInteract()
            isEditingFee = true
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("할부 수수료")
                        .font(.body)
                        .foregroundStyle(Theme.textPrimary)
                    Text("전체 기간 수수료 합계")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Text(fee > 0 ? WonFormat.full(fee) : "입력하기")
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(fee > 0 ? Theme.textPrimary : Theme.accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .layoutPriority(1)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.textTertiary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 10)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("할부 수수료")
        .accessibilityValue(fee > 0 ? WonFormat.full(fee) : "없음")
        .accessibilityHint("두 번 탭하면 수수료를 입력해요")
    }

    // MARK: Preview

    @ViewBuilder
    private var preview: some View {
        if amount <= 0 {
            NoticeCallout("금액을 입력하면 매달 낼 금액을 미리 보여 드려요", systemImage: "calendar", tone: .neutral)
        } else {
            EditorInstallmentPreview(
                portions: schedule,
                totalAmount: InstallmentCalculator.totalAmount(for: previewRecord),
                principal: amount,
                fee: isInterestFree ? 0 : max(0, fee),
                hasRemainder: hasRemainder,
                purchaseYear: MonthKey(date: purchaseDate, calendar: store.calendar).year,
                currentMonth: store.currentMonth
            )
        }
    }

    /// 원금이나 수수료가 개월 수로 나누어 떨어지지 않으면 끝전이 1회차에 붙는다
    private var hasRemainder: Bool {
        let rounds = max(months, 1)
        let feeRemainder = isInterestFree ? 0 : max(0, fee) % rounds
        return amount % rounds != 0 || feeRemainder != 0
    }

    private var previewRecord: TransactionRecord {
        TransactionRecord(
            kind: .expense,
            amount: amount,
            date: purchaseDate,
            installment: Installment(
                months: months,
                isInterestFree: isInterestFree,
                totalFee: isInterestFree ? 0 : fee
            )
        )
    }

    private var schedule: [InstallmentPortion] {
        InstallmentCalculator.schedule(for: previewRecord, calendar: store.calendar)
    }

    // MARK: Actions

    private func choose(_ value: Int) {
        onInteract()
        withAnimation(Theme.quick) {
            isCustom = false
            months = value
        }
    }

    private func chooseCustom() {
        onInteract()
        withAnimation(Theme.quick) {
            isCustom = true
            if months < Installment.monthsRange.lowerBound {
                months = 24
            }
        }
    }

    private func step(_ delta: Int) {
        onInteract()
        let next = min(max(months + delta, Installment.monthsRange.lowerBound), Installment.monthsRange.upperBound)
        guard next != months else { return }
        months = next
        Haptics.selection()
    }
}

// MARK: - Preview box

/// 회차 미리보기: 처음 3회차 + … + 마지막 회차, 합계와 끝나는 달.
/// 이번 달에 나가는 회차에는 "이번 달" 태그, 유이자면 원금 + 수수료 내역도 보여 준다.
private struct EditorInstallmentPreview: View {
    let portions: [InstallmentPortion]
    let totalAmount: Won
    let principal: Won
    let fee: Won
    let hasRemainder: Bool
    let purchaseYear: Int
    let currentMonth: MonthKey

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            VStack(spacing: 8) {
                ForEach(visibleItems) { item in
                    switch item.content {
                    case .portion(let portion):
                        row(portion)
                    case .gap(let rounds):
                        gapRow(rounds)
                    }
                }
            }
            InsetHairline()
            footer
        }
        .padding(16)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: Parts

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("매달 낼 금액")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 8)
            if let monthly = portions.last?.amount {
                // 끝전 때문에 1회차만 다를 때만 "약"
                Text((hasRemainder ? "약 " : "") + WonFormat.full(monthly))
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .layoutPriority(1)
            }
        }
    }

    private func row(_ portion: InstallmentPortion) -> some View {
        HStack(spacing: 8) {
            Text(String(portion.round) + "회차")
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .fixedSize()
            Text(DateText.monthTitle(portion.month, hidingYear: purchaseYear))
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if portion.month == currentMonth {
                TagLabel("이번 달", palette: .blue)
            }
            Spacer(minLength: 8)
            Text(WonFormat.full(portion.amount))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .layoutPriority(1)
        }
    }

    private func gapRow(_ rounds: ClosedRange<Int>) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "ellipsis")
                .font(.footnote.weight(.bold))
                .accessibilityHidden(true)
            Text(String(rounds.lowerBound) + "~" + String(rounds.upperBound) + "회차도 같은 금액이에요")
                .font(.footnote)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        // 회색 면 위 작은 글자는 tertiary 가 흐려서 secondary
        .foregroundStyle(Theme.textSecondary)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("총 " + WonFormat.full(totalAmount))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .layoutPriority(1)
                Spacer(minLength: 8)
                if let last = portions.last {
                    Text(DateText.monthTitle(last.month) + "에 끝나요")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            if fee > 0 {
                Text("원금 " + WonFormat.full(principal) + " + 수수료 " + WonFormat.full(fee))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            if hasRemainder {
                Text("나누어 떨어지지 않는 끝전은 1회차에 더해요")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Items

    private var visibleItems: [EditorInstallmentPreviewItem] {
        guard portions.count > 5, let last = portions.last else {
            return portions.map { EditorInstallmentPreviewItem(id: "r" + String($0.round), content: .portion($0)) }
        }
        var items = portions.prefix(3).map { EditorInstallmentPreviewItem(id: "r" + String($0.round), content: .portion($0)) }
        let hiddenRounds = 4...max(4, last.round - 1)
        items.append(EditorInstallmentPreviewItem(id: "gap", content: .gap(hiddenRounds)))
        items.append(EditorInstallmentPreviewItem(id: "r" + String(last.round), content: .portion(last)))
        return items
    }
}

private struct EditorInstallmentPreviewItem: Identifiable {
    enum Entry {
        case portion(InstallmentPortion)
        case gap(ClosedRange<Int>)
    }

    let id: String
    let content: Entry
}
