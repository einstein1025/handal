import SwiftUI
import Charts

// MARK: - Section header

/// 분석 화면의 제목 줄: 제목, 옆의 작은 설명(범례, 건수), 오른쪽 합계. 한 줄에 안 들어가면 설명이 아래로 내려간다.
struct LedgerAnalysisHeader<Detail: View>: View {
    private let title: String
    private let total: Won
    private let detail: Detail

    /// 상자 없는 화면의 `CardHeader` 제목과 같은 크기
    @ScaledMetric(relativeTo: .title3) private var titleSize: CGFloat = 18

    init(title: String, total: Won, @ViewBuilder detail: () -> Detail) {
        self.title = title
        self.total = total
        self.detail = detail()
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                titleText
                detail
                Spacer(minLength: 8)
                totalText
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    titleText
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    totalText
                }
                detail
            }
        }
    }

    private var titleText: some View {
        Text(verbatim: title)
            .font(.system(size: titleSize, weight: .bold))
            .foregroundStyle(Theme.textPrimary)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
    }

    private var totalText: some View {
        AmountText(total, size: 16, weight: .semibold, keepsSize: true)
            .layoutPriority(1)
    }
}

// MARK: - Flow chart

/// 누적 지출: 이번 달 실선 + 옅은 면, 지난달 점선, 예산 점선, 끝점 (사용자가 준 시안 v4.3, 2026-12-29).
/// 예산을 넘은 구간만 산호색이다. 처음 보일 때 왼쪽부터 한 번 그어진다.
/// 색이 바뀌는 자리와 그어지는 움직임을 정확히 맞추려고 Swift Charts 대신 직접 그린다.
struct LedgerFlowChartCard: View {
    private let ledger: MonthLedger
    private let previous: MonthLedger
    private let budget: Won

    init(ledger: MonthLedger, previous: MonthLedger, budget: Won) {
        self.ledger = ledger
        self.previous = previous
        self.budget = budget
    }

    var body: some View {
        let model = LedgerFlowModel(ledger: ledger, previous: previous, budget: budget)
        VStack(alignment: .leading, spacing: 16) {
            LedgerAnalysisHeader(title: "누적 지출", total: ledger.expenseTotal) {
                legend(model)
            }
            if model.hasData {
                GrowingIn(delay: 0.1) { grown in
                    LedgerFlowPlot(model: model, grown: grown)
                }
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("누적 지출 그래프")
                .accessibilityValue(model.accessibilitySummary)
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

    /// 예산 점선은 세로축에 "예산 100만"이라고 적혀 있어서 여기에 넣지 않는다
    @ViewBuilder
    private func legend(_ model: LedgerFlowModel) -> some View {
        if model.hasData {
            HStack(spacing: 10) {
                LegendSwatch(model.thisLabel, color: Theme.flowLine, marker: .line)
                if !model.lastSeries.isEmpty {
                    LegendSwatch(model.lastLabel, color: Theme.flowLast, marker: .dashed)
                }
            }
        }
    }
}

/// 차트 한 점
private struct LedgerFlowPoint: Identifiable {
    let day: Int
    let amount: Int

    var id: Int { day }
}

/// 누적 지출 그래프에 필요한 값을 한 번에 계산해 둔다.
private struct LedgerFlowModel {
    let thisSeries: [LedgerFlowPoint]
    let lastSeries: [LedgerFlowPoint]
    let budget: Won
    let daysInMonth: Int
    /// 실선이 끝나는 날. 이번 달은 오늘, 지난 달은 말일
    let lastDay: Int
    let yMax: Int
    /// 금액 축 눈금 (예산 글자와 겹치는 눈금은 뺐다)
    let yTicks: [Int]
    let xTicks: [Int]
    let thisLabel: String
    let lastLabel: String
    let accessibilitySummary: String
    let hasData: Bool

    init(ledger: MonthLedger, previous: MonthLedger, budget: Won) {
        let days = max(1, ledger.month.numberOfDays())
        let safeBudget = max(0, budget)

        let current = ledger.cumulativeExpense.map { LedgerFlowPoint(day: $0.day.day, amount: $0.amount) }
        let last = previous.cumulativeExpense
            .filter { $0.day.day <= days }
            .map { LedgerFlowPoint(day: $0.day.day, amount: $0.amount) }

        let thisMax = current.last?.amount ?? 0
        let lastMax = last.last?.amount ?? 0
        let peak = max(thisMax, max(lastMax, safeBudget))
        // 맨 위 선이 그래프 끝에 붙지 않게 12% 여유
        let padded = Double(peak) * 1.12
        let top = max(10_000, Int(padded.rounded(.up)))

        let currentLabel = DateText.monthShort(ledger.month)
        let previousLabel = DateText.monthShort(previous.month)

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
        // 매개변수 budget 이 속성을 가리므로 self 를 붙인다
        self.budget = safeBudget
        daysInMonth = days
        lastDay = throughDay
        yMax = top
        yTicks = LedgerFlowAxis.ticks(yMax: top, budget: safeBudget)
        xTicks = LedgerFlowAxis.dayTicks(daysInMonth: days, highlighted: throughDay)
        thisLabel = currentLabel
        lastLabel = previousLabel
        accessibilitySummary = summary
        hasData = thisMax > 0 || lastMax > 0
    }

    var isOverBudget: Bool {
        budget > 0 && (thisSeries.last?.amount ?? 0) > budget
    }
}

/// 누적 지출 그래프의 축 눈금
enum LedgerFlowAxis {
    /// 0부터 보기 좋은 간격(1·2·5 × 10ⁿ)으로 4칸 안팎. 예산이 있으면 그 자리에 "예산 100만"을 따로 적으므로
    /// 예산과 높이 차이가 축의 13%보다 가까운 눈금은 빼서 큰 글자에서도 겹치지 않게 한다.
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
        let gap = Double(yMax) * 0.13
        return ticks.filter { abs(Double($0 - budget)) >= gap }
    }

    /// 날짜 축에 적을 날. 선이 끝나는 날(오늘 또는 말일)은 꼭 적고, 그와 글자가 겹칠 만큼 가까운 날은 뺀다.
    ///
    ///     LedgerFlowAxis.dayTicks(daysInMonth: 31, highlighted: 28)  // [1, 8, 15, 22, 28]
    static func dayTicks(daysInMonth: Int, highlighted: Int) -> [Int] {
        let usual = [1, 8, 15, 22].filter { abs($0 - highlighted) >= 4 }
        // 말일은 글자가 자리의 왼쪽으로만 뻗어서 하루 더 떨어져야 한다
        let last: [Int] = daysInMonth - highlighted >= 5 ? [daysInMonth] : []
        return (usual + [highlighted] + last).sorted()
    }
}

/// 날짜와 금액을 그래프 안의 자리로 바꾼다.
private struct LedgerFlowScale {
    let size: CGSize
    let daysInMonth: Int
    let yMax: Int

    /// 선의 둥근 끝과 끝점이 그래프 밖으로 나가지 않게 비우는 폭
    private static let leading: CGFloat = 2
    private static let trailing: CGFloat = 6

    func x(_ day: Int) -> CGFloat {
        let width = max(size.width - LedgerFlowScale.leading - LedgerFlowScale.trailing, 0)
        return LedgerFlowScale.leading + width * CGFloat(day - 1) / CGFloat(max(daysInMonth - 1, 1))
    }

    func y(_ amount: Int) -> CGFloat {
        size.height * (1 - CGFloat(amount) / CGFloat(max(yMax, 1)))
    }

    func point(_ point: LedgerFlowPoint) -> CGPoint {
        CGPoint(x: x(point.day), y: y(point.amount))
    }

    func line(_ points: [LedgerFlowPoint]) -> Path {
        guard !points.isEmpty else { return Path() }
        var path = Path()
        path.addLines(points.map { self.point($0) })
        return path
    }

    /// limit 을 넘는 순간부터의 선. 쌓인 금액은 줄지 않으니 넘는 자리는 한 곳뿐이다.
    /// 높이로 잘라 칠하면 조금만 넘었을 때 선이 위아래 두 색으로 갈라진다
    func line(_ points: [LedgerFlowPoint], above limit: Int) -> Path {
        guard let index = points.firstIndex(where: { $0.amount > limit }) else { return Path() }
        let over = self.point(points[index])
        var path = Path()
        if index > 0 {
            let before = points[index - 1]
            let start = self.point(before)
            let part = CGFloat(limit - before.amount) / CGFloat(points[index].amount - before.amount)
            path.move(to: CGPoint(x: start.x + (over.x - start.x) * part, y: y(limit)))
            path.addLine(to: over)
        } else {
            path.move(to: over)
        }
        for next in points.dropFirst(index + 1) {
            path.addLine(to: self.point(next))
        }
        return path
    }

    func area(_ points: [LedgerFlowPoint]) -> Path {
        guard let first = points.first, let last = points.last else { return Path() }
        var path = line(points)
        path.addLine(to: CGPoint(x: x(last.day), y: size.height))
        path.addLine(to: CGPoint(x: x(first.day), y: size.height))
        path.closeSubpath()
        return path
    }

    func horizontal(at amounts: [Int]) -> Path {
        var path = Path()
        for amount in amounts {
            path.move(to: CGPoint(x: 0, y: y(amount)))
            path.addLine(to: CGPoint(x: size.width, y: y(amount)))
        }
        return path
    }
}

/// 그래프와 축 글자. `grown` 이 0에서 1로 가는 동안 선이 왼쪽부터 드러난다.
private struct LedgerFlowPlot: View {
    let model: LedgerFlowModel
    let grown: Double

    private let plotHeight: CGFloat = 112
    private let labelHeight: CGFloat = 16

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                plot
                    .frame(height: plotHeight)
                dayLabels
                    .frame(height: labelHeight)
            }
            amountLabels
        }
    }

    // MARK: Lines

    private var plot: some View {
        GeometryReader { proxy in
            let scale = LedgerFlowScale(size: proxy.size, daysInMonth: model.daysInMonth, yMax: model.yMax)
            ZStack {
                // 예산 글자에 밀려 0 눈금이 빠져도 바닥 선은 긋는다
                scale.horizontal(at: [0] + model.yTicks.filter { $0 > 0 })
                    .stroke(Theme.separator, lineWidth: 0.75)
                if model.budget > 0 {
                    scale.horizontal(at: [model.budget])
                        .stroke(Theme.flowOver.opacity(0.8), style: StrokeStyle(lineWidth: 1.2, dash: [4, 4]))
                }
                series(scale)
                    .clipShape(LedgerFlowWipe(progress: grown))
            }
        }
    }

    private func series(_ scale: LedgerFlowScale) -> some View {
        let style = StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round)
        return ZStack {
            scale.area(model.thisSeries)
                .fill(Theme.flowLine.opacity(0.1))
            scale.line(model.lastSeries)
                .stroke(Theme.flowLast, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round, dash: [3, 4.5]))
            scale.line(model.thisSeries)
                .stroke(Theme.flowLine, style: style)
            if model.isOverBudget {
                scale.line(model.thisSeries, above: model.budget)
                    .stroke(Theme.flowOver, style: style)
            }
            if let end = model.thisSeries.last {
                Circle()
                    .fill(model.isOverBudget ? Theme.flowOver : Theme.flowLine)
                    .overlay {
                        Circle().stroke(Theme.background, lineWidth: 2)
                    }
                    .frame(width: 11, height: 11)
                    .position(scale.point(end))
            }
        }
    }

    // MARK: Labels

    private var dayLabels: some View {
        GeometryReader { proxy in
            let scale = LedgerFlowScale(size: proxy.size, daysInMonth: model.daysInMonth, yMax: model.yMax)
            ZStack(alignment: .topLeading) {
                ForEach(model.xTicks, id: \.self) { day in
                    dayLabel(day)
                        // 폭 0인 칸에 넣어 날짜 자리를 가운데로 (첫날과 말일은 그래프 안쪽으로)
                        .frame(width: 0, height: labelHeight, alignment: dayAlignment(day))
                        .offset(x: scale.x(day))
                }
            }
        }
    }

    private func dayLabel(_ day: Int) -> some View {
        let isLast = day == model.lastDay
        return Text(verbatim: String(day) + "일")
            .font(.caption2.weight(isLast ? .bold : .regular))
            .monospacedDigit()
            .foregroundStyle(isLast ? Theme.textPrimary : Theme.textSecondary)
            .lineLimit(1)
            .fixedSize()
    }

    private func dayAlignment(_ day: Int) -> Alignment {
        if day == 1 { return .leading }
        return day == model.daysInMonth ? .trailing : .center
    }

    /// 금액 축. 칸의 폭은 가장 긴 글자가 정하고, 글자마다 눈금 높이로 내려 놓는다
    private var amountLabels: some View {
        let scale = LedgerFlowScale(
            size: CGSize(width: 0, height: plotHeight),
            daysInMonth: model.daysInMonth,
            yMax: model.yMax
        )
        return ZStack(alignment: .topTrailing) {
            ForEach(model.yTicks, id: \.self) { amount in
                tickLabel(amount)
                    .offset(y: scale.y(amount) - labelHeight / 2)
            }
            // 점선이 얼마인지 같은 색으로 적는다 (사용자 요청 2026-12-07)
            if model.budget > 0 {
                Text(verbatim: "예산 " + WonFormat.compact(model.budget))
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Theme.overText)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(height: labelHeight)
                    .offset(y: scale.y(model.budget) - labelHeight / 2)
            }
        }
        .frame(height: plotHeight, alignment: .top)
    }

    private func tickLabel(_ amount: Int) -> some View {
        Text(verbatim: WonFormat.compact(amount))
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
            .fixedSize()
            .frame(height: labelHeight)
    }
}

/// 왼쪽부터 드러내는 자리. 선의 둥근 끝이 잘리지 않게 그래프보다 조금 크다.
private struct LedgerFlowWipe: Shape {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let area = rect.insetBy(dx: -8, dy: -8)
        return Path(CGRect(x: area.minX, y: area.minY, width: area.width * CGFloat(max(progress, 0)), height: area.height))
    }
}

// MARK: - Trend chart

/// 월별 지출: 최근 6개월 동안 달마다 쓴 돈을 선으로 잇고, 점 위에 금액을 적는다. 보고 있는 달을 진하게.
/// 처음 기록하기 전 달은 점 없이 달 이름만 둔다.
/// - 지난 달: 그 달에 쓴 돈. 이번 달: 오늘까지 쓴 돈 (월말 예측은 하지 않는다).
/// - 다음 달 이후(그 달을 보고 있을 때만 6개월 안에 들어온다): 미리 잡힌 지출(할부·고정 지출)을 옅은 점선으로.
struct LedgerTrendChartCard: View {
    private let model: LedgerTrendModel

    init(model: LedgerTrendModel) {
        self.model = model
    }

    var body: some View {
        if model.hasData {
            Card(spacing: 14) {
                CardHeader(title: "월별 지출", subtitle: model.subtitle)
                chart(model)
                if let note = model.note {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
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
                            .foregroundStyle(label == model.focusedLabel ? Theme.textPrimary : Theme.textSecondary)
                    }
                }
            }
        }
        // 점마다 금액을 적으니 금액 축은 감춘다
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .frame(height: 160)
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
            .foregroundStyle(Theme.flowLine)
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
            .foregroundStyle(Theme.flowLine.opacity(0.45))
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
            .foregroundStyle(point.isScheduled ? Theme.flowLine.opacity(0.45) : Theme.flowLine)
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
struct LedgerTrendPoint: Identifiable {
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
/// - 오르막 한가운데(왼쪽이 낮고 오른쪽이 높다): 왼쪽 위. 선은 왼쪽 아래에서 와서 오른쪽 위로 간다 (완만하면 점 위)
/// - 내리막 한가운데(왼쪽이 높고 오른쪽이 낮다): 오른쪽 위 (완만하면 점 위)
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

        /// 완만하면 점 바로 위에 둬도 선이 글자에 닿지 않는다. 옆으로 비키면 오히려 어느 달 금액인지 헷갈린다
        func isGentle(_ index: Int, lower: Int, higher: Int) -> Bool {
            let back = Double(amounts[index] - amounts[lower])
            let ahead = Double(amounts[higher] - amounts[index])
            return 0.3 * min(back, ahead) + 0.2 * ahead < scale * 0.045
        }

        return amounts.indices.map { index in
            let left = slope(from: index, to: index - 1)
            let right = slope(from: index, to: index + 1)
            if left < 1 && right < 1 {
                return .above
            }
            if left == -1 && right == 1 {
                return isGentle(index, lower: index - 1, higher: index + 1) ? .above : .aboveLeading
            }
            if left == 1 && right == -1 {
                return isGentle(index, lower: index + 1, higher: index - 1) ? .above : .aboveTrailing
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

/// 월별 지출 차트에 필요한 값. 보여 줄 것이 있는지(`hasData`)를 화면이 먼저 알아야 해서 밖에서 만들어 넘긴다.
struct LedgerTrendModel {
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
