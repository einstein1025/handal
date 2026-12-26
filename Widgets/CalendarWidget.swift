import SwiftUI
import WidgetKit

/// 이번 달 달력 위젯 (큰 크기): 지출·남은 예산, 날짜마다 일정 이름.
/// 점만 찍으면 무슨 일정인지 알 수 없어서 이름을 적고, 날짜 아래 금액은 뺐다 (사용자 요청 2026-12-26).
struct CalendarWidget: Widget {
    static let kind = "HandalCalendarWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: CalendarWidget.kind, provider: WidgetTimelineProvider()) { entry in
            CalendarWidgetView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("이번 달 달력")
        .description("일정 이름이 보이는 이번 달 달력이에요")
        .supportedFamilies([.systemLarge])
    }
}

/// 2026년 12월                지출 652,300원
///                       남은 예산 347,700원
/// 일 월 화 수 목 금 토
/// (날짜 격자: 오늘 알약, 앱 달력과 같은 일정 띠. 다 안 들어가면 "+2")
private struct CalendarWidgetView: View {
    let snapshot: WidgetSnapshot

    @Environment(\.widgetRenderingMode) private var renderingMode

    /// 다섯 줄인 달은 하루에 일정 세 개, 여섯 줄인 달은 두 개까지 들어간다
    private static let metrics = CalGridMetrics(
        numberFontSize: 12,
        badgeHeight: 15,
        // 일정이 셋인 날에도 마지막 띠와 다음 주 숫자가 붙지 않을 만큼만
        laneHeight: 11,
        laneSpacing: 1,
        chipFontSize: 9,
        holidayFontSize: 9,
        amountFontSize: 9,
        amountLineHeight: 11,
        topPadding: 0,
        bottomPadding: 0,
        badgeSpacing: 1,
        chipInset: 1,
        chipEdgeInset: 1,
        chipTextLeading: 2.5,
        chipTextTrailing: 1
    )

    private var ink: WidgetInk { WidgetInk(renderingMode) }
    private var status: BudgetStatus { snapshot.budget }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.bottom, 5)
            WidgetWeekdayRow(
                weekdayOrder: CalendarMath.weekdayOrder(weekStartsOnMonday: snapshot.weekStartsOnMonday),
                ink: ink
            )
            .padding(.bottom, 2)
            grid
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .containerBackground(for: .widget) {
            Theme.widgetBackground
        }
        .widgetURL(HandalDeepLink.calendar.url)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                // 앱 머리글과 같은 순서: 작은 연도 + 큰 달
                Text(verbatim: String(snapshot.month.year) + "년")
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(ink.secondary)
                Text(verbatim: DateText.monthShort(snapshot.month))
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(ink.primary)
                    .widgetAccentable()
            }
            .lineLimit(1)
            .fixedSize()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(DateText.monthTitle(snapshot.month))
            Spacer(minLength: 8)
            // 금액을 누르면 가계부로 (나머지 빈 곳은 달력)
            Link(destination: HandalDeepLink.ledger(nil).url) {
                VStack(alignment: .trailing, spacing: 2) {
                    figureLine(
                        label: "지출",
                        value: snapshot.amount(status.spent),
                        labelColor: ink.secondary,
                        valueColor: ink.primary
                    )
                    secondFigure
                }
            }
            .accessibilityLabel(figuresAccessibilityText)
        }
    }

    /// "지출 652,300원, 남은 예산 347,700원" (금액 숨기기면 금액을 읽지 않는다)
    private var figuresAccessibilityText: String {
        if snapshot.hidesAmounts {
            guard status.hasBudget else { return "지출 금액 숨김" }
            return "지출 금액 숨김, 예산의 " + WonFormat.percent(status.progress)
        }
        let spentText = "지출 " + WonFormat.full(status.spent)
        guard status.hasBudget else {
            return spentText + ", 수입 " + WonFormat.full(snapshot.monthIncome)
        }
        if snapshot.isOverBudget {
            return spentText + ", 예산 초과 " + WonFormat.full(status.overAmount)
        }
        return spentText + ", 남은 예산 " + WonFormat.full(status.remaining)
    }

    @ViewBuilder
    private var secondFigure: some View {
        if !status.hasBudget {
            figureLine(
                label: "수입",
                value: snapshot.hidesAmounts ? WonFormat.hiddenText : WonFormat.signed(snapshot.monthIncome, kind: .income),
                labelColor: ink.secondary,
                valueColor: ink.tinted(Theme.income)
            )
        } else if snapshot.isOverBudget {
            figureLine(
                label: "예산 초과",
                value: snapshot.amount(status.overAmount),
                labelColor: ink.tinted(Theme.dangerText),
                valueColor: ink.tinted(Theme.dangerText)
            )
        } else {
            figureLine(
                label: "남은 예산",
                value: snapshot.amount(status.remaining),
                labelColor: ink.secondary,
                valueColor: ink.primary
            )
        }
    }

    private func figureLine(label: String, value: String, labelColor: Color, valueColor: Color) -> some View {
        HStack(spacing: 4) {
            Text(verbatim: label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(labelColor)
                .lineLimit(1)
                .fixedSize()
            Text(verbatim: value)
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    // MARK: Grid

    private var grid: some View {
        GeometryReader { proxy in
            let weeks = snapshot.weekLayouts(snapshot.weeks)
            let rowHeight = max(proxy.size.height, 0) / CGFloat(max(weeks.count, 1))
            VStack(spacing: 0) {
                ForEach(weeks) { week in
                    WidgetWeekRow(
                        week: week,
                        metrics: CalendarWidgetView.metrics,
                        size: CGSize(width: proxy.size.width, height: rowHeight),
                        today: snapshot.today,
                        ink: ink
                    )
                }
            }
        }
    }
}
