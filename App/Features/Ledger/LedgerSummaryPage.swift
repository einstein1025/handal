import SwiftUI

/// 가계부 "요약": 이번 달 지출 → 예산 → 오늘 쓴 돈 → 결제수단별 지출 → 고정 지출·수입 (사용자가 준 시안 v4.3, 2026-12-29).
/// 흰 바탕에 상자 없이 놓고, 구역 사이는 여백과 얇은 선 하나로만 나눈다.
struct LedgerSummaryPage: View {
    private let month: MonthKey
    private let onEditBudget: () -> Void
    private let onShowHistory: () -> Void
    private let onManageRecurring: () -> Void

    @Environment(AppStore.self) private var store

    /// - Parameters:
    ///   - month: 보여 줄 달
    ///   - onEditBudget: 예산을 눌렀을 때
    ///   - onShowHistory: "전체 내역" (내역 탭으로)
    ///   - onManageRecurring: 고정 지출·수입의 "관리"
    init(
        month: MonthKey,
        onEditBudget: @escaping () -> Void,
        onShowHistory: @escaping () -> Void,
        onManageRecurring: @escaping () -> Void
    ) {
        self.month = month
        self.onEditBudget = onEditBudget
        self.onShowHistory = onShowHistory
        self.onManageRecurring = onManageRecurring
    }

    var body: some View {
        let ledger = store.ledger(for: month)
        VStack(alignment: .leading, spacing: 0) {
            LedgerSummaryHero(ledger: ledger, insights: store.insights(for: month))
            LedgerBudgetSection(
                status: store.budgetStatus(for: month),
                isMonthOverride: store.settings.hasOverride(for: month),
                onEdit: onEditBudget
            )
            .padding(.top, 24)
            if ledger.isEmpty {
                LedgerEmptyMonthCard(month: month, phase: ledger.phase)
                    .padding(.top, 20)
                // 기록이 없는 달에도 가진 카드는 보여 준다 (누르면 카드 창)
                if !store.activePaymentMethods.isEmpty {
                    LedgerSpendingSection(ledger: ledger)
                        .padding(.top, 12)
                }
            } else {
                details(ledger)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .plainCards()
    }

    @ViewBuilder
    private func details(_ ledger: MonthLedger) -> some View {
        let isCurrent = ledger.phase == .current
        if isCurrent {
            LedgerTodayCard(ledger: ledger, onShowHistory: onShowHistory)
                .padding(.top, 32)
            hairline
        }
        // 다른 달에는 "오늘 쓴 돈"이 없으니 전체 내역으로 가는 길을 여기에 둔다
        LedgerSpendingSection(ledger: ledger, onShowHistory: isCurrent ? nil : onShowHistory)
            .padding(.top, isCurrent ? 0 : 32)
        if showsRecurring {
            hairline
            LedgerRecurringCard(month: month, items: store.recurringEntries(in: month), onManage: onManageRecurring)
        }
    }

    /// 고정 지출·수입 카드가 보여 줄 것이 있는지 (지난 달에 아무것도 없었으면 선만 남지 않게)
    private var showsRecurring: Bool {
        if !store.recurringEntries(in: month).isEmpty { return true }
        return store.data.recurringRules.isEmpty && month >= store.currentMonth
    }

    private var hairline: some View {
        InsetHairline()
            .padding(.vertical, 20)
    }
}

// MARK: - Hero

/// 맨 위: 이번 달 지출을 가장 크게, 수입은 오른쪽에 작게. 견줄 기록이 있으면 지난달과 비교한 한 줄.
private struct LedgerSummaryHero: View {
    let ledger: MonthLedger
    let insights: MonthInsights

    @Environment(AppStore.self) private var store

    private var isFuture: Bool { ledger.phase == .future }

    private var incomeAmount: Won {
        isFuture ? ledger.pendingIncomeTotal : ledger.incomeTotal
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // 한 줄에 안 들어가면(큰 금액, 큰 글자) 수입이 아래로 내려간다
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .lastTextBaseline, spacing: 12) {
                    spending
                    Spacer(minLength: 0)
                    if incomeAmount > 0 {
                        income(alignment: .trailing)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    spending
                    if incomeAmount > 0 {
                        income(alignment: .leading)
                    }
                }
            }
            if let note {
                Text(note)
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var spending: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
                .shrinksOnlyIfNeeded(0.8)
            AmountText(
                isFuture ? ledger.pendingExpenseTotal : ledger.expenseTotal,
                size: Theme.summaryAmountSize,
                weight: .bold,
                minimumScale: 0.5
            )
        }
    }

    private func income(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 1) {
            Text(isFuture ? "예정 수입" : "수입")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            AmountText(
                incomeAmount,
                kind: .income,
                showsSign: true,
                size: 16,
                weight: .semibold,
                isPending: isFuture,
                color: Theme.income
            )
        }
    }

    private var title: String {
        if ledger.phase == .current { return "이번 달 지출" }
        let name = DateText.monthTitle(ledger.month, hidingYear: store.currentMonth.year)
        return isFuture ? name + " 예정 지출" : name + " 지출"
    }

    /// 금액 아래의 작은 한 줄. 견줄 전 달 기록이 없으면 아무 말도 하지 않는다 (사용자 요청 2026-12-08).
    private var note: String? {
        // 기록이 없는 달은 아래의 안내가 대신 말한다
        guard !ledger.isEmpty else { return nil }
        switch ledger.phase {
        case .future:
            return futureNote
        case .current, .past:
            guard insights.hasComparison, insights.lastMonthTotal > 0 else { return nil }
            return comparison
        }
    }

    /// "지난달 이맘때보다 48,000원 덜 썼어요" / "10월보다 32,000원 더 썼어요"
    private var comparison: String {
        LedgerComparisonLine.spending(
            difference: insights.differenceVsLastMonth,
            prefix: LedgerCopy.comparisonPrefix(of: ledger.month, phase: ledger.phase),
            sameText: LedgerCopy.sameAmountText(of: ledger.month, phase: ledger.phase, verb: "썼어요")
        )
        .fullText
    }

    private var futureNote: String {
        if ledger.pendingExpenseTotal == 0 {
            return "아직 미리 잡힌 지출이 없어요"
        }
        return ledger.month == store.currentMonth.next
            ? "다음 달에 이미 잡힌 지출이에요"
            : "고정 지출과 할부로 미리 잡힌 지출이에요"
    }
}
