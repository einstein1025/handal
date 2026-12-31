import SwiftUI

// MARK: - MonthBar

/// 캘린더와 가계부의 맨 윗줄: ‹ 2026년 12월 › 알약, 검색, 노란 +.
/// 두 탭이 이 한 벌을 함께 써서 자리와 크기가 똑같다 (사용자가 만든 그림, "정보 배치의 통일성", 2026-12-31).
/// 달 이름을 누르면 달 고르기가 열린다. 거기 "이번 달"이 있어서 따로 돌아가는 단추는 두지 않는다.
///
///     MonthBar(month: monthBinding, onTitleTap: { showsMonthPicker = true }) { kind in
///         router.quickAdd(kind)
///     }
struct MonthBar: View {
    @Binding private var month: MonthKey
    private let dayTitle: String?
    private let onTitleTap: () -> Void
    private let onAdd: (QuickAddKind) -> Void

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router

    /// - Parameters:
    ///   - month: 보여 주는 달. 앞뒤로 120달까지 간다
    ///   - dayTitle: + 로 적으면 들어가는 날의 이름 (캘린더에서 고른 날). nil 이면 적지 않는다
    ///   - onTitleTap: 달 이름을 눌렀을 때
    ///   - onAdd: + 메뉴에서 골랐을 때
    init(
        month: Binding<MonthKey>,
        dayTitle: String? = nil,
        onTitleTap: @escaping () -> Void,
        onAdd: @escaping (QuickAddKind) -> Void
    ) {
        self._month = month
        self.dayTitle = dayTitle
        self.onTitleTap = onTitleTap
        self.onAdd = onAdd
    }

    private var bounds: ClosedRange<MonthKey> {
        let current = store.currentMonth
        return current.adding(months: -120)...current.adding(months: 120)
    }

    var body: some View {
        HStack(spacing: 0) {
            MonthSwitcher(month: $month, bounds: bounds, givesFeedback: false, onTitleTap: onTitleTap)
                .padding(.trailing, 5)
            GlyphCircleButton("magnifyingglass", label: "검색", style: .header) {
                router.present(.search)
            }
            HeaderAddButton(dayTitle: dayTitle, onSelect: onAdd)
        }
        .padding(.leading, 20)
        // 원(34)이 눌리는 자리(44)의 가운데에 있어서, 보이는 오른쪽 끝이 본문의 끝(20)에 맞는다
        .padding(.trailing, 15)
        .padding(.top, 4)
    }
}

// MARK: - MonthTotalsRow

/// 그 달의 수입(왼쪽)과 지출(가운데부터). 이름도 금액도 둘의 크기가 똑같다.
/// 캘린더와 가계부 요약이 같은 자리에 같은 모양으로 쓴다 (사용자 요청 2026-12-31: "그냥 지출하고 수입으로 쓰고, 둘의 크기를 맞춰").
///
///     MonthTotalsRow(MonthTotals(store.ledger(for: month)))
struct MonthTotalsRow: View {
    private let totals: MonthTotals
    private let size: CGFloat

    /// - Parameter size: 금액 글자 크기. 화면 맨 위는 기본값, 화면 안의 구역은 `Theme.sectionAmountSize`
    init(_ totals: MonthTotals, size: CGFloat = Theme.heroAmountSize) {
        self.totals = totals
        self.size = size
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            column(.income, amount: totals.income)
            column(.expense, amount: totals.expense)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(totals.spokenText)
    }

    private func column(_ kind: TransactionKind, amount: Won) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(kind.displayName)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            AmountText(
                amount,
                kind: kind,
                showsSign: true,
                size: size,
                weight: .bold,
                isPending: totals.isPending,
                color: amount == 0 ? Theme.textTertiary : nil,
                minimumScale: 0.5
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 한 달의 수입과 지출. 다음 달 이후는 미리 잡힌 금액이고, 옅은 색으로 보인다
struct MonthTotals: Equatable {
    let income: Won
    let expense: Won
    let isPending: Bool

    init(income: Won, expense: Won, isPending: Bool = false) {
        self.income = income
        self.expense = expense
        self.isPending = isPending
    }

    init(_ ledger: MonthLedger) {
        let isFuture = ledger.phase == .future
        self.init(
            income: isFuture ? ledger.pendingIncomeTotal : ledger.incomeTotal,
            expense: isFuture ? ledger.pendingExpenseTotal : ledger.expenseTotal,
            isPending: isFuture
        )
    }

    /// VoiceOver 가 읽는 말: "수입 298,500원, 지출 1,087,290원"
    var spokenText: String {
        let prefix = isPending ? "예정 " : ""
        return prefix + "수입 " + WonFormat.full(income) + ", " + prefix + "지출 " + WonFormat.full(expense)
    }
}
