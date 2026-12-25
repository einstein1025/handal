import SwiftUI

// MARK: - Section

/// 1. 지갑: "12월 지출"과 수입, 결제수단별 그림 카드가 꽂힌 지갑, 앞주머니에 남은 예산, 아래에 짧은 안내 몇 줄.
///
/// - 카드를 누르면 카드 창(`AppSheet.paymentMethod`), 앞주머니를 누르면 예산 정하기.
/// - 카드 순서는 많이 쓴 순. 실적 목표가 있는 카드는 안 썼어도 꽂혀 있다. 6장이 넘으면 "그 외 N곳"으로 묶는다.
/// - 안내 줄: 예산 상태, 지난달 비교, 더 나갈 돈, 들어올 돈.
struct LedgerWalletSection: View {
    private let ledger: MonthLedger
    private let insights: MonthInsights
    private let status: BudgetStatus
    private let isMonthOverride: Bool
    private let onEditBudget: () -> Void

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showsAllCards = false

    /// 지갑에 한 번에 꽂아 두는 카드 수
    private let cardLimit = 5
    /// 오리가 앉는 자리 (금액 글자가 오리와 겹치지 않게 비워 둔다)
    private let duckSpace: CGFloat = 118

    /// - Parameters:
    ///   - ledger: 그 달 가계부
    ///   - insights: 지난달 비교 값
    ///   - status: 그 달 예산 상태
    ///   - isMonthOverride: 그 달만 따로 정한 예산인지
    ///   - onEditBudget: 앞주머니를 눌렀을 때
    init(
        ledger: MonthLedger,
        insights: MonthInsights,
        status: BudgetStatus,
        isMonthOverride: Bool,
        onEditBudget: @escaping () -> Void
    ) {
        self.ledger = ledger
        self.insights = insights
        self.status = status
        self.isMonthOverride = isMonthOverride
        self.onEditBudget = onEditBudget
    }

    private var isFuture: Bool { ledger.phase == .future }
    /// 아주 큰 글자에서는 금액이 가로를 다 써야 해서 오리를 쉬게 한다
    private var showsDuck: Bool { !dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            summary
                .padding(.trailing, showsDuck ? duckSpace : 0)
            LedgerWallet(
                strips: strips,
                status: status,
                isMonthOverride: isMonthOverride,
                showsDuck: showsDuck,
                onOpenCard: { id in
                    router.present(.paymentMethod(id: id, month: ledger.month))
                },
                onToggleAll: {
                    withAnimation(Theme.smooth) {
                        showsAllCards.toggle()
                    }
                },
                onEditBudget: onEditBudget
            )
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(.top, 16)
            // 지갑은 글자 줄보다 조금 넓게 (화면 끝에서 12)
            .padding(.horizontal, -8)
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
    }

    // MARK: Summary

    private var summary: some View {
        let income = isFuture ? ledger.pendingIncomeTotal : ledger.incomeTotal
        return VStack(alignment: .leading, spacing: 2) {
            Text(summaryTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .shrinksOnlyIfNeeded(0.8)
            AmountText(
                isFuture ? ledger.pendingExpenseTotal : ledger.expenseTotal,
                size: Theme.heroAmountSize,
                weight: .bold,
                minimumScale: 0.5
            )
            .layoutPriority(1)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(isFuture ? "예정 수입" : "수입")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .fixedSize()
                AmountText(
                    income,
                    kind: .income,
                    showsSign: income > 0,
                    size: 16,
                    weight: .semibold,
                    isPending: isFuture,
                    color: income > 0 ? nil : Theme.textSecondary
                )
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var summaryTitle: String {
        let name = DateText.monthTitle(ledger.month, hidingYear: store.currentMonth.year)
        return isFuture ? name + " 예정 지출" : name + " 지출"
    }

    // MARK: Cards in the wallet

    private var strips: [LedgerWalletStrip] {
        var list = usedStrips
        if list.isEmpty {
            // 아직 쓴 돈이 없는 달에는 가진 카드를 꽂아 둔다
            list = store.activePaymentMethods.map { method in
                LedgerWalletStrip(id: method.id.uuidString, role: .method(method), name: LedgerCopy.methodName(method), amount: 0, share: 0)
            }
        }
        return LedgerWalletStrip.fitting(list, limit: cardLimit, showsAll: showsAllCards)
    }

    /// 이 달에 쓴 결제수단 (많이 쓴 순) + 실적 목표가 있는데 아직 안 쓴 카드.
    /// 다음 달 이후는 미리 잡힌 지출로 나눠 본다.
    private var usedStrips: [LedgerWalletStrip] {
        let totals = isFuture ? ledger.paymentMethodTotals(includePending: true) : ledger.expenseByPaymentMethod
        var list: [LedgerWalletStrip] = []
        var seen = Set<UUID>()
        for total in totals where total.amount > 0 {
            let method = store.paymentMethod(total.paymentMethodID)
            if let id = total.paymentMethodID {
                seen.insert(id)
            }
            list.append(LedgerWalletStrip(
                id: total.id,
                role: method.map { LedgerWalletStrip.Role.method($0) } ?? .noMethod,
                name: LedgerCopy.methodName(method),
                amount: total.amount,
                share: total.share
            ))
        }
        for method in store.activeCards where (method.monthlyTarget ?? 0) > 0 && !seen.contains(method.id) {
            list.append(LedgerWalletStrip(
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
        [LedgerBudgetNote.line(for: status), comparisonLine, pendingExpenseLine, pendingIncomeLine].compactMap { $0 }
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

// MARK: - Strip model

/// 지갑에 꽂힌 카드 한 장
struct LedgerWalletStrip: Identifiable {
    enum Role {
        case method(PaymentMethod)
        /// 결제수단 없이 적은 지출
        case noMethod
        /// 다 안 들어가는 카드를 묶은 "그 외 N곳" (누르면 펼친다)
        case others
        /// 펼친 뒤 맨 아래의 "접기"
        case collapse
    }

    let id: String
    let role: Role
    let name: String
    let amount: Won
    /// 그 달 지출에서 차지하는 비율 0...1
    let share: Double

    var method: PaymentMethod? {
        if case .method(let method) = role { return method }
        return nil
    }

    /// 지갑에 들어갈 만큼만 남긴다. limit 장이 넘으면 앞의 limit - 1 장 + "그 외 N곳", 펼쳤으면 전부 + "접기".
    static func fitting(_ strips: [LedgerWalletStrip], limit: Int, showsAll: Bool) -> [LedgerWalletStrip] {
        guard strips.count > limit, limit > 1 else { return strips }
        if showsAll {
            return strips + [LedgerWalletStrip(id: "more", role: .collapse, name: "접기", amount: 0, share: 0)]
        }
        let shown = strips.prefix(limit - 1)
        let rest = strips.dropFirst(limit - 1)
        let others = LedgerWalletStrip(
            id: "more",
            role: .others,
            name: "그 외 " + String(rest.count) + "곳",
            amount: rest.reduce(0) { $0 + $1.amount },
            share: rest.reduce(0) { $0 + $1.share }
        )
        return Array(shown) + [others]
    }
}

/// 앞주머니의 바느질 칸: 남은 예산(노랑), 곧 나갈 예정(옅은 노랑), 쓴 돈(흰색)
struct LedgerWalletStitches: Equatable {
    let left: Int
    let pending: Int
    let used: Int

    /// - Parameters:
    ///   - total: 전체 칸 수
    ///   - progress: 쓴 비율 (1보다 클 수 있다)
    ///   - progressIncludingPending: 예정 지출까지 더한 비율
    init(total: Int, progress: Double, progressIncludingPending: Double) {
        let spent = progress.isFinite ? min(max(progress, 0), 1) : 0
        let planned = progressIncludingPending.isFinite ? min(max(progressIncludingPending, spent), 1) : spent
        var usedCount = Int((spent * Double(total)).rounded())
        // 조금이라도 썼으면 한 칸, 조금이라도 남았으면 한 칸은 보여 준다
        if spent > 0 { usedCount = max(usedCount, 1) }
        if spent < 1 { usedCount = min(usedCount, total - 1) }
        var leftCount = Int(((1 - planned) * Double(total)).rounded())
        if planned < 1 { leftCount = max(leftCount, 1) }
        leftCount = min(leftCount, total - usedCount)
        left = leftCount
        used = usedCount
        pending = max(0, total - usedCount - leftCount)
    }
}

// MARK: - Wallet

/// 카드가 꽂힌 지갑 그림. 처음 보일 때 카드가 한 장씩 올라오고 오리가 고개를 내민다.
private struct LedgerWallet: View {
    let strips: [LedgerWalletStrip]
    let status: BudgetStatus
    let isMonthOverride: Bool
    let showsDuck: Bool
    let onOpenCard: (UUID) -> Void
    let onToggleAll: () -> Void
    let onEditBudget: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasRisen = false

    /// 카드 한 장이 보이는 높이 (글자 크기를 따라 커진다)
    @ScaledMetric(relativeTo: .body) private var stride: CGFloat = 56
    @ScaledMetric(relativeTo: .body) private var pocketHeight: CGFloat = 108

    private var pocketTop: CGFloat { CGFloat(max(strips.count, 1)) * stride - 4 }
    private var height: CGFloat { pocketTop + pocketHeight }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .topLeading) {
                back
                if showsDuck {
                    duck(width: width)
                }
                cards(width: width)
                if showsDuck {
                    hands(width: width)
                }
                LedgerWalletPocket(status: status, isMonthOverride: isMonthOverride, action: onEditBudget)
                    .frame(width: width, height: pocketHeight)
                    .offset(y: pocketTop)
            }
            .frame(width: width, height: height, alignment: .topLeading)
        }
        .frame(height: height)
        .onAppear {
            guard !hasRisen else { return }
            hasRisen = true
        }
    }

    private var back: some View {
        UnevenRoundedRectangle(
            topLeadingRadius: 26,
            bottomLeadingRadius: 36,
            bottomTrailingRadius: 36,
            topTrailingRadius: 26,
            style: .continuous
        )
        .fill(LinearGradient(
            colors: [Color(hex: "#8494E4"), Color(hex: "#7486DD")],
            startPoint: .top,
            endPoint: .bottom
        ))
        .padding(.top, stride * 0.54)
        .accessibilityHidden(true)
    }

    // MARK: Cards

    private func cards(width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(strips.enumerated()), id: \.element.id) { index, strip in
                let top = CGFloat(index) * stride
                let inset: CGFloat = (strip.method?.isCash ?? false) ? 22 : 12
                let cardWidth = max(0, width - inset * 2)
                // 그림이 잘려 커지지 않게 카드 비율 그대로, 지갑 아래로는 나가지 않게
                let cardHeight = max(stride, min(cardWidth / 1.586, height - 16 - top))
                card(strip)
                    .frame(width: cardWidth, height: cardHeight)
                    .offset(x: inset, y: hasRisen ? top : pocketTop + 8)
                    .animation(riseAnimation(delay: 0.05 + Double(index) * 0.07), value: hasRisen)
            }
        }
        .frame(width: width, height: height, alignment: .topLeading)
        // 올라오기 전의 카드가 지갑 아래로 비치지 않게
        .clipShape(LedgerWalletClip())
    }

    private func riseAnimation(delay: Double) -> Animation? {
        reduceMotion ? nil : Animation.spring(response: 0.55, dampingFraction: 0.72).delay(delay)
    }

    @ViewBuilder
    private func card(_ strip: LedgerWalletStrip) -> some View {
        switch strip.role {
        case .method(let method):
            Button {
                Haptics.selection()
                onOpenCard(method.id)
            } label: {
                LedgerWalletCard(strip: strip)
            }
            .buttonStyle(LedgerWalletCardStyle())
            .accessibilityHint("두 번 탭하면 카드 창을 열어요")
        case .noMethod:
            LedgerWalletCard(strip: strip)
        case .others, .collapse:
            Button(action: onToggleAll) {
                LedgerWalletCard(strip: strip)
            }
            .buttonStyle(LedgerWalletCardStyle())
        }
    }

    // MARK: Duck

    private let duckWidth: CGFloat = 100

    private func duck(width: CGFloat) -> some View {
        Image("DuckHead")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: duckWidth)
            .offset(x: width - 30 - duckWidth, y: hasRisen ? -86 : 19)
            .animation(riseAnimation(delay: 0.42), value: hasRisen)
            .opacity(hasRisen ? 1 : 0)
            .animation(reduceMotion ? nil : Animation.linear(duration: 0.1).delay(0.42), value: hasRisen)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// 첫 카드 위를 잡은 두 손
    private func hands(width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            hand.offset(x: width - 104 - 27, y: -9)
            hand.offset(x: width - 29 - 27, y: -9)
        }
        .opacity(hasRisen ? 1 : 0)
        .animation(reduceMotion ? nil : Animation.easeOut(duration: 0.2).delay(0.68), value: hasRisen)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var hand: some View {
        Ellipse()
            .fill(RadialGradient(
                colors: [Color(hex: "#FFEF9F"), Color(hex: "#FFD35E")],
                center: UnitPoint(x: 0.4, y: 0.25),
                startRadius: 0,
                endRadius: 16
            ))
            .frame(width: 27, height: 21)
            .shadow(color: Color(hex: "#5A321E").opacity(0.35), radius: 1.5, x: 0, y: 2)
    }
}

/// 카드가 위로는 넘쳐도 되고(그림자) 지갑 아래로는 나가지 않게 자르는 네모
private struct LedgerWalletClip: Shape {
    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX - 16, y: rect.minY - 40, width: rect.width + 32, height: rect.height + 40 - 14))
    }
}

/// 누르면 카드가 지갑에서 살짝 뽑혀 올라온다
private struct LedgerWalletCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(y: configuration.isPressed ? -10 : 0)
            .animation(.snappy(duration: 0.22), value: configuration.isPressed)
    }
}

/// 지갑에 꽂힌 카드 한 장: 그림 위에 이름과 금액
private struct LedgerWalletCard: View {
    let strip: LedgerWalletStrip

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: (strip.method?.isCash ?? false) ? 9 : 18, style: .continuous)
    }

    private var ink: Color {
        guard let method = strip.method else { return .white }
        return CardArtView.ink(for: method.shownArt, palette: method.color)
    }

    /// 단색 카드의 어두운 글자에는 그림자를 넣지 않는다
    private var hasTextShadow: Bool {
        strip.method?.shownArt != .plain
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(strip.name)
                .font(.callout.weight(.bold))
                .shrinksOnlyIfNeeded(0.85)
                .truncationMode(.tail)
            if strip.method?.isArchived == true {
                Text("보관됨")
                    .font(.caption2.weight(.bold))
                    .lineLimit(1)
                    .fixedSize()
                    .opacity(0.85)
            }
            Spacer(minLength: 8)
            trailing
                .layoutPriority(1)
        }
        .foregroundStyle(ink)
        .shadow(color: Color.black.opacity(hasTextShadow ? 0.3 : 0), radius: 2, x: 0, y: 1)
        .padding(.horizontal, 17)
        .padding(.top, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { face }
        .clipShape(shape)
        .overlay {
            // 윗모서리에 빛이 닿은 것처럼
            shape
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            Gradient.Stop(color: Color.white.opacity(0.6), location: 0),
                            Gradient.Stop(color: Color.white.opacity(0.14), location: 0.12)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
                .allowsHitTesting(false)
        }
        .saturation(strip.method?.isArchived == true ? 0.35 : 1)
        .shadow(color: Color(hex: "#23193C").opacity(0.24), radius: 6, x: 0, y: -3)
        .contentShape(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder
    private var trailing: some View {
        switch strip.role {
        case .method, .noMethod:
            AmountText(strip.amount, size: 17, weight: .bold, color: ink, keepsSize: true)
        case .others:
            HStack(spacing: 6) {
                AmountText(strip.amount, size: 17, weight: .bold, color: ink, keepsSize: true)
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.bold))
            }
        case .collapse:
            Image(systemName: "chevron.up")
                .font(.footnote.weight(.bold))
        }
    }

    @ViewBuilder
    private var face: some View {
        switch strip.role {
        case .method(let method):
            CardArtView(method: method)
        case .noMethod:
            LinearGradient(colors: [Color(hex: "#8A8170"), Color(hex: "#6E6656")], startPoint: .top, endPoint: .bottom)
        case .others, .collapse:
            LinearGradient(colors: [Color(hex: "#5666B8"), Color(hex: "#4857A6")], startPoint: .top, endPoint: .bottom)
        }
    }

    private var accessibilityText: String {
        var parts = [strip.name]
        if case .collapse = strip.role { return "카드 접기" }
        if strip.method?.isArchived == true {
            parts.append("보관됨")
        }
        parts.append(WonFormat.full(strip.amount))
        if strip.share > 0 {
            parts.append("지출의 " + WonFormat.percent(strip.share))
        }
        return parts.joined(separator: ", ")
    }
}

// MARK: - Pocket

/// 지갑 앞주머니: 남은 예산과 바느질 칸, 오른쪽에 은색 똑딱이. 누르면 예산을 정하거나 고친다.
private struct LedgerWalletPocket: View {
    let status: BudgetStatus
    let isMonthOverride: Bool
    let action: () -> Void

    private let ink = Color(hex: "#22294F")
    private let stitchCount = 22

    private var shape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: 20,
            bottomLeadingRadius: 36,
            bottomTrailingRadius: 36,
            topTrailingRadius: 20,
            style: .continuous
        )
    }

    var body: some View {
        Button(action: action) {
            content
                .foregroundStyle(ink)
                .padding(.leading, 25)
                .padding(.trailing, 86)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background {
                    shape.fill(LinearGradient(
                        colors: [Color(hex: "#B9C5FC"), Color(hex: "#98A8F3")],
                        startPoint: .top,
                        endPoint: .bottom
                    ))
                }
                .overlay { stitchLine }
                .overlay(alignment: .trailing) { clasp }
                .clipShape(shape)
                .overlay {
                    shape
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.7), Color.white.opacity(0)],
                                startPoint: .top,
                                endPoint: .center
                            ),
                            lineWidth: 1.5
                        )
                        .allowsHitTesting(false)
                }
                .shadow(color: Color(hex: "#282D6E").opacity(0.28), radius: 8, x: 0, y: -4)
                .contentShape(shape)
        }
        .buttonStyle(LedgerWalletPocketStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint(status.hasBudget ? "두 번 탭하면 예산을 고쳐요" : "두 번 탭하면 예산을 정해요")
        .accessibilityAddTraits(.isButton)
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if status.hasBudget {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 5) {
                    Text(label)
                        .font(.subheadline.weight(.semibold))
                        .shrinksOnlyIfNeeded(0.75)
                    Image(systemName: "pencil")
                        .font(.caption.weight(.bold))
                        .opacity(0.7)
                }
                AmountText(
                    isOver ? status.overAmount : status.remaining,
                    size: 22,
                    weight: .heavy,
                    color: isOver ? Color(hex: "#9B1230") : ink,
                    minimumScale: 0.5
                )
                stitches
                    .padding(.top, 7)
            }
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Text(setupTitle)
                    .font(.headline)
                    .shrinksOnlyIfNeeded(0.8)
                Text("남은 돈과 하루에 쓸 돈을 알려 드려요")
                    .font(.footnote.weight(.medium))
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(0.85)
            }
        }
    }

    private var isOver: Bool { status.spent > status.budget }

    /// "100만원 중 남은 예산", 그 달만 따로 정했으면 "12월만 100만원 중 남은 예산"
    private var label: String {
        let budget = (isMonthOverride ? DateText.monthShort(status.month) + "만 " : "") + WonFormat.koreanUnits(status.budget)
        if isOver {
            return budget + (status.phase == .past ? "보다 더 쓴 돈" : "에서 넘은 돈")
        }
        return budget + (status.phase == .past ? " 중 남긴 돈" : " 중 남은 예산")
    }

    private var setupTitle: String {
        switch status.phase {
        case .current: return "이번 달 예산 정하기"
        case .past, .future: return DateText.monthShort(status.month) + " 예산 정하기"
        }
    }

    private var stitches: some View {
        let counts = LedgerWalletStitches(
            total: stitchCount,
            progress: status.progress,
            progressIncludingPending: status.phase == .past ? status.progress : status.progressIncludingPending
        )
        return HStack(spacing: 4) {
            ForEach(0..<stitchCount, id: \.self) { index in
                Capsule()
                    .fill(stitchColor(index, counts: counts))
                    .frame(height: 5)
            }
        }
        .frame(maxWidth: 214)
        .accessibilityHidden(true)
    }

    private func stitchColor(_ index: Int, counts: LedgerWalletStitches) -> Color {
        if index < counts.left { return Color(hex: "#FFD64F") }
        if index < counts.left + counts.pending { return Color(hex: "#FFF0B8") }
        return Color.white.opacity(0.42)
    }

    private var accessibilityText: String {
        guard status.hasBudget else { return setupTitle }
        let amount = WonFormat.full(isOver ? status.overAmount : status.remaining)
        return label + " " + amount + ", " + String(status.percentUsed) + "% 사용"
    }

    // MARK: Decoration

    /// 가장자리를 따라 난 흰 바느질
    private var stitchLine: some View {
        UnevenRoundedRectangle(
            topLeadingRadius: 14,
            bottomLeadingRadius: 28,
            bottomTrailingRadius: 28,
            topTrailingRadius: 14,
            style: .continuous
        )
        .strokeBorder(Color.white.opacity(0.8), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [6, 5]))
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .allowsHitTesting(false)
    }

    private var clasp: some View {
        UnevenRoundedRectangle(topLeadingRadius: 26, bottomLeadingRadius: 26, bottomTrailingRadius: 0, topTrailingRadius: 0)
            .fill(LinearGradient(
                colors: [Color(hex: "#A5B4F8"), Color(hex: "#8A9BEC")],
                startPoint: .top,
                endPoint: .bottom
            ))
            .frame(width: 74, height: 52)
            .overlay(alignment: .leading) {
                Circle()
                    .fill(RadialGradient(
                        colors: [Color.white, Color(hex: "#D3D8E3"), Color(hex: "#98A1B3")],
                        center: UnitPoint(x: 0.36, y: 0.3),
                        startRadius: 0,
                        endRadius: 20
                    ))
                    .frame(width: 26, height: 26)
                    .shadow(color: Color(hex: "#28285A").opacity(0.4), radius: 2, x: 0, y: 2)
                    .padding(.leading, 14)
            }
            .shadow(color: Color(hex: "#282D6E").opacity(0.28), radius: 4.5, x: -3, y: 4)
            .allowsHitTesting(false)
    }
}

private struct LedgerWalletPocketStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

// MARK: - Budget note

/// 지갑 아래의 예산 상태 한 줄. 남은 금액·넘은 금액은 앞주머니에 크게 있으므로 문장에서 되풀이하지 않는다.
enum LedgerBudgetNote {
    static func line(for status: BudgetStatus) -> LedgerComparisonLine? {
        guard status.hasBudget else { return nil }
        if status.spent > status.budget {
            return overLine(status)
        }
        switch status.phase {
        case .past: return pastLine(status)
        case .future: return futureLine(status)
        case .current: return currentLine(status)
        }
    }

    private static func note(
        _ leading: String,
        highlight: String = "",
        trailing: String = "",
        symbol: String,
        tint: Color
    ) -> LedgerComparisonLine {
        LedgerComparisonLine(
            leading: leading,
            highlight: highlight,
            trailing: trailing,
            symbol: symbol,
            color: Theme.textPrimary,
            symbolColor: tint
        )
    }

    /// 이미 넘음: 지난 달은 결과로, 이번 달은 남은 날의 조언으로
    private static func overLine(_ status: BudgetStatus) -> LedgerComparisonLine {
        let symbol = "exclamationmark.triangle.fill"
        switch status.phase {
        case .past:
            return note("예산보다 조금 더 쓴 달이에요", symbol: symbol, tint: Theme.dangerText)
        case .current:
            if status.daysLeft > 1 {
                return note("남은 " + String(status.daysLeft) + "일은 꼭 필요한 곳에만 써 봐요", symbol: symbol, tint: Theme.dangerText)
            }
            return note("오늘은 지출을 쉬어 가요", symbol: symbol, tint: Theme.dangerText)
        case .future:
            return note("예산을 이미 넘었어요", symbol: symbol, tint: Theme.dangerText)
        }
    }

    private static func pastLine(_ status: BudgetStatus) -> LedgerComparisonLine? {
        if status.spent == 0 { return nil }
        if status.remaining == 0 {
            return note("예산을 딱 맞춰 다 썼어요", symbol: "checkmark.circle.fill", tint: Theme.accentText)
        }
        if status.paceState == .comfortable {
            return note("예산 안에서 여유 있게 썼어요", symbol: "checkmark.seal.fill", tint: Theme.successText)
        }
        return note("예산에 맞춰 잘 썼어요", symbol: "checkmark.circle.fill", tint: Theme.accentText)
    }

    private static func futureLine(_ status: BudgetStatus) -> LedgerComparisonLine? {
        if status.pendingExpense > status.budget {
            return note(
                "미리 잡힌 지출만으로 예산을 ",
                highlight: WonFormat.full(status.pendingExpense - status.budget),
                trailing: " 넘어요",
                symbol: "exclamationmark.circle.fill",
                tint: Theme.warningText
            )
        }
        guard status.pendingExpense > 0 else { return nil }
        return note(
            "미리 잡힌 지출을 빼면 ",
            highlight: WonFormat.full(status.remainingAfterPending),
            trailing: "을 쓸 수 있어요",
            symbol: "wallet.pass.fill",
            tint: Theme.accentText
        )
    }

    private static func currentLine(_ status: BudgetStatus) -> LedgerComparisonLine {
        let daily = WonFormat.full(status.dailyAllowance)
        let isLastDay = status.daysLeft <= 1
        switch status.paceState {
        case .fast:
            if status.remainingAfterPending < 0 {
                return note(
                    "예정 지출까지 더하면 예산을 ",
                    highlight: WonFormat.full(-status.remainingAfterPending),
                    trailing: " 넘어요. 조금만 아껴 볼까요?",
                    symbol: "exclamationmark.circle.fill",
                    tint: Theme.warningText
                )
            }
            // 월말 예측 금액은 말하지 않는다. 남은 날 기준 금액만 알려 준다.
            guard status.dailyAllowance > 0 else {
                return note("조금 빨리 쓰고 있어요. 조금만 아껴 볼까요?", symbol: "exclamationmark.circle.fill", tint: Theme.warningText)
            }
            return note(
                isLastDay ? "조금 빨리 썼어요. 오늘은 " : "조금 빨리 쓰고 있어요. 하루 ",
                highlight: daily,
                trailing: " 안으로 써 볼까요?",
                symbol: "exclamationmark.circle.fill",
                tint: Theme.warningText
            )
        case .comfortable:
            return note(
                isLastDay ? "여유 있게 썼어요. 오늘은 " : "여유 있게 쓰고 있어요. 하루 ",
                highlight: daily,
                trailing: "까지 써도 괜찮아요",
                symbol: "leaf.fill",
                tint: Theme.successText
            )
        case .onTrack, .noBudget, .over:
            if status.dailyAllowance <= 0 {
                return note("남은 예산을 다 썼어요. 이번 달은 지출을 쉬어 가요", symbol: "pause.circle.fill", tint: Theme.warningText)
            }
            return note(
                isLastDay ? "오늘 " : "하루 ",
                highlight: daily,
                trailing: isLastDay ? "까지 쓰면 예산에 딱 맞아요" : "씩 쓰면 딱 맞아요",
                symbol: "checkmark.circle.fill",
                tint: Theme.accentText
            )
        }
    }
}
