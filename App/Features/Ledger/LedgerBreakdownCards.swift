import SwiftUI

// MARK: - Category breakdown

/// 분석 화면의 카테고리 지출: 많이 쓴 순서로 넷 + 나머지를 묶은 "그 외".
struct LedgerCategoryBreakdown {
    let slices: [LedgerCategorySlice]
    /// 견줄 만한 지난달 기록이 있는지. 없으면 "더 썼어요 / 덜 썼어요"를 말하지 않는다
    let hasBasis: Bool

    /// 따로 보여 주는 카테고리 수. 하나만 남으면 "그 외"로 감추지 않는다
    static let limit = 4

    var hasRest: Bool { slices.last?.isRest ?? false }

    init(
        current: MonthLedger,
        previous: MonthLedger,
        comparisons: [CategoryComparison],
        category: (UUID?) -> LedgerCategory?
    ) {
        hasBasis = CategoryComparisonCalculator.hasBasis(current: current, previous: previous)
        // 다음 달 이후는 실제 지출이 없으므로 미리 잡힌 지출로 나눠 본다
        let totals: [MonthLedger.CategoryTotal] = current.phase == .future
            ? current.categoryTotals(kind: .expense, includePending: true)
            : current.expenseByCategory
        guard totals.reduce(0, { $0 + $1.amount }) > 0 else {
            slices = []
            return
        }

        var samePeriod: [UUID?: Won] = [:]
        for row in comparisons {
            samePeriod[row.categoryID] = row.previousAmount
        }
        var wholeMonth: [UUID?: Won] = [:]
        for total in previous.expenseByCategory {
            wholeMonth[total.categoryID] = total.amount
        }

        let shown = totals.count <= LedgerCategoryBreakdown.limit + 1 ? totals.count : LedgerCategoryBreakdown.limit
        var result: [LedgerCategorySlice] = []
        for total in totals.prefix(shown) {
            let found = category(total.categoryID)
            result.append(LedgerCategorySlice(
                id: total.id,
                categoryID: total.categoryID,
                name: LedgerCopy.categoryName(found),
                symbol: CategoryIcon.symbol(of: found, kind: .expense),
                palette: found?.color ?? .gray,
                amount: total.amount,
                share: total.share,
                previousAmount: samePeriod[total.categoryID] ?? 0,
                previousMonthAmount: wholeMonth[total.categoryID] ?? 0,
                isRest: false
            ))
        }
        let others = totals.dropFirst(shown)
        if !others.isEmpty {
            // 지난달에만 쓴 카테고리도 "그 외"에 넣어야 앞의 넷을 뺀 나머지끼리 견주게 된다
            let shownBefore: Won = result.reduce(0) { $0 + $1.previousAmount }
            let shownWhole: Won = result.reduce(0) { $0 + $1.previousMonthAmount }
            let allBefore: Won = samePeriod.values.reduce(0, +)
            let allWhole: Won = wholeMonth.values.reduce(0, +)
            result.append(LedgerCategorySlice(
                id: "rest",
                categoryID: nil,
                name: "그 외",
                symbol: "ellipsis",
                palette: .gray,
                amount: others.reduce(0) { $0 + $1.amount },
                share: others.reduce(0.0) { $0 + $1.share },
                previousAmount: allBefore - shownBefore,
                previousMonthAmount: allWhole - shownWhole,
                isRest: true
            ))
        }
        slices = result
    }
}

// MARK: - Category section

/// 카테고리별 지출: 왼쪽 원형 그래프와 오른쪽 목록이 한 몸이다 (사용자가 준 시안 v4.3, 2026-12-29).
/// 조각이나 줄을 누르면 같은 카테고리가 골라지고, 가운데 비율과 아래 비교 문구가 함께 바뀐다.
/// 고른 줄을 한 번 더 누르거나 원 가운데의 "식비 ›"를 누르면 그 카테고리 내역이 열린다.
struct LedgerCategorySection: View {
    private let month: MonthKey
    private let phase: MonthPhase
    private let breakdown: LedgerCategoryBreakdown
    private let onNavigate: (LedgerDestination) -> Void
    private let onCompare: () -> Void

    /// 누르기 전에는 가장 많이 쓴 카테고리
    @State private var selectedID: String? = nil

    /// - Parameters:
    ///   - onNavigate: 카테고리 내역을 열 때
    ///   - onCompare: "전체 비교"를 눌렀을 때
    init(
        month: MonthKey,
        phase: MonthPhase,
        breakdown: LedgerCategoryBreakdown,
        onNavigate: @escaping (LedgerDestination) -> Void,
        onCompare: @escaping () -> Void
    ) {
        self.month = month
        self.phase = phase
        self.breakdown = breakdown
        self.onNavigate = onNavigate
        self.onCompare = onCompare
    }

    var body: some View {
        if let selected = breakdown.slices.first(where: { $0.id == selectedID }) ?? breakdown.slices.first {
            VStack(alignment: .leading, spacing: 14) {
                CardHeader(
                    title: "카테고리별 지출",
                    subtitle: phase == .future ? "미리 잡힌 지출 기준이에요" : nil,
                    actionTitle: compareTitle,
                    action: onCompare
                )
                chart(selected)
                if breakdown.hasBasis {
                    LedgerCategoryChangeStrip(slice: selected, month: month, phase: phase) {
                        open(selected, in: month.previous)
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: selectedID)
        }
    }

    /// 이름은 견줄 지난달 기록이 없어도 늘 "전체 비교"다 (사용자 요청 2026-12-29).
    /// 견줄 기록이 없어도 "그 외"에 묶인 것은 볼 수 있게 하고, 둘 다 없으면 더 볼 것이 없어 감춘다
    private var compareTitle: String? {
        breakdown.hasBasis || breakdown.hasRest ? "전체 비교" : nil
    }

    /// 옆으로 나란히 놓을 자리가 모자라면(작은 화면, 큰 글자) 그래프를 줄이고, 그래도 모자라면 위아래로 놓는다
    private func chart(_ selected: LedgerCategorySlice) -> some View {
        ViewThatFits(in: .horizontal) {
            sideBySide(selected, diameter: 150)
            sideBySide(selected, diameter: 126)
            VStack(spacing: 14) {
                donut(selected, diameter: 176)
                    .frame(maxWidth: .infinity)
                list(selected, isWide: true)
            }
        }
        // 이보다 크면 비율과 금액에 밀려 이름이 "…"만 남는다
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private func sideBySide(_ selected: LedgerCategorySlice, diameter: CGFloat) -> some View {
        HStack(spacing: 16) {
            donut(selected, diameter: diameter)
            list(selected, isWide: false)
        }
    }

    private func donut(_ selected: LedgerCategorySlice, diameter: CGFloat) -> some View {
        LedgerCategoryDonut(
            slices: breakdown.slices,
            selected: selected,
            diameter: diameter,
            onSelect: { slice in pick(slice) },
            onOpen: { open(selected, in: month) }
        )
    }

    private func list(_ selected: LedgerCategorySlice, isWide: Bool) -> some View {
        let widest: Won = breakdown.slices.map(\.amount).max() ?? 0
        return VStack(spacing: 0) {
            ForEach(breakdown.slices) { slice in
                LedgerCategoryRow(
                    slice: slice,
                    isSelected: slice.id == selected.id,
                    widestAmount: widest,
                    isWide: isWide,
                    action: { tap(slice, selected: selected) }
                )
            }
        }
    }

    /// 목록의 줄: 처음 누르면 고르고, 고른 줄을 다시 누르면 내역을 연다
    private func tap(_ slice: LedgerCategorySlice, selected: LedgerCategorySlice) {
        if slice.id == selected.id {
            open(slice, in: month)
        } else {
            pick(slice)
        }
    }

    private func pick(_ slice: LedgerCategorySlice) {
        withAnimation(Motion.settle) {
            selectedID = slice.id
        }
    }

    private func open(_ slice: LedgerCategorySlice, in month: MonthKey) {
        if slice.isRest {
            onCompare()
        } else {
            onNavigate(.category(categoryID: slice.categoryID, kind: .expense, month: month))
        }
    }
}

// MARK: - Category row

/// 그래프 옆 목록의 한 줄: 선 아이콘, 이름(고르면 짧은 밑줄), 비율, 금액.
private struct LedgerCategoryRow: View {
    let slice: LedgerCategorySlice
    let isSelected: Bool
    /// 비율 칸이 줄마다 같은 자리에 오게, 금액 칸을 가장 긴 금액의 폭으로 맞춘다
    let widestAmount: Won
    /// 그래프 아래에 넓게 펼친 목록인지
    let isWide: Bool
    let action: () -> Void

    @ScaledMetric(relativeTo: .subheadline) private var textScale: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            HStack(spacing: isWide ? 10 : 6) {
                icon
                name
                Spacer(minLength: 0)
                // 비율이 금액에 바짝 붙으면 한 숫자처럼 읽힌다
                share
                    .padding(.trailing, 4)
                amount
            }
            .padding(.vertical, 6)
            .frame(minHeight: isWide ? 44 : 38)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(slice.name + ", " + slice.percentText + ", " + WonFormat.full(slice.amount))
        }
        .buttonStyle(RowPressButtonStyle(horizontalBleed: 8))
        .animation(Motion.settle, value: isSelected)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityHint(isSelected ? "한 번 더 누르면 내역을 열어요" : "그래프에서 골라 보여 줘요")
    }

    @ViewBuilder
    private var icon: some View {
        if slice.isRest {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(slice.palette.line)
                .frame(width: 19, height: 19)
        } else {
            LineIcon(slice.symbol, color: slice.palette.line, size: 19)
        }
    }

    private var name: some View {
        Text(verbatim: slice.name)
            .font(.system(size: 14 * textScale, weight: .medium))
            .foregroundStyle(Theme.textPrimary)
            .lineLimit(1)
            .truncationMode(.tail)
            .overlay(alignment: .bottom) {
                Capsule()
                    .fill(slice.palette.slice)
                    .frame(height: 3)
                    .scaleEffect(x: isSelected || reduceMotion ? 1 : 0.01, anchor: .leading)
                    .opacity(isSelected ? 1 : 0)
                    .offset(y: 4)
            }
    }

    private var share: some View {
        ZStack(alignment: .trailing) {
            Text(verbatim: "00.0%")
                .fontWeight(.semibold)
                .hidden()
            Text(verbatim: slice.percentText)
                .fontWeight(isSelected ? .semibold : .regular)
                .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
        }
        .font(.system(size: 12.5 * textScale))
        .monospacedDigit()
        .lineLimit(1)
        .fixedSize()
    }

    private var amount: some View {
        ZStack(alignment: .trailing) {
            AmountText(widestAmount, size: 14, weight: .semibold, keepsSize: true)
                .hidden()
            AmountText(slice.amount, size: 14, weight: .semibold, keepsSize: true)
        }
        .layoutPriority(1)
    }
}

// MARK: - Change strip

/// "식비 · 지난달 같은 기간보다 / 42,300원 더 썼어요" + "11월 ›". 누르면 그 달의 같은 카테고리 내역이 열린다.
private struct LedgerCategoryChangeStrip: View {
    let slice: LedgerCategorySlice
    let month: MonthKey
    let phase: MonthPhase
    let onOpen: () -> Void

    /// 지난달에 쓴 적이 없으면 열어 볼 내역도 없다
    private var canOpen: Bool { slice.isRest || slice.previousMonthAmount > 0 }

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(symbolColor)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 22)
                    .accessibilityHidden(true)
                texts
                Spacer(minLength: 8)
                if canOpen {
                    link
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
            .animation(Motion.settle, value: slice.id)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(caption + ", " + headline)
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.98))
        .disabled(!canOpen)
        .accessibilityHint(linkHint)
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: caption)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .contentTransition(.opacity)
            Text(verbatim: headline)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
                .contentTransition(.numericText(value: Double(slice.difference)))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var link: some View {
        HStack(spacing: 4) {
            Text(verbatim: linkTitle)
                .font(.caption)
                .contentTransition(.opacity)
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(Theme.textSecondary)
        .lineLimit(1)
        .fixedSize()
    }

    // MARK: Copy

    private var previousName: String { LedgerCopy.previousMonthName(of: month, phase: phase) }

    private var caption: String {
        guard slice.previousAmount > 0, slice.difference != 0 else { return slice.name }
        let basis = phase == .current ? "지난달 같은 기간" : previousName
        return slice.name + " · " + basis + "보다"
    }

    private var headline: String {
        if slice.previousMonthAmount <= 0 {
            return previousName + "엔 쓰지 않았어요"
        }
        if slice.previousAmount <= 0 {
            return previousName + " 이맘때까진 쓰지 않았어요"
        }
        if slice.difference == 0 {
            return LedgerCopy.sameAmountText(of: month, phase: phase, verb: "썼어요")
        }
        return WonFormat.full(abs(slice.difference)) + (slice.difference > 0 ? " 더 썼어요" : " 덜 썼어요")
    }

    private var symbol: String {
        guard slice.previousAmount > 0 else { return "minus" }
        if slice.difference == 0 { return "equal" }
        return slice.difference > 0 ? "arrow.up.right" : "arrow.down.right"
    }

    private var symbolColor: Color {
        guard slice.previousAmount > 0, slice.difference != 0 else { return Theme.textSecondary }
        return slice.difference > 0 ? Theme.overText : Theme.successText
    }

    private var linkTitle: String {
        slice.isRest ? "자세히" : DateText.monthShort(month.previous)
    }

    private var linkHint: String {
        guard canOpen else { return "" }
        return slice.isRest ? "모든 카테고리를 견줘 봐요" : DateText.monthShort(month.previous) + " 내역을 열어요"
    }
}

// MARK: - Card performance box

/// 카드 실적: "실적 245,000 / 300,000원" + 진행 막대 + 남은 금액. 카드 창에서 쓴다.
/// 카드 안에 또 상자를 두지 않으려고 바탕색 없이 그린다.
struct LedgerPerformanceBox: View {
    private let performance: CardPerformance
    private let phase: MonthPhase
    private let leavesOutInstallments: Bool

    /// - Parameters:
    ///   - performance: 그 달 카드 실적
    ///   - phase: 그 달이 지난 달인지 (지난 달이면 "더 쓰면 채워요" 대신 결과로 말한다)
    ///   - leavesOutInstallments: 전에 산 할부가 빠져서 실적이 그 달에 쓴 돈보다 적다. 위의 금액과 어긋나 보이지 않게 까닭을 적는다
    init(performance: CardPerformance, phase: MonthPhase = .current, leavesOutInstallments: Bool = false) {
        self.performance = performance
        self.phase = phase
        self.leavesOutInstallments = leavesOutInstallments
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(verbatim: amountLine)
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .shrinksOnlyIfNeeded(0.7)
                    .layoutPriority(1)
                Spacer(minLength: 6)
                if performance.isAchieved {
                    TagLabel("달성", palette: .green, systemImage: "checkmark")
                } else {
                    Text(WonFormat.percent(performance.progress))
                        .font(.footnote.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            ProgressBar(
                progress: performance.progress,
                tint: performance.isAchieved ? Theme.success : Theme.accentStrong,
                height: 6
            )
            Text(caption)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// "실적 245,000 / 300,000원"
    private var amountLine: String {
        let target = performance.target ?? 0
        return "실적 " + WonFormat.number(performance.amount) + " / " + WonFormat.full(target)
    }

    private var caption: String {
        if performance.isAchieved {
            return "실적 목표를 채웠어요"
        }
        let shortfall = WonFormat.full(performance.remainingToTarget)
        let note = leavesOutInstallments ? "\n전에 산 할부는 빼고 계산해요" : ""
        if phase == .past {
            return "실적 목표까지 " + shortfall + " 모자랐어요" + note
        }
        var text = shortfall + " 더 쓰면 실적을 채워요"
        if performance.pendingAmount > 0 {
            text += " (예정 " + WonFormat.full(performance.pendingAmount) + " 별도)"
        }
        return text + note
    }

    private var accessibilityText: String {
        let target = WonFormat.full(performance.target ?? 0)
        let head: String = "카드 실적 " + WonFormat.full(performance.amount) + ", 목표 " + target
        return head + ", " + caption
    }
}
