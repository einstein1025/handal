import SwiftUI

// MARK: - Hero

/// 1. 히어로: "12월 지출" + 큰 금액 + 결제수단별 금액(아빠카드 얼마, 내카드 얼마) + 지난달 비교,
/// 아래에 수입과 들어올 예정인 돈.
struct LedgerHeroCard: View {
    private let ledger: MonthLedger
    private let insights: MonthInsights

    @Environment(AppStore.self) private var store

    init(ledger: MonthLedger, insights: MonthInsights) {
        self.ledger = ledger
        self.insights = insights
    }

    private var isFuture: Bool { ledger.phase == .future }

    var body: some View {
        Card(spacing: 16) {
            spendingSection
            InsetHairline()
            incomeSection
        }
    }

    // MARK: Spending

    private var spendingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(heroTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                AmountText(
                    isFuture ? ledger.pendingExpenseTotal : ledger.expenseTotal,
                    size: Theme.heroAmountSize,
                    weight: .bold,
                    minimumScale: 0.5
                )
                .layoutPriority(1)
            }
            let shares = methodShares
            if !shares.isEmpty {
                methodBreakdown(shares)
                    .padding(.vertical, 4)
            }
            comparisonLine
            if let pendingLine = pendingExpenseLine {
                pendingLine
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var heroTitle: String {
        let name = DateText.monthTitle(ledger.month, hidingYear: store.currentMonth.year)
        return isFuture ? name + " 예정 지출" : name + " 지출"
    }

    // MARK: By payment method

    /// 큰 금액 바로 아래 결제수단별 금액 ("아빠카드 412,000원", "내카드 230,000원").
    /// 큰 순으로 4곳까지 보여 주고, 더 많으면 3곳 + "그 외 N곳".
    private var methodShares: [LedgerHeroMethodShare] {
        let totals = (isFuture ? ledger.paymentMethodTotals(includePending: true) : ledger.expenseByPaymentMethod)
            .filter { $0.amount > 0 }
        let maxRows = 4
        let shown = totals.count > maxRows ? Array(totals.prefix(maxRows - 1)) : totals
        var shares = shown.map { total -> LedgerHeroMethodShare in
            let method = store.paymentMethod(total.paymentMethodID)
            return LedgerHeroMethodShare(
                id: total.id,
                method: method,
                name: LedgerCopy.methodName(method),
                amount: total.amount,
                isOthers: false
            )
        }
        if totals.count > shown.count {
            let rest = totals.dropFirst(shown.count)
            shares.append(LedgerHeroMethodShare(
                id: "others",
                method: nil,
                name: "그 외 " + String(rest.count) + "곳",
                amount: rest.reduce(0) { $0 + $1.amount },
                isOthers: true
            ))
        }
        return shares
    }

    private func methodBreakdown(_ shares: [LedgerHeroMethodShare]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(shares) { share in
                HStack(spacing: 10) {
                    methodIcon(share)
                        .frame(width: 26)
                    Text(share.name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 8)
                    AmountText(share.amount, size: 16, weight: .semibold, isPending: isFuture, keepsSize: true)
                        .layoutPriority(1)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private func methodIcon(_ share: LedgerHeroMethodShare) -> some View {
        if share.isOthers {
            Image(systemName: "ellipsis")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Theme.textTertiary)
        } else {
            PaymentMethodIcon(method: share.method, size: 24)
        }
    }

    /// 달의 위치(지난 달 / 이번 달 / 다음 달)마다 다른 한 줄 이야기
    private var comparisonLine: LedgerComparisonLine {
        switch ledger.phase {
        case .future:
            return futureLine
        case .current:
            if ledger.isEmpty {
                return LedgerComparisonLine(text: "기록을 시작하면 지난달과 비교해 드려요", symbol: "sparkles")
            }
            if !insights.hasComparison {
                return LedgerComparisonLine(text: "아직 이번 달 지출이 없어요", symbol: "leaf")
            }
            if insights.lastMonthTotal == 0 {
                return LedgerComparisonLine(text: "지난달 기록이 없어서 비교는 다음 달부터 해 드릴게요")
            }
            return spendingComparison
        case .past:
            if !insights.hasComparison {
                return LedgerComparisonLine(text: DateText.monthShort(ledger.month) + "엔 지출이 없었어요")
            }
            if insights.lastMonthTotal == 0 {
                let previousName = DateText.monthShort(ledger.month.previous)
                return LedgerComparisonLine(text: previousName + " 기록이 없어서 비교할 수 없어요")
            }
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

    // MARK: Income

    private var incomeSection: some View {
        let amount = isFuture ? ledger.pendingIncomeTotal : ledger.incomeTotal
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(isFuture ? "예정 수입" : "수입")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                AmountText(
                    amount,
                    kind: .income,
                    showsSign: amount > 0,
                    size: 17,
                    weight: .semibold,
                    isPending: isFuture,
                    color: amount > 0 ? nil : Theme.textSecondary
                )
                .layoutPriority(1)
            }
            .accessibilityElement(children: .combine)
            if let line = pendingIncomeLine {
                line
            }
        }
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

/// 히어로의 결제수단별 금액 한 줄
private struct LedgerHeroMethodShare: Identifiable {
    let id: String
    /// nil = 결제수단 없음 (또는 "그 외" 묶음)
    let method: PaymentMethod?
    let name: String
    let amount: Won
    /// 4곳이 넘을 때 나머지를 묶은 "그 외 N곳" 줄
    let isOthers: Bool
}

// MARK: - Budget

/// 2. 예산: 남은 예산(크게), 사용률, 진행 막대(쓴 돈 + 옅은 예정 지출 + 오늘까지 적정 속도 눈금),
/// 속도별 상태 문장, 예정 지출 안내. 예산이 없으면 "예산 정하기" 안내.
struct LedgerBudgetCard: View {
    private let status: BudgetStatus
    private let isMonthOverride: Bool
    private let onEdit: () -> Void

    /// - Parameters:
    ///   - status: 그 달 예산 상태
    ///   - isMonthOverride: 그 달만 따로 정한 예산인지 (머리글에 알려 준다)
    ///   - onEdit: "예산 정하기" / "수정"
    init(status: BudgetStatus, isMonthOverride: Bool = false, onEdit: @escaping () -> Void) {
        self.status = status
        self.isMonthOverride = isMonthOverride
        self.onEdit = onEdit
    }

    var body: some View {
        if status.hasBudget {
            budgetCard
        } else {
            setupCard
        }
    }

    // MARK: No budget

    private var setupCard: some View {
        Card(spacing: 18) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "target")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 44, height: 44)
                    .background(Theme.accentSoft, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(setupTitle)
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("예산을 정하면 남은 돈과 하루에 쓸 수 있는 돈을 알려 드려요")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            Button(action: onEdit) {
                Text("예산 정하기")
            }
            .buttonStyle(FilledActionButtonStyle(isProminent: false))
        }
    }

    private var setupTitle: String {
        switch status.phase {
        case .current: return "이번 달 예산을 정해 볼까요?"
        case .past, .future: return DateText.monthShort(status.month) + " 예산을 정해 볼까요?"
        }
    }

    // MARK: Budget

    private var isOver: Bool { status.spent > status.budget }

    /// 예정 지출을 막대에 옅게 이어 그릴지 (지난 달은 예정이 없다)
    private var showsPendingSegment: Bool {
        status.phase != .past && status.pendingExpense > 0
    }

    private var budgetCard: some View {
        Card(spacing: 14) {
            CardHeader(
                title: "예산",
                subtitle: isMonthOverride ? DateText.monthShort(status.month) + "만 따로 정했어요" : nil,
                trailingText: WonFormat.full(status.budget),
                actionTitle: "수정",
                action: onEdit
            )
            figuresRow
            VStack(alignment: .leading, spacing: 10) {
                budgetBar
                    .padding(.vertical, 4)
                if hasScaleLegend {
                    scaleRow
                }
            }
            statusCallout
            if let note = pendingNote {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var figuresRow: some View {
        HStack(alignment: .lastTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(remainingLabel)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                AmountText(
                    isOver ? status.overAmount : status.remaining,
                    size: 26,
                    weight: .bold,
                    color: isOver ? Theme.danger : nil,
                    minimumScale: 0.5
                )
            }
            .layoutPriority(1)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(usageLabel)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                Text(verbatim: String(usagePercent) + "%")
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(usageColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.numericText(value: Double(usagePercent)))
            }
            .fixedSize()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(usageAccessibilityText)
        }
    }

    private var remainingLabel: String {
        if isOver { return status.phase == .past ? "더 쓴 금액" : "넘은 금액" }
        return status.phase == .past ? "남긴 돈" : "남은 예산"
    }

    /// 다음 달 이후는 미리 잡힌 지출의 비율을 보여 준다
    private var usageLabel: String {
        status.phase == .future ? "예정" : "사용"
    }

    private var usagePercent: Int {
        guard status.phase == .future else { return status.percentUsed }
        let value = status.progressIncludingPending * 100
        guard value.isFinite else { return 0 }
        return Int(value.rounded())
    }

    private var usageColor: Color {
        if isOver { return Theme.danger }
        if status.paceState == .fast { return Theme.warningText }
        return Theme.textPrimary
    }

    private var usageAccessibilityText: String {
        let percent = String(usagePercent) + "%"
        if status.phase == .future {
            return "예산의 " + percent + "가 미리 잡혀 있어요"
        }
        return "예산의 " + percent + " 사용"
    }

    // MARK: Bar

    /// 쓴 돈(진하게) 뒤에 예정 지출(옅게)을 이어 그린다.
    private var budgetBar: some View {
        ZStack {
            if showsPendingSegment {
                ProgressBar(
                    progress: status.progressIncludingPending,
                    tint: pendingTint,
                    height: 10
                )
                .accessibilityHidden(true)
            }
            ProgressBar(
                progress: status.progress,
                tint: barTint,
                marker: status.phase == .current ? status.expectedPace : nil,
                height: 10,
                trackColor: showsPendingSegment ? Color.clear : Theme.track
            )
            .accessibilityLabel("예산 사용률")
        }
    }

    private var barTint: Color {
        switch status.paceState {
        case .over: return Theme.danger
        case .fast: return Theme.warning
        case .noBudget, .comfortable, .onTrack: return Theme.accent
        }
    }

    private var pendingTint: Color {
        barTint.opacity(0.32)
    }

    /// 다음 달 이후인데 잡힌 지출도 없으면 범례에 보여 줄 게 없다
    private var hasScaleLegend: Bool {
        status.phase != .future || showsPendingSegment
    }

    /// 막대 아래 범례: ■ 쓴 돈 652,300원  ■ 예정 17,000원  | 오늘까지 적정 속도.
    /// 좁거나 글자가 크면 두 줄, 세 줄로 내려간다 (금액이 잘리지 않게).
    private var scaleRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                spentLegend
                pendingLegend
                Spacer(minLength: 8)
                paceLegend
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) {
                    spentLegend
                    pendingLegend
                }
                paceLegend
            }
            VStack(alignment: .leading, spacing: 6) {
                spentLegend
                pendingLegend
                paceLegend
            }
        }
    }

    @ViewBuilder
    private var spentLegend: some View {
        if status.phase != .future {
            legendItem(color: barTint, text: "쓴 돈 " + WonFormat.full(status.spent))
        }
    }

    @ViewBuilder
    private var pendingLegend: some View {
        if showsPendingSegment {
            legendItem(color: pendingTint, text: "예정 " + WonFormat.full(status.pendingExpense))
        }
    }

    @ViewBuilder
    private var paceLegend: some View {
        if status.phase == .current {
            HStack(spacing: 5) {
                Capsule()
                    .fill(Theme.textPrimary.opacity(0.6))
                    .frame(width: 2, height: 11)
                Text("오늘까지 적정 속도")
                    .font(.caption)
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
            }
            .fixedSize()
            .accessibilityHidden(true)
        }
    }

    private func legendItem(color: Color, text: String) -> some View {
        HStack(spacing: 6) {
            Capsule()
                .fill(color)
                .frame(width: 10, height: 6)
                .accessibilityHidden(true)
            Text(verbatim: text)
                .font(.footnote.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Status

    @ViewBuilder
    private var statusCallout: some View {
        let message = statusMessage
        NoticeCallout(message.text, systemImage: message.symbol, tone: message.tone)
    }

    // 문장은 먼저 String 으로 만들어 두고 튜플에 넣는다 (긴 + 연결과 암시적 멤버를 한 식에 섞지 않게).
    private var statusMessage: (text: String, symbol: String, tone: NoticeCallout.Tone) {
        if status.paceState == .over {
            return overMessage
        }
        switch status.phase {
        case .past:
            return pastMessage
        case .future:
            return futureMessage
        case .current:
            return currentMessage
        }
    }

    /// 이미 넘음: 지난 달은 결과로, 이번 달은 남은 날의 조언까지
    private var overMessage: (text: String, symbol: String, tone: NoticeCallout.Tone) {
        let over = WonFormat.full(status.overAmount)
        switch status.phase {
        case .past:
            let text: String = "예산보다 " + over + " 더 썼어요"
            return (text, "exclamationmark.triangle.fill", NoticeCallout.Tone.danger)
        case .current:
            var advice = "오늘은 지출을 쉬어 가요"
            if status.daysLeft > 1 {
                let days = String(status.daysLeft)
                advice = "남은 " + days + "일은 꼭 필요한 곳에만 써 봐요"
            }
            let text: String = "예산을 " + over + " 넘었어요. " + advice
            return (text, "exclamationmark.triangle.fill", NoticeCallout.Tone.danger)
        case .future:
            let text: String = "예산을 " + over + " 넘었어요"
            return (text, "exclamationmark.triangle.fill", NoticeCallout.Tone.danger)
        }
    }

    private var pastMessage: (text: String, symbol: String, tone: NoticeCallout.Tone) {
        if status.spent == 0 {
            let text: String = DateText.monthShort(status.month) + "엔 기록된 지출이 없어요. 예산을 그대로 남겼어요"
            return (text, "leaf.fill", NoticeCallout.Tone.neutral)
        }
        if status.remaining == 0 {
            return ("예산을 딱 맞춰 다 썼어요", "checkmark.circle.fill", NoticeCallout.Tone.accent)
        }
        let left = WonFormat.full(status.remaining)
        if status.paceState == .comfortable {
            let text: String = "예산 안에서 여유 있게 썼어요. " + left + "을 남겼어요"
            return (text, "checkmark.seal.fill", NoticeCallout.Tone.success)
        }
        let text: String = "예산에 맞춰 잘 썼어요. " + left + "을 남겼어요"
        return (text, "checkmark.circle.fill", NoticeCallout.Tone.accent)
    }

    private var futureMessage: (text: String, symbol: String, tone: NoticeCallout.Tone) {
        if status.pendingExpense > status.budget {
            let over = WonFormat.full(status.pendingExpense - status.budget)
            let text: String = "미리 잡힌 지출만으로 예산을 " + over + " 넘어요"
            return (text, "exclamationmark.circle.fill", NoticeCallout.Tone.warning)
        }
        if status.pendingExpense > 0 {
            let pending = WonFormat.full(status.pendingExpense)
            let left = WonFormat.full(status.remainingAfterPending)
            let text: String = "미리 잡힌 지출 " + pending + "을 빼면 " + left + "을 쓸 수 있어요"
            return (text, "calendar.badge.clock", NoticeCallout.Tone.neutral)
        }
        return ("아직 잡힌 지출이 없어요. 한 달 예산을 그대로 쓸 수 있어요", "calendar", NoticeCallout.Tone.neutral)
    }

    private var currentMessage: (text: String, symbol: String, tone: NoticeCallout.Tone) {
        let daily = WonFormat.full(status.dailyAllowance)
        let isLastDay = status.daysLeft <= 1
        switch status.paceState {
        case .fast:
            if status.remainingAfterPending < 0 {
                let over = WonFormat.full(-status.remainingAfterPending)
                let text: String = "예정 지출까지 더하면 예산을 " + over + " 넘어요. 조금만 아껴 볼까요?"
                return (text, "exclamationmark.circle.fill", NoticeCallout.Tone.warning)
            }
            // 월말 예측 금액은 말하지 않는다. 지금까지 쓴 비율(또는 예정 지출 포함 비율)과
            // 남은 날 기준 금액만 알려 준다.
            let used: String
            if status.progress >= status.expectedPace {
                used = "벌써 예산의 " + String(status.percentUsed) + "%를 썼어요. "
            } else {
                // 쓴 속도는 괜찮은데 미리 잡힌 지출 때문에 빠듯한 경우
                used = "예정 지출까지 더하면 예산의 " + String(status.percentIncludingPending) + "%예요. "
            }
            var advice = "조금만 아껴 볼까요?"
            if status.dailyAllowance > 0 {
                advice = isLastDay
                    ? "오늘은 " + daily + " 안으로 써 볼까요?"
                    : "남은 날은 하루 " + daily + " 안으로 써 볼까요?"
            }
            return (used + advice, "exclamationmark.circle.fill", NoticeCallout.Tone.warning)
        case .comfortable:
            var text = "여유 있게 쓰고 있어요. 하루 " + daily + "까지 써도 괜찮아요"
            if isLastDay {
                text = "여유 있게 썼어요. 오늘은 " + daily + "까지 써도 괜찮아요"
            }
            return (text, "leaf.fill", NoticeCallout.Tone.success)
        case .onTrack, .noBudget, .over:
            if status.dailyAllowance <= 0 {
                return ("남은 예산을 다 썼어요. 이번 달은 지출을 쉬어 가요", "pause.circle.fill", NoticeCallout.Tone.warning)
            }
            var text = "하루 " + daily + "씩 쓰면 딱 맞아요"
            if isLastDay {
                text = "오늘 " + daily + "까지 쓰면 예산에 딱 맞아요"
            }
            return (text, "checkmark.circle.fill", NoticeCallout.Tone.accent)
        }
    }

    /// "예정 지출 17,000원 포함하면 330,700원 남아요"
    private var pendingNote: String? {
        guard status.phase == .current, status.pendingExpense > 0, status.remainingAfterPending >= 0, !isOver else { return nil }
        let pending = WonFormat.full(status.pendingExpense)
        let left = WonFormat.full(status.remainingAfterPending)
        return "예정 지출 " + pending + " 포함하면 " + left + " 남아요"
    }
}
