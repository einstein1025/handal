import SwiftUI
import WidgetKit

/// 이번 달 달력 위젯 (큰 크기): 지출·남은 예산, 날짜별 일정 점과 하루 지출, 다음 일정.
struct CalendarWidget: Widget {
    static let kind = "HandalCalendarWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: CalendarWidget.kind, provider: WidgetTimelineProvider()) { entry in
            CalendarWidgetView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("이번 달 달력")
        .description("일정과 하루 지출이 담긴 이번 달 달력이에요")
        .supportedFamilies([.systemLarge])
    }
}

/// 2026년 12월                지출 652,300원
///                       남은 예산 347,700원
/// 일 월 화 수 목 금 토
/// (날짜 격자: 오늘 원, 일정 색 점 최대 3개, 자리가 되면 하루 지출)
/// ─────────────────────────────
/// ● 팀 회의                오늘 오후 2:00
private struct CalendarWidgetView: View {
    let snapshot: WidgetSnapshot

    @Environment(\.widgetRenderingMode) private var renderingMode

    /// 이 높이 이상인 주(행)에만 하루 지출을 적는다 (숫자 + 점 + 금액 한 줄 + 여백)
    private static let minRowHeightForAmounts: CGFloat = 39
    /// 주(행)가 이보다 낮으면 점과 금액을 날짜 쪽으로 조금 당긴다 (여섯 줄인 달, 작은 화면)
    private static let tightRowHeight: CGFloat = 44

    private var ink: WidgetInk { WidgetInk(renderingMode) }
    private var status: BudgetStatus { snapshot.budget }
    /// 여섯 줄인 달은 위아래 여백을 줄여 날짜 줄을 넓힌다 (금액이 아랫줄 날짜에 붙어 보이지 않게)
    private var isSixWeeks: Bool { snapshot.weeks.count > 5 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.bottom, isSixWeeks ? 6 : 10)
            weekdayRow
                .padding(.bottom, isSixWeeks ? 2 : 4)
            grid
            footer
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

    // MARK: Weekdays

    private var weekdayRow: some View {
        HStack(spacing: 0) {
            ForEach(CalendarMath.weekdayOrder(weekStartsOnMonday: snapshot.weekStartsOnMonday), id: \.self) { weekday in
                Text(verbatim: DateText.weekdaySymbol(weekday))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(weekdayColor(weekday))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private func weekdayColor(_ weekday: Int) -> Color {
        guard ink.isFullColor else { return ink.secondary }
        if weekday == 1 { return Theme.sunday }
        if weekday == 7 { return Theme.saturday }
        return Theme.textSecondary
    }

    // MARK: Grid

    private var grid: some View {
        GeometryReader { proxy in
            gridRows(height: proxy.size.height)
        }
    }

    private func gridRows(height: CGFloat) -> some View {
        let rowCount = max(snapshot.weeks.count, 1)
        let rowHeight = max(height, 0) / CGFloat(rowCount)
        let fits = rowHeight >= CalendarWidgetView.minRowHeightForAmounts
        let showsAmounts = fits && snapshot.showsCalendarAmounts && !snapshot.hidesAmounts
        let isTight = rowHeight < CalendarWidgetView.tightRowHeight
        return VStack(spacing: 0) {
            ForEach(Array(snapshot.weeks.enumerated()), id: \.offset) { item in
                weekRow(item.element, showsAmounts: showsAmounts, isTight: isTight)
                    .frame(height: rowHeight)
            }
        }
    }

    private func weekRow(_ days: [DayKey?], showsAmounts: Bool, isTight: Bool) -> some View {
        // 일정이 하나도 없는 주는 점 자리를 비우지 않고 금액을 날짜 바로 아래에 붙인다 (한 줄 안에서는 높이가 같다)
        let hasEvents = days.contains { day in
            guard let day else { return false }
            return !(snapshot.occurrencesByDay[day] ?? []).isEmpty
        }
        return HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { column in
                dayCell(
                    column < days.count ? days[column] : nil,
                    showsDots: hasEvents,
                    showsAmounts: showsAmounts,
                    isTight: isTight
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder
    private func dayCell(_ day: DayKey?, showsDots: Bool, showsAmounts: Bool, isTight: Bool) -> some View {
        if let day {
            Link(destination: HandalDeepLink.day(day).url) {
                makeCell(day, showsDots: showsDots, showsAmounts: showsAmounts, isTight: isTight)
            }
        } else {
            Color.clear
        }
    }

    private func makeCell(
        _ day: DayKey,
        showsDots: Bool,
        showsAmounts: Bool,
        isTight: Bool
    ) -> WidgetCalendarDayCell {
        let amount: (text: String, isPending: Bool)? = showsAmounts ? dayAmount(on: day) : nil
        let dayEvents = snapshot.occurrencesByDay[day] ?? []
        let holidays = snapshot.holidaysByDay[day] ?? []
        return WidgetCalendarDayCell(
            day: day,
            weekday: day.weekday(),
            isToday: day == snapshot.today,
            isHoliday: !holidays.isEmpty,
            eventColors: dayEvents.prefix(3).map { $0.color },
            hasMoreEvents: dayEvents.count > 3,
            showsDots: showsDots,
            isTight: isTight,
            amountText: amount?.text,
            amountIsPending: amount?.isPending ?? false,
            ink: ink
        )
    }

    /// 실제 지출이 있으면 그 금액, 없고 예정 지출만 있으면 예정 금액(옅게)
    private func dayAmount(on day: DayKey) -> (text: String, isPending: Bool)? {
        let actual = snapshot.dailyExpense[day] ?? 0
        if actual > 0 {
            return (WonFormat.compact(actual), false)
        }
        let pending = snapshot.dailyPendingExpense[day] ?? 0
        if pending > 0 {
            return (WonFormat.compact(pending), true)
        }
        return nil
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: isSixWeeks ? 6 : 8) {
            Rectangle()
                .fill(ink.hairline)
                .frame(height: 1)
            nextEventLine
        }
        .padding(.top, isSixWeeks ? 4 : 6)
    }

    @ViewBuilder
    private var nextEventLine: some View {
        if let next = snapshot.nextOccurrence {
            Link(destination: HandalDeepLink.day(max(EventExpander.firstDay(of: next), snapshot.today)).url) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(ink.tinted(next.color.color))
                        .frame(width: 7, height: 7)
                        .widgetAccentable()
                    Text(verbatim: WidgetEventText.title(next))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(ink.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 6)
                    Text(verbatim: WidgetEventText.upcomingDetail(next, now: snapshot.date, today: snapshot.today))
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(snapshot.isInProgress(next) ? ink.accent : ink.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .layoutPriority(1)
                }
                .accessibilityElement(children: .combine)
            }
        } else {
            HStack(spacing: 6) {
                Image(systemName: "calendar")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ink.tertiary)
                Text("다가오는 일정이 없어요")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(ink.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - Day cell

/// 달력 한 칸: 날짜 숫자(오늘은 채운 원) · 일정 색 점 · 하루 지출(짧은 표기)
private struct WidgetCalendarDayCell: View {
    let day: DayKey
    let weekday: Int
    let isToday: Bool
    let isHoliday: Bool
    let eventColors: [PaletteColor]
    let hasMoreEvents: Bool
    let showsDots: Bool
    let isTight: Bool
    let amountText: String?
    let amountIsPending: Bool
    let ink: WidgetInk

    var body: some View {
        // 여백 1 + 숫자 18 + 점 6 + 금액 12 = 37. 숫자 가운데에서 금액 가운데까지 21 이라서
        // 줄이 낮으면 금액이 아랫줄 날짜에 더 가까워 보인다. 그때는 점과 금액을 1 남짓 당긴다
        VStack(spacing: 0) {
            dayNumber
            if showsDots {
                dots
                    .padding(.top, isTight ? 1 : 2)
                    // 오늘 동그라미는 숫자 칸보다 1 커서, 당겼을 때 점이 닿지 않게 조금 내린다
                    .offset(y: isTight && isToday ? 0.67 : 0)
            }
            if let amountText {
                Text(verbatim: amountText)
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(amountIsPending ? ink.secondary : ink.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 1)
                    .padding(.top, isTight && showsDots ? -0.33 : 0)
            }
        }
        .padding(.top, 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var dayNumber: some View {
        Text(verbatim: String(day.day))
            .font(.system(size: 12, weight: isToday ? .bold : .medium))
            .monospacedDigit()
            .foregroundStyle(numberColor)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(width: 20, height: 18)
            .background {
                todayMark
                    .frame(width: 20, height: 20)
            }
    }

    @ViewBuilder
    private var todayMark: some View {
        if isToday {
            if ink.isFullColor {
                Circle()
                    .fill(Theme.today)
            } else {
                Circle()
                    .stroke(Color.primary, lineWidth: 1.5)
                    .widgetAccentable()
            }
        }
    }

    private var numberColor: Color {
        guard ink.isFullColor else { return ink.primary }
        if isToday { return Theme.textOnAccent }
        return Theme.dayNumberColor(weekday: weekday, isHoliday: isHoliday)
    }

    private var dots: some View {
        HStack(spacing: 2) {
            ForEach(Array(eventColors.enumerated()), id: \.offset) { item in
                Circle()
                    .fill(ink.tinted(item.element.color))
                    .frame(width: 4, height: 4)
            }
        }
        .frame(height: 4)
        .widgetAccentable()
    }

    private var accessibilityText: String {
        var parts: [String] = [DateText.dayTitle(day)]
        if isToday {
            parts.append("오늘")
        }
        if isHoliday {
            parts.append("공휴일")
        }
        if !eventColors.isEmpty {
            parts.append(hasMoreEvents ? "일정 여러 개" : "일정 " + String(eventColors.count) + "개")
        }
        if let amountText {
            parts.append((amountIsPending ? "예정 지출 " : "지출 ") + amountText)
        }
        return parts.joined(separator: ", ")
    }
}
