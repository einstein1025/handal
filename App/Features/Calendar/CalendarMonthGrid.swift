import SwiftUI

// MARK: - CalMonthPage

/// 달력 한 페이지(한 달): 4~6주를 화면 폭과 남은 높이에 꽉 채운다.
/// 날짜 아래에 일정, 칸 맨 아래에 그 날 금액 (사용자 요청 2026-12-27). 주 사이에는 아이폰 캘린더처럼 옅은 선.
/// 같은 달이면 다시 그리지 않게 `.equatable()` 을 붙여 쓴다. 저장소 내용이 바뀌면 알아서 다시 그린다.
struct CalMonthPage: View, Equatable {
    let month: MonthKey
    let onSelect: (DayKey) -> Void
    let onAdd: (QuickAddKind, DayKey) -> Void

    nonisolated static func == (lhs: CalMonthPage, rhs: CalMonthPage) -> Bool {
        lhs.month == rhs.month
    }

    @Environment(AppStore.self) private var store

    // 아이폰 캘린더를 재서 맞춘 크기 (사용자 요청 2026-12-27): 숫자 18 · 오늘 동그라미 39 · 띠 16 · 띠 사이 3 · 글자 11 조금 굵게.
    // 아이폰에는 없는 금액 줄이 칸 아래에 있어서, 숫자와 동그라미만 하루에 보이는 일정 수가 줄지 않을 만큼 작게 잡았다.
    // 격자는 상위에서 Dynamic Type 을 xLarge 까지로 묶는다.
    @ScaledMetric(relativeTo: .footnote) private var numberFontSize: CGFloat = 17
    @ScaledMetric(relativeTo: .footnote) private var badgeHeight: CGFloat = 24
    @ScaledMetric(relativeTo: .caption2) private var laneHeight: CGFloat = 16
    @ScaledMetric(relativeTo: .caption2) private var chipFontSize: CGFloat = 11
    @ScaledMetric(relativeTo: .caption2) private var holidayFontSize: CGFloat = 11
    @ScaledMetric(relativeTo: .caption2) private var amountFontSize: CGFloat = 11
    @ScaledMetric(relativeTo: .caption2) private var amountLineHeight: CGFloat = 14

    init(
        month: MonthKey,
        onSelect: @escaping (DayKey) -> Void,
        onAdd: @escaping (QuickAddKind, DayKey) -> Void
    ) {
        self.month = month
        self.onSelect = onSelect
        self.onAdd = onAdd
    }

    var body: some View {
        let weeks = makeWeeks()
        let gridMetrics = metrics
        let today = store.today
        let calendar = store.calendar
        return GeometryReader { proxy in
            CalMonthGridBody(
                month: month,
                weeks: weeks,
                size: proxy.size,
                metrics: gridMetrics,
                today: today,
                calendar: calendar,
                onSelect: onSelect,
                onAdd: onAdd
            )
        }
        .clipped()
        // 아래 여백은 CalendarScreen 이 넘기는 영역 바깥에 둔다.
    }

    private var metrics: CalGridMetrics {
        CalGridMetrics(
            numberFontSize: numberFontSize,
            badgeHeight: badgeHeight,
            laneHeight: laneHeight,
            laneSpacing: 3,
            chipFontSize: chipFontSize,
            holidayFontSize: holidayFontSize,
            amountFontSize: amountFontSize,
            amountLineHeight: amountLineHeight
        )
    }

    /// 이 달의 주별 배치를 한 번에 계산한다 (일정·공휴일·하루 합계는 저장소 캐시에서 읽는다).
    private func makeWeeks() -> [CalWeekLayout] {
        let rows = store.weeks(of: month)
        let order = store.weekdayOrder
        let today = store.today
        let calendar = store.calendar
        let showsAmounts = store.settings.showAmountsInCalendar
        let totals: [DayKey: MonthLedger.DayTotal] = showsAmounts ? store.ledger(for: month).dailyTotals : [:]
        return CalLayoutBuilder.weeks(
            rows: rows,
            weekdayOrder: order,
            today: today,
            occurrencesByDay: occurrencesWithNeighbors(),
            holidaysByDay: store.holidaysByDay(in: month),
            dailyTotals: totals,
            showsAmounts: showsAmounts,
            calendar: calendar
        )
    }
}

extension CalMonthPage {
    /// 이 달의 일정 + 바로 앞뒤 날의 일정. 달이 바뀌는 곳에서도 같은 일정이 이어지는지 보기 위해서다 (칸은 그 달만 그린다).
    private func occurrencesWithNeighbors() -> [DayKey: [EventOccurrence]] {
        var result = store.occurrencesByDay(in: month)
        let first = DayKey(year: month.year, month: month.month, day: 1)
        let last = DayKey(year: month.year, month: month.month, day: month.numberOfDays(calendar: store.calendar))
        for day in [first.adding(days: -1, calendar: store.calendar), last.adding(days: 1, calendar: store.calendar)] {
            result[day] = store.occurrences(on: day)
        }
        return result
    }
}

// MARK: - Grid body

/// 고른 날은 여기서 읽는다. 날을 고르거나 달을 넘겨도 배치는 그대로 두고 그 날이 있는 주만 다시 그린다.
private struct CalMonthGridBody: View {
    let month: MonthKey
    let weeks: [CalWeekLayout]
    let size: CGSize
    let metrics: CalGridMetrics
    let today: DayKey
    let calendar: Calendar
    let onSelect: (DayKey) -> Void
    let onAdd: (QuickAddKind, DayKey) -> Void

    @Environment(AppRouter.self) private var router

    var body: some View {
        if size.width > 1, size.height > 1, !weeks.isEmpty {
            let selectedDay: DayKey? = month.contains(router.selectedDay) ? router.selectedDay : nil
            VStack(spacing: 0) {
                ForEach(weeks) { week in
                    CalWeekRowView(
                        week: week,
                        metrics: metrics,
                        cellWidth: cellWidth,
                        rowHeight: rowHeight,
                        today: today,
                        selectedDay: week.days.contains { $0.day != nil && $0.day == selectedDay } ? selectedDay : nil,
                        calendar: calendar,
                        onSelect: onSelect,
                        onAdd: onAdd
                    )
                    .equatable()
                }
            }
        } else {
            Color.clear
        }
    }

    var cellWidth: CGFloat { size.width / 7 }

    var rowHeight: CGFloat { size.height / CGFloat(max(weeks.count, 1)) }
}

// MARK: - Week row

/// 한 주: 아래층은 누를 수 있는 날짜 칸 7개, 위층은 일정 막대(터치는 아래 칸으로 지나간다).
/// 배치와 고른 날이 그대로면 다시 그리지 않는다 (하는 일은 늘 같으므로 비교에서 뺀다).
private struct CalWeekRowView: View, Equatable {
    let week: CalWeekLayout
    let metrics: CalGridMetrics
    let cellWidth: CGFloat
    let rowHeight: CGFloat
    let today: DayKey
    /// 이 주에 고른 날이 있으면 그 날, 없으면 nil
    let selectedDay: DayKey?
    let calendar: Calendar
    let onSelect: (DayKey) -> Void
    let onAdd: (QuickAddKind, DayKey) -> Void

    nonisolated static func == (lhs: CalWeekRowView, rhs: CalWeekRowView) -> Bool {
        lhs.selectedDay == rhs.selectedDay
            && lhs.today == rhs.today
            && lhs.cellWidth == rhs.cellWidth
            && lhs.rowHeight == rhs.rowHeight
            && lhs.metrics == rhs.metrics
            && lhs.week == rhs.week
    }

    var body: some View {
        let resolved = CalLayoutBuilder.resolve(week: week, metrics: metrics, cellWidth: cellWidth, rowHeight: rowHeight)
        return ZStack(alignment: .topLeading) {
            cells(resolved)
            lanes(plan: resolved.plan)
        }
        .frame(width: rowWidth, height: rowHeight, alignment: .topLeading)
        .overlay(alignment: .top) {
            // 금액이 칸 맨 아래에 있어서, 선이 없으면 다음 주 날짜의 금액처럼 보인다
            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 0.5)
                .accessibilityHidden(true)
        }
    }

    private var rowWidth: CGFloat { cellWidth * 7 }

    private func cells(_ resolved: CalRowResolved) -> some View {
        HStack(spacing: 0) {
            ForEach(week.days, id: \.column) { info in
                CalDayButton(
                    info: info,
                    today: today,
                    selectedDay: selectedDay,
                    amountLines: value(at: info.column, in: resolved.cellAmountLines) ?? 0,
                    metrics: metrics,
                    width: cellWidth,
                    height: rowHeight,
                    calendar: calendar,
                    onSelect: onSelect,
                    onAdd: onAdd
                )
            }
        }
    }

    private func lanes(plan: CalRowPlan) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(plan.pieces) { piece in
                CalPieceView(piece: piece, rect: metrics.rect(for: piece, cellWidth: cellWidth), metrics: metrics)
            }
            ForEach(plan.overflow) { mark in
                CalOverflowView(count: mark.count, rect: metrics.rect(for: mark, cellWidth: cellWidth), metrics: metrics)
            }
            ForEach(plan.dotColumns, id: \.self) { column in
                Circle()
                    .fill(Theme.textTertiary)
                    .frame(width: 5, height: 5)
                    .offset(x: dotX(column: column), y: metrics.topBlock + 1)
            }
        }
        .frame(width: rowWidth, height: rowHeight, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func value<Value>(at column: Int, in list: [Value]) -> Value? {
        list.indices.contains(column) ? list[column] : nil
    }

    private func dotX(column: Int) -> CGFloat {
        CGFloat(column) * cellWidth + cellWidth / 2 - 2.5
    }
}

// MARK: - Lane views

/// 일정 막대 조각 또는 공휴일 이름
private struct CalPieceView: View {
    let piece: CalLanePiece
    let rect: CGRect
    let metrics: CalGridMetrics

    var body: some View {
        content
            .frame(width: rect.width, height: rect.height, alignment: .topLeading)
            .offset(x: rect.minX, y: rect.minY)
    }

    @ViewBuilder
    private var content: some View {
        if piece.item.isHoliday {
            Text(piece.item.title)
                .font(.system(size: metrics.holidayFontSize, weight: .semibold))
                .foregroundStyle(Theme.holiday)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: rect.width, height: rect.height)
        } else {
            CalChipView(
                title: piece.showsTitle ? piece.item.title : nil,
                palette: piece.item.palette,
                roundsLeading: piece.roundsLeading,
                roundsTrailing: piece.roundsTrailing,
                width: rect.width,
                laneHeight: metrics.laneHeight,
                height: rect.height,
                maxLines: piece.extraLanes + 1,
                fontSize: metrics.chipFontSize
            )
        }
    }
}

/// 옅은 색 일정 칩 (아이폰 캘린더처럼 아주 옅은 바탕에 같은 색의 밝은 글자. 사용자 요청 2026-12-27).
/// - 보통: 한 줄. 넘치면 끝을 "…"로 줄인다 (글자 중간에서 끊기지 않게).
/// - 하루짜리 일정이고 그 칸에 줄이 남으면(maxLines > 1): 제목이 한 줄에 들어가면 평소와 같고,
///   안 들어가면 아이폰 기본 캘린더처럼 두 줄까지 보여 준다. 그래도 넘치면 끝을 "…"로 줄인다.
private struct CalChipView: View {
    let title: String?
    let palette: PaletteColor
    let roundsLeading: Bool
    let roundsTrailing: Bool
    let width: CGFloat
    /// 한 줄 칩 높이
    let laneHeight: CGFloat
    /// 쓸 수 있는 높이 (maxLines 가 1 이면 laneHeight 와 같다)
    let height: CGFloat
    let maxLines: Int
    let fontSize: CGFloat

    var body: some View {
        if let title, maxLines > 1 {
            wrappingChip(title)
                .frame(width: width, height: height, alignment: .topLeading)
        } else {
            label
                .frame(width: width, height: height, alignment: .leading)
                .background {
                    shape.fill(palette.eventFill)
                }
                .clipShape(shape)
        }
    }

    /// 한 줄에 다 들어가면 평소 칩과 같은 크기, 길면 두 줄 자리를 꽉 채운다
    /// (글자 높이만큼만 칠하면 바로 아래 일정과의 간격이 다른 곳보다 벌어져 보인다).
    private func wrappingChip(_ title: String) -> some View {
        ViewThatFits(in: .horizontal) {
            chipBody(title, lines: 1, height: laneHeight)
            chipBody(title, lines: maxLines, height: height)
        }
    }

    private func chipBody(_ title: String, lines: Int, height: CGFloat) -> some View {
        Text(title)
            .font(.system(size: fontSize, weight: CalGridStyle.chipFontWeight))
            .foregroundStyle(palette.eventText)
            .lineLimit(lines)
            .truncationMode(.tail)
            .multilineTextAlignment(.leading)
            .padding(.leading, CalGridStyle.chipTextLeading)
            .padding(.trailing, CalGridStyle.chipTextTrailing)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: height)
            .background {
                shape.fill(palette.eventFill)
            }
            .clipShape(shape)
    }

    private var shape: UnevenRoundedRectangle {
        let leading: CGFloat = roundsLeading ? 4 : 0
        let trailing: CGFloat = roundsTrailing ? 4 : 0
        return UnevenRoundedRectangle(
            topLeadingRadius: leading,
            bottomLeadingRadius: leading,
            bottomTrailingRadius: trailing,
            topTrailingRadius: trailing,
            style: .continuous
        )
    }

    @ViewBuilder
    private var label: some View {
        if let title {
            Text(title)
                .font(.system(size: fontSize, weight: CalGridStyle.chipFontWeight))
                .foregroundStyle(palette.eventText)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.leading, CalGridStyle.chipTextLeading)
                .padding(.trailing, CalGridStyle.chipTextTrailing)
        } else {
            Color.clear
        }
    }
}

/// "+2"
private struct CalOverflowView: View {
    let count: Int
    let rect: CGRect
    let metrics: CalGridMetrics

    var body: some View {
        Text(verbatim: "+" + String(count))
            .font(.system(size: metrics.chipFontSize, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
            .fixedSize()
            .padding(.leading, 4)
            .frame(width: rect.width, height: rect.height, alignment: .leading)
            .clipped()
            .offset(x: rect.minX, y: rect.minY)
    }
}

// MARK: - Day cell

/// 누를 수 있는 날짜 칸 (길게 누르면 추가 메뉴 + 그 날 미리보기)
private struct CalDayButton: View {
    let info: CalDayInfo
    let today: DayKey
    let selectedDay: DayKey?
    let amountLines: Int
    let metrics: CalGridMetrics
    let width: CGFloat
    let height: CGFloat
    let calendar: Calendar
    let onSelect: (DayKey) -> Void
    let onAdd: (QuickAddKind, DayKey) -> Void

    var body: some View {
        if let day = info.day {
            dayButton(day)
        } else {
            Color.clear
                .frame(width: width, height: height)
                .accessibilityHidden(true)
        }
    }

    private func dayButton(_ day: DayKey) -> some View {
        let isSelected = day == selectedDay
        let traits: AccessibilityTraits = isSelected ? [.isSelected] : []
        return Button {
            onSelect(day)
        } label: {
            CalDayCellView(
                info: info,
                day: day,
                isToday: day == today,
                isSelected: isSelected,
                amountLines: amountLines,
                metrics: metrics,
                width: width,
                height: height
            )
        }
        .buttonStyle(CalCellPressStyle())
        .contextMenu {
            menuItems(for: day)
        } preview: {
            CalDayPeekCard(info: info, day: day, today: today, calendar: calendar)
        }
        .accessibilityLabel(info.accessibilityText)
        .accessibilityHint("두 번 탭하면 이 날의 일정과 내역을 볼 수 있어요")
        .accessibilityAddTraits(traits)
        .accessibilityAction(named: Text("일정 추가")) { onAdd(.event, day) }
        .accessibilityAction(named: Text("지출 입력")) { onAdd(.expense, day) }
        .accessibilityAction(named: Text("수입 입력")) { onAdd(.income, day) }
    }

    @ViewBuilder
    private func menuItems(for day: DayKey) -> some View {
        Button {
            onAdd(.event, day)
        } label: {
            Label("일정 추가", systemImage: QuickAddKind.event.systemImage)
        }
        Button {
            onAdd(.expense, day)
        } label: {
            Label("지출 입력", systemImage: QuickAddKind.expense.systemImage)
        }
        Button {
            onAdd(.income, day)
        } label: {
            Label("수입 입력", systemImage: QuickAddKind.income.systemImage)
        }
        Divider()
        Button {
            onSelect(day)
        } label: {
            Label("이 날 자세히 보기", systemImage: "list.bullet")
        }
    }
}

/// 날짜 칸의 모습: 맨 위에 날짜 숫자, 맨 아래에 하루 금액 (일정은 그 사이에 놓인다)
private struct CalDayCellView: View {
    let info: CalDayInfo
    let day: DayKey
    let isToday: Bool
    let isSelected: Bool
    let amountLines: Int
    let metrics: CalGridMetrics
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        ZStack(alignment: .top) {
            numberBadge
                .padding(.top, metrics.topPadding)
            amountStack
                .padding(.bottom, metrics.bottomPadding)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(width: width, height: height, alignment: .top)
    }

    private var numberBadge: some View {
        Text(verbatim: String(day.day))
            .font(.system(size: metrics.numberFontSize, weight: numberWeight))
            .monospacedDigit()
            .foregroundStyle(numberColor)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: badgeDiameter, height: metrics.badgeHeight)
            .background {
                // 숫자 줄보다 위아래로 2pt 씩 크다. 줄 높이에는 넣지 않아 일정 자리가 줄지 않는다
                Circle()
                    .fill(badgeFill)
                    .frame(width: badgeDiameter, height: badgeDiameter)
            }
            .animation(Theme.quick, value: isSelected)
    }

    private var badgeDiameter: CGFloat { metrics.badgeHeight + 4 }

    private var numberWeight: Font.Weight {
        isToday || isSelected ? .bold : .semibold
    }

    /// 오늘: 노란 동그라미 + 짙은 숫자. 고른 날: 회색 동그라미.
    private var numberColor: Color {
        if isToday { return Theme.textOnAccent }
        return Theme.dayNumberColor(weekday: info.weekday, isHoliday: !info.holidayNames.isEmpty)
    }

    private var badgeFill: Color {
        if isToday { return Theme.today }
        if isSelected { return Theme.track }
        return Color.clear
    }

    private var amountStack: some View {
        VStack(spacing: 0) {
            ForEach(displayedAmounts) { line in
                Text(line.text)
                    .font(.system(size: metrics.amountFontSize, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(line.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 2)
                    .frame(width: width, height: metrics.amountLineHeight)
            }
        }
        .frame(height: CGFloat(amountLines) * metrics.amountLineHeight, alignment: .bottom)
    }

    /// 수입, 그 아래 지출. 한 줄만 들어가면 지출을 먼저 보여 준다.
    /// 일정보다 앞서 보이지 않게 지출은 회색, 수입은 빨강.
    private var displayedAmounts: [CalAmountLine] {
        guard amountLines > 0 else { return [] }
        var lines: [CalAmountLine] = []
        let hasExpense = info.expense > 0
        if info.income > 0 && (!hasExpense || amountLines >= 2) {
            lines.append(CalAmountLine(
                id: "income",
                text: WonFormat.compactSigned(info.income, kind: .income),
                color: Theme.income
            ))
        }
        if hasExpense {
            lines.append(CalAmountLine(
                id: "expense",
                text: WonFormat.compactSigned(info.expense, kind: .expense),
                color: Theme.textSecondary
            ))
        }
        return Array(lines.suffix(amountLines))
    }
}

private struct CalAmountLine: Identifiable {
    var id: String
    var text: String
    var color: Color
}

/// 칸을 누르는 동안 옅은 둥근 면을 깐다.
private struct CalCellPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.elevated)
                    .padding(2)
                    .opacity(configuration.isPressed ? 1 : 0)
            }
            .contentShape(Rectangle())
            .animation(.easeOut(duration: configuration.isPressed ? 0.08 : 0.25), value: configuration.isPressed)
    }
}

// MARK: - Peek (context menu preview)

/// 날짜를 길게 눌렀을 때 메뉴 위에 뜨는 그 날 미리보기
private struct CalDayPeekCard: View {
    let info: CalDayInfo
    let day: DayKey
    let today: DayKey
    let calendar: Calendar

    private static let maxEvents = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            titleRow
            if !info.holidayNames.isEmpty {
                holidayRow
            }
            eventsBlock
            if info.expense > 0 || info.income > 0 {
                amountsBlock
            }
        }
        .padding(16)
        .frame(width: 280, alignment: .leading)
        .background(Theme.card)
    }

    private var titleRow: some View {
        HStack(spacing: 6) {
            Text(DateText.dayTitle(day, calendar: calendar))
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if day == today {
                TagLabel("오늘", palette: .yellow)
            }
            Spacer(minLength: 0)
        }
    }

    private var holidayRow: some View {
        HStack(spacing: 6) {
            ForEach(info.holidayNames, id: \.self) { name in
                TagLabel(name, palette: .red)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var eventsBlock: some View {
        if info.occurrences.isEmpty {
            Text("일정이 없어요")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(visibleOccurrences) { occurrence in
                    eventLine(occurrence)
                }
                if hiddenCount > 0 {
                    Text(verbatim: "외 " + String(hiddenCount) + "개")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    private var visibleOccurrences: [EventOccurrence] {
        Array(info.occurrences.prefix(CalDayPeekCard.maxEvents))
    }

    private var hiddenCount: Int {
        max(0, info.occurrences.count - CalDayPeekCard.maxEvents)
    }

    private func eventLine(_ occurrence: EventOccurrence) -> some View {
        HStack(spacing: 8) {
            Capsule()
                .fill(occurrence.color.color)
                .frame(width: 4, height: 18)
            Text(CalLayoutBuilder.chipTitle(occurrence.title))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 6)
            Text(timeText(of: occurrence))
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .layoutPriority(1)
        }
    }

    private func timeText(of occurrence: EventOccurrence) -> String {
        let first = EventExpander.firstDay(of: occurrence, calendar: calendar)
        let last = EventExpander.lastDay(of: occurrence, calendar: calendar)
        if first != last {
            return DateText.dayRange(from: first, to: last)
        }
        if occurrence.isAllDay {
            return "하루 종일"
        }
        return DateText.time(occurrence.start)
    }

    private var amountsBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            if info.expense > 0 {
                amountLine(
                    label: info.isPending ? "예정 지출" : "지출",
                    amount: WonFormat.full(info.expense),
                    // 예정 금액은 날짜 시트·달 머리글과 같이 옅은 색
                    color: info.isPending ? Theme.textSecondary : Theme.textPrimary
                )
            }
            if info.income > 0 {
                amountLine(
                    label: info.isPending ? "예정 수입" : "수입",
                    amount: WonFormat.signed(info.income, kind: .income),
                    color: info.isPending ? Theme.textSecondary : Theme.income
                )
            }
        }
    }

    private func amountLine(label: String, amount: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 8)
            Text(amount)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .layoutPriority(1)
        }
    }
}
