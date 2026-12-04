import SwiftUI
import Charts

// MARK: - Flow chart

/// 3. 소비 흐름: 이번 달 누적 지출(파란 실선 + 옅은 면), 지난달(회색 점선), 예산 기준선, 오늘 점.
struct LedgerFlowChartCard: View {
    private let ledger: MonthLedger
    private let previous: MonthLedger
    private let budget: Won

    init(ledger: MonthLedger, previous: MonthLedger, budget: Won) {
        self.ledger = ledger
        self.previous = previous
        self.budget = budget
    }

    private let budgetColor: Color = Theme.danger.opacity(0.7)

    var body: some View {
        let model = LedgerFlowModel(ledger: ledger, previous: previous, budget: budget)
        Card(spacing: 14) {
            CardHeader(title: "소비 흐름", subtitle: model.subtitle)
            if model.hasData {
                chart(model)
                legend(model)
            } else {
                EmptyStateView(
                    symbol: "chart.xyaxis.line",
                    title: "아직 그릴 지출이 없어요",
                    message: "지출을 기록하면 한 달 동안 쌓이는 모습을 보여 드려요",
                    isCompact: true
                )
            }
        }
    }

    private func chart(_ model: LedgerFlowModel) -> some View {
        Chart {
            lastMonthMarks(model)
            thisMonthMarks(model)
            if model.budget > 0 {
                RuleMark(y: .value("예산", model.budget))
                    .foregroundStyle(budgetColor)
                    .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
            }
            if let today = model.todayPoint {
                PointMark(x: .value("날짜", today.day), y: .value("금액", today.amount))
                    .foregroundStyle(Theme.card)
                    .symbolSize(140)
                PointMark(x: .value("날짜", today.day), y: .value("금액", today.amount))
                    .foregroundStyle(Theme.accent)
                    .symbolSize(60)
            }
        }
        .chartXScale(domain: 1...model.daysInMonth)
        .chartYScale(domain: 0...model.yMax)
        .chartXAxis {
            AxisMarks(values: model.xTicks) { value in
                AxisValueLabel {
                    if let day = value.as(Int.self) {
                        Text(verbatim: String(day) + "일")
                            .font(.caption2)
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Theme.separator)
                AxisValueLabel {
                    LedgerAxisAmountLabel(value: value)
                }
            }
        }
        .chartLegend(.hidden)
        .frame(height: 184)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("소비 흐름 차트")
        .accessibilityValue(model.accessibilitySummary)
    }

    @ChartContentBuilder
    private func lastMonthMarks(_ model: LedgerFlowModel) -> some ChartContent {
        ForEach(model.lastSeries) { point in
            LineMark(
                x: .value("날짜", point.day),
                y: .value("금액", point.amount),
                series: .value("구분", "last")
            )
            .foregroundStyle(Theme.textTertiary)
            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 4]))
            .interpolationMethod(.monotone)
        }
    }

    @ChartContentBuilder
    private func thisMonthMarks(_ model: LedgerFlowModel) -> some ChartContent {
        ForEach(model.thisSeries) { point in
            AreaMark(
                x: .value("날짜", point.day),
                y: .value("금액", point.amount)
            )
            .foregroundStyle(areaFill)
            .interpolationMethod(.monotone)
        }
        ForEach(model.thisSeries) { point in
            LineMark(
                x: .value("날짜", point.day),
                y: .value("금액", point.amount),
                series: .value("구분", "this")
            )
            .foregroundStyle(Theme.accent)
            .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            .interpolationMethod(.monotone)
        }
    }

    private var areaFill: LinearGradient {
        LinearGradient(
            colors: [Theme.accent.opacity(0.20), Theme.accent.opacity(0.02)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// 한 줄에 안 들어가면(큰 글자) 세로로 쌓는다
    private func legend(_ model: LedgerFlowModel) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) {
                legendItems(model)
            }
            VStack(alignment: .leading, spacing: 6) {
                legendItems(model)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func legendItems(_ model: LedgerFlowModel) -> some View {
        LegendSwatch(model.thisLabel, color: Theme.accent, marker: .line)
        if !model.lastSeries.isEmpty {
            LegendSwatch(model.lastLabel, color: Theme.textTertiary, marker: .dashed)
        }
        if model.budget > 0 {
            LegendSwatch("예산", color: budgetColor, marker: .dashed)
        }
    }
}

/// 차트 한 점
private struct LedgerFlowPoint: Identifiable {
    let day: Int
    let amount: Int

    var id: Int { day }
}

/// 소비 흐름 차트에 필요한 값을 한 번에 계산해 둔다.
private struct LedgerFlowModel {
    let thisSeries: [LedgerFlowPoint]
    let lastSeries: [LedgerFlowPoint]
    let todayPoint: LedgerFlowPoint?
    let budget: Won
    let daysInMonth: Int
    let yMax: Int
    let xTicks: [Int]
    let thisLabel: String
    let lastLabel: String
    let subtitle: String
    let accessibilitySummary: String
    let hasData: Bool

    init(ledger: MonthLedger, previous: MonthLedger, budget: Won) {
        let days = max(1, ledger.month.numberOfDays())
        let safeBudget = max(0, budget)
        let isCurrent = ledger.phase == .current

        let current = ledger.cumulativeExpense.map { LedgerFlowPoint(day: $0.day.day, amount: $0.amount) }
        let last = previous.cumulativeExpense
            .filter { $0.day.day <= days }
            .map { LedgerFlowPoint(day: $0.day.day, amount: $0.amount) }

        let thisMax = current.last?.amount ?? 0
        let lastMax = last.last?.amount ?? 0
        let peak = max(thisMax, max(lastMax, safeBudget))
        // 맨 위 선이 차트 끝에 붙지 않게 12% 여유
        let padded = Double(peak) * 1.12

        var ticks: [Int] = [1, 8, 15, 22]
        if days - 22 >= 4 {
            ticks.append(days)
        }

        let currentLabel = isCurrent ? "이번 달" : DateText.monthShort(ledger.month)
        let previousLabel = isCurrent ? "지난달" : DateText.monthShort(previous.month)

        let throughDay = current.last?.day ?? days
        let lastSameDay = last.last(where: { $0.day <= throughDay })?.amount ?? 0
        var summary = currentLabel + " " + WonFormat.full(thisMax)
        if lastMax > 0 {
            summary += ", " + previousLabel + " 같은 기간 " + WonFormat.full(lastSameDay)
        }
        if safeBudget > 0 {
            summary += ", 예산 " + WonFormat.full(safeBudget)
        }

        thisSeries = current
        // 지난달에 쓴 돈이 없으면 바닥에 붙은 점선만 남으니 그리지 않는다
        lastSeries = lastMax > 0 ? last : []
        todayPoint = isCurrent ? current.last : nil
        // 매개변수 budget 이 속성을 가리므로 self 를 붙인다
        self.budget = safeBudget
        daysInMonth = days
        yMax = max(10_000, Int(padded.rounded(.up)))
        xTicks = ticks
        thisLabel = currentLabel
        lastLabel = previousLabel
        subtitle = isCurrent ? "1일부터 오늘까지 쌓인 지출이에요" : "한 달 동안 쌓인 지출이에요"
        accessibilitySummary = summary
        hasData = thisMax > 0 || lastMax > 0
    }
}

/// 차트 금액 축 글자 ("1.2만", "125만")
private struct LedgerAxisAmountLabel: View {
    let value: AxisValue

    var body: some View {
        Text(verbatim: text)
            .font(.caption2)
            .foregroundStyle(Theme.textTertiary)
    }

    private var text: String {
        if let amount = value.as(Int.self) {
            return WonFormat.compact(amount)
        }
        if let amount = value.as(Double.self), amount.isFinite {
            return WonFormat.compact(Int(amount.rounded()))
        }
        return ""
    }
}

// MARK: - Trend chart

/// 9. 최근 6개월: 달마다 지출·수입 막대. 보고 있는 달을 진하게.
struct LedgerTrendChartCard: View {
    private let month: MonthKey

    @Environment(AppStore.self) private var store

    init(month: MonthKey) {
        self.month = month
    }

    var body: some View {
        let model = LedgerTrendModel(
            totals: store.monthlyTrend(endingAt: month, count: 6),
            focused: month,
            currentMonth: store.currentMonth
        )
        if model.hasData {
            Card(spacing: 14) {
                CardHeader(title: "최근 6개월", subtitle: model.subtitle)
                chart(model)
                HStack(spacing: 14) {
                    LegendSwatch("지출", color: Theme.accent)
                    LegendSwatch("수입", color: Theme.success)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func chart(_ model: LedgerTrendModel) -> some View {
        Chart(model.bars) { bar in
            BarMark(
                x: .value("월", bar.label),
                y: .value("금액", bar.amount)
            )
            .foregroundStyle(bar.isExpense ? Theme.accent : Theme.success)
            .opacity(bar.isFocused ? 1 : 0.35)
            .position(by: .value("구분", bar.isExpense ? "지출" : "수입"))
            .cornerRadius(4)
        }
        .chartXScale(domain: model.labels)
        .chartXAxis {
            AxisMarks { value in
                AxisValueLabel {
                    if let label = value.as(String.self) {
                        Text(verbatim: label)
                            .font(.caption2.weight(label == model.focusedLabel ? .bold : .regular))
                            .foregroundStyle(label == model.focusedLabel ? Theme.textPrimary : Theme.textTertiary)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Theme.separator)
                AxisValueLabel {
                    LedgerAxisAmountLabel(value: value)
                }
            }
        }
        .chartLegend(.hidden)
        .frame(height: 168)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("최근 6개월 지출과 수입")
        .accessibilityValue(model.accessibilitySummary)
    }
}

/// 막대 하나
private struct LedgerTrendBar: Identifiable {
    let label: String
    let amount: Int
    let isExpense: Bool
    let isFocused: Bool

    var id: String { label + (isExpense ? "-e" : "-i") }
}

private struct LedgerTrendModel {
    let bars: [LedgerTrendBar]
    let labels: [String]
    let focusedLabel: String
    let subtitle: String?
    let accessibilitySummary: String
    let hasData: Bool

    init(totals: [MonthTotals], focused: MonthKey, currentMonth: MonthKey) {
        var bars: [LedgerTrendBar] = []
        var labels: [String] = []
        var summaryParts: [String] = []
        var expenseSum: Won = 0
        var expenseMonths = 0
        for total in totals {
            let label = DateText.monthShort(total.month)
            let isFuture = total.month > currentMonth
            // 다음 달 이후는 미리 잡힌 금액(예정)을 보여 준다
            let expense = isFuture ? total.expenseIncludingPending : total.expense
            let income = isFuture ? total.incomeIncludingPending : total.income
            let isFocused = total.month == focused
            labels.append(label)
            bars.append(LedgerTrendBar(label: label, amount: expense, isExpense: true, isFocused: isFocused))
            bars.append(LedgerTrendBar(label: label, amount: income, isExpense: false, isFocused: isFocused))
            summaryParts.append(label + " 지출 " + WonFormat.full(expense) + ", 수입 " + WonFormat.full(income))
            if !isFuture && total.expense > 0 {
                expenseSum += total.expense
                expenseMonths += 1
            }
        }
        self.bars = bars
        self.labels = labels
        focusedLabel = DateText.monthShort(focused)
        hasData = bars.contains { $0.amount > 0 }
        if expenseMonths >= 2 {
            subtitle = "한 달에 평균 " + WonFormat.full(expenseSum / expenseMonths) + " 썼어요"
        } else {
            subtitle = nil
        }
        accessibilitySummary = summaryParts.joined(separator: ". ")
    }
}
