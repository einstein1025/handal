import SwiftUI

// MARK: - Section

/// 1. 이번 달에 쓴 돈: "12월 지출" 금액과 수입, 바로 아래에 결제수단별 카드(카드 그림 + 이름 + 금액), 짧은 안내 몇 줄.
///
/// - 카드는 많이 쓴 순으로 한 줄에 넷까지. 다섯 곳이 넘으면 세 곳 + "그 외 N곳" (누르면 그 자리에서 펼친다).
/// - 실적 목표가 있는 카드는 안 썼어도 나온다. 카드를 누르면 카드 창(`AppSheet.paymentMethod`).
/// - 예산은 여기에 넣지 않고 `LedgerBudgetSection` 에 따로 둔다 (사용자 요청 2026-12-26).
struct LedgerSpendingSection: View {
    private let ledger: MonthLedger
    private let insights: MonthInsights

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsAllCards = false
    @State private var hasAppeared = false

    /// 접었을 때 보여 주는 칸 수이자 한 줄에 놓는 카드 수
    private let columnCount = 4
    private let columnSpacing: CGFloat = 12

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
                cards(shares)
                    .padding(.top, 20)
            }
            let lines = notes
            if !lines.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        line.withSymbolColumn(20)
                    }
                }
                .padding(.top, 20)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            hasAppeared = true
        }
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

    @ViewBuilder
    private func cards(_ shares: [LedgerCardShare]) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            // 아주 큰 글자: 카드를 작게 하고 이름과 금액이 가로를 다 쓰게 한 줄에 하나씩
            VStack(spacing: 14) {
                ForEach(shares) { share in
                    button(share) {
                        LedgerCardRow(share: share, cardWidth: 34, amountSize: 17)
                    }
                }
            }
        } else if shares.count == 1, let only = shares.first {
            button(only) {
                LedgerCardRow(share: only, cardWidth: 72, amountSize: 20)
            }
        } else {
            grid(shares)
        }
    }

    private func grid(_ shares: [LedgerCardShare]) -> some View {
        let columns = min(columnCount, shares.count)
        let amountSize = LedgerCardShare.amountSize(largest: shares.map(\.amount).max() ?? 0, columns: columns)
        return VStack(alignment: .leading, spacing: 20) {
            ForEach(Array(stride(from: 0, to: shares.count, by: columns)), id: \.self) { start in
                HStack(alignment: .top, spacing: columnSpacing) {
                    ForEach(start..<(start + columns), id: \.self) { index in
                        if index < shares.count {
                            button(shares[index]) {
                                LedgerCardTile(share: shares[index], amountSize: amountSize)
                            }
                            .offset(y: hasAppeared ? 0 : 26)
                            .opacity(hasAppeared ? 1 : 0)
                            .animation(appearAnimation(index: index), value: hasAppeared)
                        } else {
                            Color.clear.frame(height: 1)
                        }
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// 처음 보일 때 카드가 왼쪽부터 차례로 올라온다
    private func appearAnimation(index: Int) -> Animation? {
        reduceMotion ? nil : Animation.spring(response: 0.42, dampingFraction: 0.8).delay(Double(index) * 0.05)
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
            .buttonStyle(SoftPressButtonStyle(scale: 0.95))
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
            .buttonStyle(SoftPressButtonStyle(scale: 0.95))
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
        return LedgerCardShare.fitting(list, limit: columnCount, showsAll: showsAllCards)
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

    /// 카드 아래 금액의 글자 크기. 한 줄의 금액이 서로 다른 크기로 줄지 않게 가장 큰 금액에 맞춰 함께 정한다.
    static func amountSize(largest: Won, columns: Int) -> CGFloat {
        if columns <= 3 {
            return largest >= 10_000_000 ? 15 : 17
        }
        if largest >= 1_000_000 { return 13.5 }
        return largest >= 100_000 ? 15 : 16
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

/// 카드 그림. 결제수단이 아닌 칸은 회색 빈 카드에 숫자나 화살표를 적는다.
private struct LedgerCardPicture: View {
    let share: LedgerCardShare

    var body: some View {
        switch share.role {
        case .method(let method):
            PaymentCardFace(method: method)
        case .noMethod:
            blank { Image(systemName: "questionmark") }
        case .others(let count):
            blank { Text(verbatim: "+" + String(count)) }
        case .collapse:
            blank { Image(systemName: "chevron.up") }
        }
    }

    private func blank<Mark: View>(@ViewBuilder mark: () -> Mark) -> some View {
        CardOutline()
            .fill(Theme.elevated)
            .aspectRatio(CardPrint.aspectRatio, contentMode: .fit)
            .overlay {
                mark()
                    .font(.headline)
                    .foregroundStyle(Theme.textSecondary)
            }
    }
}

/// 세로 카드 아래에 이름과 금액
private struct LedgerCardTile: View {
    let share: LedgerCardShare
    let amountSize: CGFloat

    private var hasAmount: Bool {
        if case .collapse = share.role { return false }
        return true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            LedgerCardPicture(share: share)
                .frame(maxWidth: 118, alignment: .leading)
                .padding(.bottom, 8)
            Text(share.name)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
                .shrinksOnlyIfNeeded(0.8)
            if hasAmount {
                AmountText(share.amount, size: amountSize, weight: .bold, minimumScale: 0.6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// 카드 옆에 이름과 금액 (카드가 하나뿐이거나 글자가 아주 클 때)
private struct LedgerCardRow: View {
    let share: LedgerCardShare
    let cardWidth: CGFloat
    let amountSize: CGFloat

    private var hasAmount: Bool {
        if case .collapse = share.role { return false }
        return true
    }

    var body: some View {
        HStack(spacing: 16) {
            LedgerCardPicture(share: share)
                .frame(width: cardWidth)
            VStack(alignment: .leading, spacing: 2) {
                Text(share.name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                if hasAmount {
                    AmountText(share.amount, size: amountSize, weight: .bold, minimumScale: 0.5)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}
