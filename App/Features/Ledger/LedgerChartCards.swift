import SwiftUI
import Charts

// MARK: - Flow chart

/// 4. 소비 흐름: 이번 달 누적 지출(노란 실선 + 노란 면), 지난달(회색 점선), 예산 기준선, 오늘 점 위에 선 오리.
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
                    .foregroundStyle(Theme.background)
                    .symbolSize(140)
                PointMark(x: .value("날짜", today.day), y: .value("금액", today.amount))
                    .foregroundStyle(Theme.accentStrong)
                    .symbolSize(60)
                    .annotation(
                        position: .top,
                        alignment: .center,
                        spacing: 0,
                        overflowResolution: AnnotationOverflowResolution(x: .fit(to: .plot), y: .disabled)
                    ) {
                        // 오늘까지 쓴 만큼 올라간 자리에 오리가 선다 (yMax 가 오리 키만큼 여유를 둔다)
                        Image("DuckStand")
                            .resizable()
                            .interpolation(.high)
                            .scaledToFit()
                            .frame(height: LedgerFlowModel.duckHeight)
                            .accessibilityHidden(true)
                    }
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
            AxisMarks(position: .trailing, values: model.yTicks) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Theme.separator)
                AxisValueLabel {
                    LedgerAxisAmountLabel(value: value)
                }
            }
            // 빨간 점선(예산)이 얼마인지 세로축에 같은 색으로 적는다 (사용자 요청 2026-12-07)
            AxisMarks(position: .trailing, values: model.budget > 0 ? [model.budget] : []) { _ in
                AxisValueLabel {
                    Text(verbatim: "예산 " + WonFormat.compact(model.budget))
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Theme.dangerText)
                }
            }
        }
        .chartLegend(.hidden)
        .frame(height: 208)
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
            .foregroundStyle(Theme.accentStrong)
            .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            .interpolationMethod(.monotone)
        }
    }

    private var areaFill: LinearGradient {
        LinearGradient(
            colors: [Theme.accentStrong.opacity(0.42), Theme.accentStrong.opacity(0.06)],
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

    /// 예산 점선은 세로축에 "예산 100만"이라고 적혀 있어서 여기에 넣지 않는다
    @ViewBuilder
    private func legendItems(_ model: LedgerFlowModel) -> some View {
        LegendSwatch(model.thisLabel, color: Theme.accentStrong, marker: .line)
        if !model.lastSeries.isEmpty {
            LegendSwatch(model.lastLabel, color: Theme.textTertiary, marker: .dashed)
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
    /// 오늘 점 위에 서는 오리의 키
    static let duckHeight: CGFloat = 58

    let thisSeries: [LedgerFlowPoint]
    let lastSeries: [LedgerFlowPoint]
    let todayPoint: LedgerFlowPoint?
    let budget: Won
    let daysInMonth: Int
    let yMax: Int
    /// 금액 축 눈금 (예산 글자와 겹치는 눈금은 뺐다)
    let yTicks: [Int]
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
        // 맨 위 선이 차트 끝에 붙지 않게 12% 여유. 오늘 점 위에는 오리가 설 자리(차트 높이의 1/3)를 남긴다.
        let padded = max(Double(peak) * 1.12, isCurrent ? Double(thisMax) * 1.55 : 0)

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
        let top = max(10_000, Int(padded.rounded(.up)))
        yMax = top
        yTicks = LedgerFlowAxis.ticks(yMax: top, budget: safeBudget)
        xTicks = ticks
        thisLabel = currentLabel
        lastLabel = previousLabel
        subtitle = isCurrent ? "1일부터 오늘까지 쌓인 지출이에요" : "한 달 동안 쌓인 지출이에요"
        accessibilitySummary = summary
        hasData = thisMax > 0 || lastMax > 0
    }
}

/// 소비 흐름 차트의 금액 축 눈금
enum LedgerFlowAxis {
    /// 0부터 보기 좋은 간격(1·2·5 × 10ⁿ)으로 4칸 안팎. 예산이 있으면 그 자리에 "예산 100만"을 따로 적으므로
    /// 예산과 높이 차이가 축의 9%보다 가까운 눈금은 빼서 글자가 겹치지 않게 한다.
    ///
    ///     LedgerFlowAxis.ticks(yMax: 1_120_000, budget: 1_000_000)  // [0, 500_000]
    static func ticks(yMax: Int, budget: Won) -> [Int] {
        guard yMax > 0 else { return [0] }
        let rough = Double(yMax) / 4
        let magnitude = pow(10, (log10(rough)).rounded(.down))
        let residual = rough / magnitude
        let nice: Double
        if residual <= 1 {
            nice = 1
        } else if residual <= 2 {
            nice = 2
        } else if residual <= 5 {
            nice = 5
        } else {
            nice = 10
        }
        let step = max(1, Int((nice * magnitude).rounded()))
        var ticks: [Int] = []
        var value = 0
        while value <= yMax {
            ticks.append(value)
            value += step
        }
        guard budget > 0 else { return ticks }
        let gap = Double(yMax) * 0.09
        return ticks.filter { abs(Double($0 - budget)) >= gap }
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

/// 8. 월별 지출: 최근 6개월 동안 달마다 쓴 돈을 선으로 잇고, 점 위에 금액을 적는다. 보고 있는 달을 진하게.
/// 처음 기록하기 전 달은 점 없이 달 이름만 둔다.
/// - 지난 달: 그 달에 쓴 돈. 이번 달: 오늘까지 쓴 돈 (월말 예측은 하지 않는다).
/// - 다음 달 이후(그 달을 보고 있을 때만 6개월 안에 들어온다): 미리 잡힌 지출(할부·고정 지출)을 옅은 점선으로.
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
                CardHeader(title: "월별 지출", subtitle: model.subtitle)
                chart(model)
                if let note = model.note {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func chart(_ model: LedgerTrendModel) -> some View {
        Chart {
            recordedLine(model)
            scheduledLine(model)
            pointMarks(model)
        }
        .chartXScale(domain: model.labels)
        .chartYScale(domain: 0...model.yMax)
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
        // 점마다 금액을 적으니 금액 축은 감춘다
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .frame(height: 176)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("최근 6개월 월별 지출")
        .accessibilityValue(model.accessibilitySummary)
    }

    /// 기록된 지출 (지난 달 ~ 이번 달): 진한 실선
    @ChartContentBuilder
    private func recordedLine(_ model: LedgerTrendModel) -> some ChartContent {
        ForEach(model.recorded) { point in
            LineMark(
                x: .value("월", point.label),
                y: .value("금액", point.amount),
                series: .value("구분", "recorded")
            )
            .foregroundStyle(Theme.accentStrong)
            .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            .interpolationMethod(.monotone)
        }
    }

    /// 미리 잡힌 지출 (다음 달 이후): 이번 달 점에서 이어지는 옅은 점선
    @ChartContentBuilder
    private func scheduledLine(_ model: LedgerTrendModel) -> some ChartContent {
        ForEach(model.scheduledLine) { point in
            LineMark(
                x: .value("월", point.label),
                y: .value("금액", point.amount),
                series: .value("구분", "scheduled")
            )
            .foregroundStyle(Theme.accentStrong.opacity(0.45))
            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 4]))
            .interpolationMethod(.monotone)
        }
    }

    /// 달마다 점(흰 테두리) + 점 옆 금액 (선을 피해 위·아래·왼쪽 위·오른쪽 위). 보고 있는 달은 크게.
    @ChartContentBuilder
    private func pointMarks(_ model: LedgerTrendModel) -> some ChartContent {
        ForEach(model.points) { point in
            PointMark(
                x: .value("월", point.label),
                y: .value("금액", point.amount)
            )
            .foregroundStyle(Theme.background)
            .symbolSize(point.isFocused ? 150 : 90)
            PointMark(
                x: .value("월", point.label),
                y: .value("금액", point.amount)
            )
            .foregroundStyle(point.isScheduled ? Theme.accentStrong.opacity(0.45) : Theme.accentStrong)
            .symbolSize(point.isFocused ? 70 : 34)
            .annotation(position: point.labelPlacement.annotationPosition, spacing: 4) {
                LedgerTrendValueLabel(point: point)
            }
        }
    }
}

/// 점 위 금액 ("65.2만"). 선이 지나가도 읽히게 카드 색 바탕을 깐다.
private struct LedgerTrendValueLabel: View {
    let point: LedgerTrendPoint

    var body: some View {
        Text(verbatim: WonFormat.compact(point.amount))
            .font(.caption2.weight(point.isFocused ? .bold : .medium))
            .monospacedDigit()
            .foregroundStyle(point.isFocused ? Theme.textPrimary : Theme.textSecondary)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 3)
            .background(Theme.background.opacity(0.85), in: Capsule())
            // 한 달 칸(375pt 화면에서 약 50pt)에 들어가게. 전체 금액은 VoiceOver 가 읽는다.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

/// 한 달 점
private struct LedgerTrendPoint: Identifiable {
    let label: String
    let amount: Won
    let isFocused: Bool
    /// 다음 달 이후: 미리 잡힌 지출
    let isScheduled: Bool
    /// 금액 글자를 점의 어느 쪽에 둘지 (선이 글자를 지나가지 않게)
    var labelPlacement: LedgerTrendLabelPlacement = .above

    var id: String { label }
}

/// 월별 지출 차트에서 점 옆 금액 글자의 자리. 이웃 달로 이어지는 선이 글자를 지나가지 않게 고른다.
///
/// - 양옆이 더 낮거나 비슷하면(봉우리·평지): 점 위
/// - 오르막 한가운데(왼쪽이 낮고 오른쪽이 높다): 왼쪽 위. 선은 왼쪽 아래에서 와서 오른쪽 위로 간다
/// - 내리막 한가운데(왼쪽이 높고 오른쪽이 낮다): 오른쪽 위
/// - 골짜기(양옆이 높거나, 한쪽만 높고 다른 쪽은 비슷하거나 없다): 점 아래.
///   점이 바닥에 너무 붙어 아래 자리가 없으면 위쪽에서 선이 없는 쪽 (양쪽 다 높으면 그냥 위)
enum LedgerTrendLabelPlacement: Equatable {
    case above
    case below
    case aboveLeading
    case aboveTrailing

    /// - Parameters:
    ///   - amounts: 점이 찍힌 달들의 금액 (왼쪽 달부터)
    ///   - yMax: 차트 세로 축의 끝 금액
    static func placements(for amounts: [Int], yMax: Int) -> [LedgerTrendLabelPlacement] {
        let scale = Double(max(yMax, 1))
        // 축 높이의 4% 안쪽 차이는 비슷한 높이로 본다
        let tolerance = scale * 0.04
        // 축 높이의 18%보다 낮은 점은 아래에 글자 놓을 자리가 없다 (달 이름 줄과 겹친다)
        let roomBelow = scale * 0.18

        func slope(from index: Int, to neighbor: Int) -> Int {
            guard amounts.indices.contains(neighbor) else { return 0 }
            let difference = Double(amounts[neighbor] - amounts[index])
            if difference > tolerance { return 1 }
            if difference < -tolerance { return -1 }
            return 0
        }

        return amounts.indices.map { index in
            let left = slope(from: index, to: index - 1)
            let right = slope(from: index, to: index + 1)
            if left < 1 && right < 1 {
                return .above
            }
            if left == -1 && right == 1 {
                return .aboveLeading
            }
            if left == 1 && right == -1 {
                return .aboveTrailing
            }
            // 골짜기
            if Double(amounts[index]) >= roomBelow {
                return .below
            }
            if left == 1 && right == 1 {
                return .above
            }
            return right == 1 ? .aboveLeading : .aboveTrailing
        }
    }

    var annotationPosition: AnnotationPosition {
        switch self {
        case .above:
            return .top
        case .below:
            return .bottom
        case .aboveLeading:
            return .topLeading
        case .aboveTrailing:
            return .topTrailing
        }
    }
}

private struct LedgerTrendModel {
    let points: [LedgerTrendPoint]
    /// 실선으로 이을 점 (이번 달까지)
    let recorded: [LedgerTrendPoint]
    /// 점선으로 이을 점 (이번 달 점 + 다음 달 이후). 다음 달 이후가 없으면 비어 있다.
    let scheduledLine: [LedgerTrendPoint]
    let labels: [String]
    let focusedLabel: String
    let yMax: Int
    let subtitle: String?
    let note: String?
    let accessibilitySummary: String
    let hasData: Bool

    init(totals: [MonthTotals], focused: MonthKey, currentMonth: MonthKey) {
        var points: [LedgerTrendPoint] = []
        var labels: [String] = []
        var summaryParts: [String] = []
        var completedSum: Won = 0
        var completedMonths = 0
        var includesCurrentMonth = false
        for total in totals {
            let label = DateText.monthShort(total.month)
            let isScheduled = total.month > currentMonth
            // 다음 달 이후는 미리 잡힌 금액(예정)을 보여 준다
            let amount = isScheduled ? total.expenseIncludingPending : total.expense
            labels.append(label)
            points.append(LedgerTrendPoint(
                label: label,
                amount: amount,
                isFocused: total.month == focused,
                isScheduled: isScheduled
            ))
            var part = label + " " + WonFormat.full(amount)
            if isScheduled {
                part += " 예정"
            } else if total.month == currentMonth {
                includesCurrentMonth = true
                part += ", 오늘까지"
            }
            summaryParts.append(part)
            // 평균은 다 지나간 달만 (이번 달은 아직 덜 쓴 상태라 평균을 낮춘다)
            if total.month < currentMonth && total.expense > 0 {
                completedSum += total.expense
                completedMonths += 1
            }
        }

        // 처음 기록하기 전 달(지출 0원)은 점을 찍지 않는다 (달 이름만 축에 남는다)
        if let first = points.firstIndex(where: { $0.amount > 0 || $0.isScheduled }) {
            points.removeFirst(first)
            summaryParts.removeFirst(first)
        }
        let peak = points.map(\.amount).max() ?? 0
        // 점 위 금액이 차트 위로 넘치지 않게 30% 여유
        let yMax = max(10_000, Int((Double(peak) * 1.3).rounded(.up)))
        let placements = LedgerTrendLabelPlacement.placements(for: points.map(\.amount), yMax: yMax)
        for index in points.indices {
            points[index].labelPlacement = placements[index]
        }
        let recorded = points.filter { !$0.isScheduled }
        var scheduledLine = points.filter { $0.isScheduled }
        if !scheduledLine.isEmpty, let bridge = recorded.last {
            scheduledLine.insert(bridge, at: 0)
        }

        var notes: [String] = []
        let currentLabel = DateText.monthShort(currentMonth)
        if includesCurrentMonth && recorded.contains(where: { $0.label == currentLabel }) {
            notes.append("이번 달은 오늘까지 쓴 금액이에요")
        }
        if !scheduledLine.isEmpty {
            notes.append("점선은 미리 잡힌 할부·고정 지출이에요")
        }

        self.points = points
        self.recorded = recorded
        self.scheduledLine = scheduledLine
        self.labels = labels
        focusedLabel = DateText.monthShort(focused)
        self.yMax = yMax
        if completedMonths >= 2 {
            subtitle = "한 달에 평균 " + WonFormat.full(completedSum / completedMonths) + " 썼어요"
        } else {
            subtitle = nil
        }
        note = notes.isEmpty ? nil : notes.joined(separator: ". ")
        accessibilitySummary = summaryParts.joined(separator: ". ")
        hasData = points.contains { $0.amount > 0 }
    }
}
