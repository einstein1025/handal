import SwiftUI

/// 가계부 "요약": 수입과 지출 → 예산 → 오늘 지출 → 결제수단별 지출 → 고정 지출·수입 (사용자가 만든 그림, 2026-12-31).
/// 흰 바탕에 상자도 선도 없이 놓고, 구역 사이는 같은 여백(`Theme.sectionSpacing`)으로만 나눈다.
struct LedgerSummaryPage: View {
    private let month: MonthKey
    private let onEditBudget: () -> Void
    private let onShowHistory: () -> Void
    private let onManageRecurring: () -> Void

    @Environment(AppStore.self) private var store

    /// - Parameters:
    ///   - month: 보여 줄 달
    ///   - onEditBudget: 예산을 눌렀을 때
    ///   - onShowHistory: 오늘 지출의 "N건 더 보기" (내역 탭으로)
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
        VStack(alignment: .leading, spacing: Theme.sectionSpacing) {
            VStack(alignment: .leading, spacing: 8) {
                MonthTotalsRow(MonthTotals(ledger))
                if let note = futureNote(ledger) {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            LedgerBudgetSection(
                status: store.budgetStatus(for: month),
                isMonthOverride: store.settings.hasOverride(for: month),
                onEdit: onEditBudget
            )
            if ledger.isEmpty {
                LedgerEmptyMonthCard(month: month, phase: ledger.phase)
                // 기록이 없는 달에도 가진 카드는 보여 준다 (누르면 카드 창)
                if !store.activePaymentMethods.isEmpty {
                    LedgerSpendingSection(ledger: ledger)
                }
            } else {
                if ledger.phase == .current {
                    LedgerTodayCard(ledger: ledger, onShowHistory: onShowHistory)
                }
                LedgerSpendingSection(ledger: ledger)
                if showsRecurring {
                    LedgerRecurringCard(month: month, items: store.recurringEntries(in: month), onManage: onManageRecurring)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .plainCards()
    }

    /// 아직 오지 않은 달의 금액이 무엇인지 알려 주는 한 줄. 지난달과 견주는 말은 분석에 있다 (`LedgerFlowChartCard`)
    private func futureNote(_ ledger: MonthLedger) -> String? {
        guard ledger.phase == .future, !ledger.isEmpty else { return nil }
        if ledger.pendingExpenseTotal == 0 {
            return "아직 미리 잡힌 지출이 없어요"
        }
        return month == store.currentMonth.next
            ? "다음 달에 이미 잡힌 금액이에요"
            : "고정 지출과 할부로 미리 잡힌 금액이에요"
    }

    /// 고정 지출·수입 카드가 보여 줄 것이 있는지 (지난 달에 아무것도 없었으면 빈 자리만 남지 않게)
    private var showsRecurring: Bool {
        if !store.recurringEntries(in: month).isEmpty { return true }
        return store.data.recurringRules.isEmpty && month >= store.currentMonth
    }
}
