import SwiftUI

// MARK: - Section

/// 1. 이번 달에 쓴 돈: "12월 지출" 금액과 수입, 바로 아래에 결제수단별 줄(작은 카드 + 이름 + 금액), 짧은 안내 몇 줄.
///
/// - 많이 쓴 순으로 넷까지. 다섯 곳이 넘으면 세 곳 + "그 외 N곳" (누르면 그 자리에서 펼친다).
/// - 첫 화면에서는 얼마 썼는지가 먼저라 카드 그림은 작게 두고, 큰 카드는 카드 창에서 보여 준다 (2026-12-26).
/// - 실적 목표가 있는 카드는 안 썼어도 나온다. 카드를 누르면 카드 창(`AppSheet.paymentMethod`).
/// - 예산은 여기에 넣지 않고 `LedgerBudgetSection` 에 따로 둔다 (사용자 요청 2026-12-26).
struct LedgerSpendingSection: View {
    private let ledger: MonthLedger
    private let insights: MonthInsights

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @State private var showsAllCards = false

    /// 접었을 때 보여 주는 줄 수
    private let rowLimit = 4

    /// - Parameters:
    ///   - ledger: 그 달 가계부
    ///   - insights: 지난달 비교 값
    init(ledger: MonthLedger, insights: MonthInsights) {
        self.ledger = ledger
        self.insights = insights
    }

    private var isFuture: Bool { ledger.phase == .future }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            summary
            let shares = self.shares
            if !shares.isEmpty {
                rows(shares)
                    .padding(.top, 12)
            }
            let lines = notes
            if !lines.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        line.withSymbolColumn(20)
                    }
                }
                .padding(.top, 14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Summary

    private var summary: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(summaryTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .shrinksOnlyIfNeeded(0.8)
            // 한 줄에 안 들어가면(큰 금액, 큰 글자) 수입이 아래로 내려간다
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    total
                    Spacer(minLength: 0)
                    income
                }
                VStack(alignment: .leading, spacing: 4) {
                    total
                    income
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var total: some View {
        AmountText(
            isFuture ? ledger.pendingExpenseTotal : ledger.expenseTotal,
            size: Theme.heroAmountSize,
            weight: .bold,
            minimumScale: 0.5
        )
    }

    private var income: some View {
        let amount = isFuture ? ledger.pendingIncomeTotal : ledger.incomeTotal
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(isFuture ? "예정 수입" : "수입")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .fixedSize()
            AmountText(
                amount,
                kind: .income,
                showsSign: amount > 0,
                size: 16,
                weight: .semibold,
                isPending: isFuture,
                color: amount > 0 ? nil : Theme.textSecondary
            )
        }
    }

    private var summaryTitle: String {
        let name = DateText.monthTitle(ledger.month, hidingYear: store.currentMonth.year)
        return isFuture ? name + " 예정 지출" : name + " 지출"
    }

    // MARK: Cards

    private func rows(_ shares: [LedgerCardShare]) -> some View {
        VStack(spacing: 0) {
            ForEach(shares) { share in
                button(share) {
                    LedgerCardRow(share: share)
                }
            }
        }
    }

    @ViewBuilder
    private func button<Label: View>(_ share: LedgerCardShare, @ViewBuilder label: () -> Label) -> some View {
        switch share.role {
        case .method(let method):
            Button {
                Haptics.selection()
                router.present(.paymentMethod(id: method.id, month: ledger.month))
            } label: {
                label()
            }
            .buttonStyle(SoftPressButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(share.spokenText)
            .accessibilityHint("두 번 탭하면 카드 창을 열어요")
            .accessibilityAddTraits(.isButton)
        case .noMethod:
            label()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(share.spokenText)
        case .others, .collapse:
            Button {
                withAnimation(Theme.smooth) {
                    showsAllCards.toggle()
                }
            } label: {
                label()
            }
            .buttonStyle(SoftPressButtonStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(share.spokenText)
            .accessibilityAddTraits(.isButton)
        }
    }

    private var shares: [LedgerCardShare] {
        var list = usedShares
        if list.isEmpty {
            // 아직 쓴 돈이 없는 달에는 가진 카드를 그대로 보여 준다
            list = store.activePaymentMethods.map { method in
                LedgerCardShare(id: method.id.uuidString, role: .method(method), name: LedgerCopy.methodName(method), amount: 0, share: 0)
            }
        }
        return LedgerCardShare.fitting(list, limit: rowLimit, showsAll: showsAllCards)
    }

    /// 이 달에 쓴 결제수단 (많이 쓴 순) + 실적 목표가 있는데 아직 안 쓴 카드.
    /// 다음 달 이후는 미리 잡힌 지출로 나눠 본다.
    private var usedShares: [LedgerCardShare] {
        let totals = isFuture ? ledger.paymentMethodTotals(includePending: true) : ledger.expenseByPaymentMethod
        var list: [LedgerCardShare] = []
        var seen = Set<UUID>()
        for total in totals where total.amount > 0 {
            let method = store.paymentMethod(total.paymentMethodID)
            if let id = total.paymentMethodID {
                seen.insert(id)
            }
            list.append(LedgerCardShare(
                id: total.id,
                role: method.map { LedgerCardShare.Role.method($0) } ?? .noMethod,
                name: LedgerCopy.methodName(method),
                amount: total.amount,
                share: total.share
            ))
        }
        for method in store.activeCards where (method.monthlyTarget ?? 0) > 0 && !seen.contains(method.id) {
            list.append(LedgerCardShare(
                id: method.id.uuidString,
                role: .method(method),
                name: LedgerCopy.methodName(method),
                amount: 0,
                share: 0
            ))
        }
        return list
    }

    // MARK: Notes

    private var notes: [LedgerComparisonLine] {
        [comparisonLine, pendingExpenseLine, pendingIncomeLine].compactMap { $0 }
    }

    /// 달의 위치(지난 달 / 이번 달 / 다음 달)마다 다른 한 줄 이야기.
    /// 비교할 전 달 기록이 없으면 아무 말도 하지 않는다
    /// ("지난달 기록이 없어서 비교는 다음 달부터…"는 필요 없다는 의견으로 뺐다, 사용자 요청 2026-12-08).
    private var comparisonLine: LedgerComparisonLine? {
        // 기록이 없는 달은 아래의 안내가 대신 말한다
        guard !ledger.isEmpty else { return nil }
        switch ledger.phase {
        case .future:
            return futureLine
        case .current, .past:
            guard insights.hasComparison, insights.lastMonthTotal > 0 else { return nil }
            return spendingComparison
        }
    }

    /// "지난달 이맘때보다 48,000원 덜 썼어요" / "10월보다 32,000원 더 썼어요"
    private var spendingComparison: LedgerComparisonLine {
        let phase = ledger.phase
        return LedgerComparisonLine.spending(
            difference: insights.differenceVsLastMonth,
            prefix: LedgerCopy.comparisonPrefix(of: ledger.month, phase: phase),
            sameText: LedgerCopy.sameAmountText(of: ledger.month, phase: phase, verb: "썼어요")
        )
    }

    private var futureLine: LedgerComparisonLine {
        if ledger.pendingExpenseTotal == 0 {
            return LedgerComparisonLine(text: "아직 미리 잡힌 지출이 없어요", symbol: "calendar")
        }
        let text = ledger.month == store.currentMonth.next
            ? "다음 달에 이미 잡힌 지출이에요"
            : "고정 지출과 할부로 미리 잡힌 지출이에요"
        return LedgerComparisonLine(text: text, symbol: "calendar.badge.clock")
    }

    /// 이번 달에 아직 나가지 않은 지출 (예정): "앞으로 17,000원이 더 나갈 예정이에요"
    private var pendingExpenseLine: LedgerComparisonLine? {
        guard ledger.phase == .current, ledger.pendingExpenseTotal > 0 else { return nil }
        return LedgerComparisonLine(
            leading: "앞으로 ",
            highlight: WonFormat.full(ledger.pendingExpenseTotal),
            trailing: "이 더 나갈 예정이에요",
            symbol: "clock",
            color: Theme.textPrimary,
            symbolColor: Theme.textSecondary
        )
    }

    /// "10일에 알바비 420,000원이 들어올 예정이에요"
    private var pendingIncomeLine: LedgerComparisonLine? {
        guard ledger.phase != .past else { return nil }
        let upcoming = ledger.entries
            .filter { $0.kind == .income && $0.isPending }
            .sorted { $0.date < $1.date }
        guard let first = upcoming.first else { return nil }
        let name = LedgerCopy.title(first.title, category: store.category(first.categoryID), kind: .income)
        let leading = String(first.day.day) + "일에 " + name + " "
        var trailing = ""
        if upcoming.count > 1 {
            trailing = " 외 " + String(upcoming.count - 1) + "건"
        }
        trailing += "이 들어올 예정이에요"
        return LedgerComparisonLine(
            leading: leading,
            highlight: WonFormat.full(first.amount),
            trailing: trailing,
            symbol: "arrow.down.circle",
            color: Theme.income,
            symbolColor: Theme.textSecondary
        )
    }
}

// MARK: - Card share

/// 결제수단 한 곳에서 쓴 돈
struct LedgerCardShare: Identifiable {
    enum Role {
        case method(PaymentMethod)
        /// 결제수단 없이 적은 지출
        case noMethod
        /// 자리가 모자라 묶은 "그 외 N곳" (누르면 펼친다)
        case others(count: Int)
        /// 펼친 뒤 맨 끝의 "접기"
        case collapse
    }

    let id: String
    let role: Role
    let name: String
    let amount: Won
    /// 그 달 지출에서 차지하는 비율 0...1
    let share: Double

    /// limit 곳이 넘으면 앞의 limit - 1 곳 + "그 외 N곳", 펼쳤으면 전부 + "접기".
    static func fitting(_ shares: [LedgerCardShare], limit: Int, showsAll: Bool) -> [LedgerCardShare] {
        guard shares.count > limit, limit > 1 else { return shares }
        if showsAll {
            return shares + [LedgerCardShare(id: "more", role: .collapse, name: "접기", amount: 0, share: 0)]
        }
        let shown = shares.prefix(limit - 1)
        let rest = shares.dropFirst(limit - 1)
        let others = LedgerCardShare(
            id: "more",
            role: .others(count: rest.count),
            name: "그 외 " + String(rest.count) + "곳",
            amount: rest.reduce(0) { $0 + $1.amount },
            share: rest.reduce(0) { $0 + $1.share }
        )
        return Array(shown) + [others]
    }

    var spokenText: String {
        if case .collapse = role { return "카드 접기" }
        var parts = [name]
        if case .method(let method) = role, method.isArchived {
            parts.append("보관됨")
        }
        parts.append(WonFormat.full(amount))
        if share > 0 {
            parts.append("지출의 " + WonFormat.percent(share))
        }
        return parts.joined(separator: ", ")
    }
}

// MARK: - Card views

/// 카테고리 아이콘과 같은 크기의 옅은 회색 동그라미 안에 작은 카드. 현금은 연한 초록 동그라미에 지폐.
/// 결제수단이 아닌 줄은 숫자나 화살표.
private struct LedgerCardTile: View {
    let share: LedgerCardShare

    var body: some View {
        mark
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.textSecondary)
            .frame(width: Theme.rowIconSize, height: Theme.rowIconSize)
            .background(isCash ? PaletteColor.green.iconFill : Theme.elevated, in: Circle())
    }

    private var isCash: Bool {
        if case .method(let method) = share.role { return method.isCash }
        return false
    }

    @ViewBuilder
    private var mark: some View {
        switch share.role {
        case .method(let method):
            if method.isCash {
                PaymentCardFace(method: method)
                    .frame(width: 25)
            } else {
                PaymentMethodIcon(method: method, size: 25)
            }
        case .noMethod:
            Image(systemName: "questionmark")
        case .others(let count):
            Text(verbatim: "+" + String(count))
        case .collapse:
            Image(systemName: "chevron.up")
        }
    }
}

/// 작은 카드, 이름, 오른쪽 끝에 금액
private struct LedgerCardRow: View {
    let share: LedgerCardShare

    private var hasAmount: Bool {
        if case .collapse = share.role { return false }
        return true
    }

    var body: some View {
        HStack(spacing: 12) {
            LedgerCardTile(share: share)
            Text(share.name)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(hasAmount ? Theme.textPrimary : Theme.textSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if hasAmount {
                AmountText(share.amount, size: 16, weight: .semibold)
                    .layoutPriority(1)
            }
        }
        .padding(.vertical, 6)
        .frame(minHeight: 50)
        .contentShape(Rectangle())
    }
}
