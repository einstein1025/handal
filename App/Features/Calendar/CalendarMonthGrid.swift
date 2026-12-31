import SwiftUI

// MARK: - CalMonthPage

/// 달력 한 페이지(한 달). 상세형·스택형이면 격자와 그 아래 하루 내용(`CalDayPanel`), 목록이면 날짜별 목록(`CalAgendaList`).
/// 날짜 아래에 일정(색 점이나 한 줄 이름), 칸 맨 아래에 그 날 금액. 모든 주의 높이가 같고 사이에 선이 없다
/// (사용자가 만든 그림, 2026-12-31).
/// 같은 달이면 다시 그리지 않게 `.equatable()` 을 붙여 쓴다. 저장소 내용이 바뀌면 알아서 다시 그린다.
/// 보기 방식은 밖에서 받는다. 여기서 저장소를 읽으면 곧 버릴 옆 달까지 새 방식으로 한 번 더 그린다.
struct CalMonthPage: View, Equatable {
    private let month: MonthKey
    private let style: CalendarStyle
    private let showsNames: Bool
    private let bottomInset: CGFloat
    private let textSize: DynamicTypeSize

    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ScaledMetric(relativeTo: .caption) private var stackNumberFontSize: CGFloat = 12
    @ScaledMetric(relativeTo: .caption) private var stackBadgeHeight: CGFloat = 20
    @ScaledMetric(relativeTo: .caption2) private var weekdayRowHeight: CGFloat = CalPageLayout.weekdayRowHeight

    /// - Parameters:
    ///   - month: 보여 줄 달
    ///   - style: 상세형·스택형·목록
    ///   - showsNames: 상세형에서 일정 이름을 보여 줄지 (아니면 색 점)
    ///   - bottomInset: 탭 바에 가리는 높이. 마지막 줄 아래에 그만큼 더 비운다
    ///   - textSize: 아이폰에 맞춰 둔 글자 크기. 격자는 xLarge 까지만 커지지만 아래 하루 내용은 더 커진다
    init(month: MonthKey, style: CalendarStyle, showsNames: Bool, bottomInset: CGFloat, textSize: DynamicTypeSize) {
        self.month = month
        self.style = style
        self.showsNames = showsNames
        self.bottomInset = bottomInset
        self.textSize = min(textSize, .accessibility1)
    }

    nonisolated static func == (lhs: CalMonthPage, rhs: CalMonthPage) -> Bool {
        lhs.month == rhs.month && lhs.style == rhs.style && lhs.showsNames == rhs.showsNames
            && lhs.bottomInset == rhs.bottomInset && lhs.textSize == rhs.textSize
    }

    var body: some View {
        let weeks = makeWeeks()
        return GeometryReader { proxy in
            ZStack(alignment: .top) {
                if style == .list {
                    agenda(weeks: weeks)
                        .transition(styleTransition)
                } else {
                    gridPage(weeks: weeks, size: proxy.size)
                        .transition(styleTransition)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
        }
        .clipped()
    }

    /// 보기 방식을 바꾸면 살짝 커지며 바뀐다
    private var styleTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.97, anchor: .top)), removal: .quickFade)
    }

    private func agenda(weeks: [CalWeekLayout]) -> some View {
        CalAgendaList(
            month: month,
            days: CalAgendaBuilder.days(from: weeks),
            restDay: restDay,
            today: store.today,
            bottomInset: bottomInset
        )
        .environment(\.dynamicTypeSize, textSize)
    }

    /// 요일 줄은 달을 넘겨도 제자리에 있게 `CalendarScreen` 이 위에 얹는다. 여기서는 그 자리만 비운다.
    private func gridPage(weeks: [CalWeekLayout], size: CGSize) -> some View {
        CalGridPage(
            month: month,
            weeks: weeks,
            style: style,
            showsNames: showsNames,
            size: CGSize(width: size.width, height: max(size.height - weekdayRowHeight, 0)),
            bottomInset: bottomInset,
            textSize: textSize,
            stackMetrics: CalStackMetrics(numberFontSize: stackNumberFontSize, badgeHeight: stackBadgeHeight),
            today: store.today,
            restDay: restDay,
            calendar: store.calendar
        )
        .padding(.top, weekdayRowHeight)
    }

    /// 이 달로 넘어왔을 때 고르게 되는 날 (`AppRouter.goTo` 와 같은 규칙: 이번 달은 오늘, 다른 달은 1일).
    /// 옆 달을 미리 그릴 때 이 날로 그려 두면, 넘어온 순간 아래 내용이 갑자기 바뀌지 않는다.
    private var restDay: DayKey {
        month == store.currentMonth ? store.today : month.day(1, calendar: store.calendar)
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

// MARK: - Page layout

/// 한 달 화면의 배치 (사용자가 만든 그림에서 쟀다, 2026-12-31)
enum CalPageLayout {
    /// 요일 줄 높이 (기본 글자 크기)
    static let weekdayRowHeight: CGFloat = 28
    /// 격자의 좌우 여백. 첫 칸 숫자의 가운데가 본문 글자와 가까이 선다
    static let sidePadding: CGFloat = 9
    /// 머리글이 탭 바 밑에 있어 내려 줄 때 보이는 하루 내용의 높이
    static let panelReveal: CGFloat = 150
    /// 하루 내용의 머리글("12월 29일 화요일 ›")이 끝나는 자리 (기본 글자 크기)
    static let panelHeaderHeight: CGFloat = 58
    /// 한 칸에 이름을 보여 주는 일정 수. 넘으면 그 아래에 "외 2건" (사용자 요청 2026-12-31)
    static let titleLimit = 2
    /// 색 점의 지름과 한 칸에 찍는 수
    static let dotSize: CGFloat = 5
    static let dotLimit = 4

    /// 한 주의 높이. 화면 크기나 일정 수에 따라 달라지지 않아서 모든 주가 고르다 (사용자 요청 2026-12-31).
    /// - 이름을 켜면: 이름 두 줄, "외 2건" 한 줄, 금액 한 줄이 들어간다. 수입과 지출이 다 있는 날은 이름이 한 줄 준다.
    /// - 끄면: 색 점과 금액 두 줄.
    static func rowHeight(showsNames: Bool, metrics: CalGridMetrics) -> CGFloat {
        if showsNames {
            let lanes = CGFloat(titleLimit + 1)
            return metrics.topBlock + metrics.laneHeight * lanes + metrics.laneSpacing * (lanes - 1)
                + metrics.amountBlock(lines: 1)
        }
        return metrics.topBlock + 2 + dotSize + 5 + metrics.amountBlock(lines: 2)
    }
}

/// 격자의 치수. 아이폰의 글자 크기를 따라 함께 커진다 (상위에서 xLarge 까지로 묶는다).
/// 숫자는 요일 글자(한글, 11pt)와 키가 비슷해 보이는 12 (사용자 요청 2026-12-31. "이대로 좋아"라고 했으니 키우지 않는다).
struct CalGridScale: DynamicProperty {
    @ScaledMetric(relativeTo: .caption) private var numberFontSize: CGFloat = 12
    @ScaledMetric(relativeTo: .caption) private var badgeHeight: CGFloat = 20
    @ScaledMetric(relativeTo: .caption2) private var laneHeight: CGFloat = 15
    @ScaledMetric(relativeTo: .caption2) private var smallFontSize: CGFloat = 11
    @ScaledMetric(relativeTo: .caption2) private var amountLineHeight: CGFloat = 13
    @ScaledMetric(relativeTo: .caption2) var weekdayRowHeight: CGFloat = CalPageLayout.weekdayRowHeight

    var metrics: CalGridMetrics {
        CalGridMetrics(
            numberFontSize: numberFontSize,
            badgeHeight: badgeHeight,
            laneHeight: laneHeight,
            laneSpacing: 2,
            chipFontSize: smallFontSize,
            holidayFontSize: smallFontSize,
            amountFontSize: smallFontSize,
            amountLineHeight: amountLineHeight,
            topPadding: 4,
            // 선이 없으므로 금액이 다음 주 날짜에 붙어 보이지 않게 아래를 조금 더 비운다
            bottomPadding: 8,
            badgeSpacing: 2,
            chipEdgeInset: CalGridStyle.chipInset
        )
    }
}

/// 날짜 칸을 눌렀을 때 하는 일
struct CalDayActions {
    /// 한 번 누르기: 고르기 (이미 고른 날이면 하루 창)
    let select: (DayKey) -> Void
    /// 길게 눌러 "이 날 자세히 보기"
    let open: (DayKey) -> Void
    let add: (QuickAddKind, DayKey) -> Void
}

/// 주 사이의 옅은 선 (스택형과 구독 달력의 예전 모양에서만 쓴다)
struct CalWeekLine: View {
    var body: some View {
        Rectangle()
            .fill(Theme.hairline)
            .frame(height: 0.5)
            .accessibilityHidden(true)
    }
}

// MARK: - Grid page

/// 격자와 그 아래 하루 내용을 함께 위아래로 내려 본다.
/// 고른 날은 여기서 읽는다. 날을 고르거나 달을 넘겨도 배치는 그대로 두고 그 날이 있는 주만 다시 그린다.
private struct CalGridPage: View {
    let month: MonthKey
    let weeks: [CalWeekLayout]
    /// `.detail` 또는 `.stack`
    let style: CalendarStyle
    let showsNames: Bool
    /// 요일 줄을 뺀 자리 (탭 바 밑까지)
    let size: CGSize
    let bottomInset: CGFloat
    let textSize: DynamicTypeSize
    let stackMetrics: CalStackMetrics
    let today: DayKey
    let restDay: DayKey
    let calendar: Calendar

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.monthPagerMotion) private var pagerMotion
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 이 달에서 마지막으로 고른 날. 다른 달로 넘기는 동안에도 아래 내용이 바뀌지 않게 들고 있는다
    @State private var keptDay: DayKey? = nil
    @State private var watch = CalPanelWatch()
    private var scale = CalGridScale()

    init(
        month: MonthKey,
        weeks: [CalWeekLayout],
        style: CalendarStyle,
        showsNames: Bool,
        size: CGSize,
        bottomInset: CGFloat,
        textSize: DynamicTypeSize,
        stackMetrics: CalStackMetrics,
        today: DayKey,
        restDay: DayKey,
        calendar: Calendar
    ) {
        self.month = month
        self.weeks = weeks
        self.style = style
        self.showsNames = showsNames
        self.size = size
        self.bottomInset = bottomInset
        self.textSize = textSize
        self.stackMetrics = stackMetrics
        self.today = today
        self.restDay = restDay
        self.calendar = calendar
    }

    var body: some View {
        let day = shownDay
        ScrollViewReader { scroller in
            ScrollView {
                VStack(spacing: 0) {
                    grid(selectedDay: day, actions: actions(scroller: scroller))
                        .id(CalScrollSpot.top)
                    panel(day)
                }
                .padding(.bottom, 24 + bottomInset)
            }
            .scrollIndicators(.hidden)
            .monthPagerTracksScrolling("calendar-" + month.id, motion: pagerMotion)
            .onChange(of: router.selectedDay, initial: true) { oldDay, newDay in
                keep(newDay, after: oldDay, scroller: scroller)
            }
        }
    }

    private var shownDay: DayKey {
        month.contains(router.selectedDay) ? router.selectedDay : (keptDay ?? restDay)
    }

    /// 다른 달로 넘어가면, 다 넘어간 뒤에 처음 모습(오늘이나 1일, 맨 위)으로 조용히 돌려놓는다.
    private func keep(_ newDay: DayKey, after oldDay: DayKey, scroller: ScrollViewProxy) {
        let isTapped = watch.tappedDay == newDay
        watch.tappedDay = nil
        watch.resetTask?.cancel()
        if month.contains(newDay) {
            keptDay = newDay
            // "오늘"이나 하루 창의 ‹ › 로 옮긴 날은 내려 둔 달력에서 안 보일 수 있다
            if !isTapped, newDay != oldDay, month.contains(oldDay) {
                withAnimation(reduceMotion ? nil : Motion.settle) {
                    scroller.scrollTo(CalScrollSpot.top, anchor: .top)
                }
            }
        } else if keptDay != nil {
            watch.resetTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 900_000_000)
                guard !Task.isCancelled else { return }
                keptDay = nil
                scroller.scrollTo(CalScrollSpot.top, anchor: .top)
            }
        }
    }

    // MARK: Grid

    private func grid(selectedDay: DayKey, actions: CalDayActions) -> some View {
        ZStack(alignment: .top) {
            if style == .stack {
                CalStackGrid(
                    weeks: weeks,
                    metrics: stackMetrics,
                    width: size.width,
                    today: today,
                    selectedDay: selectedDay,
                    calendar: calendar,
                    actions: actions
                )
                .transition(gridTransition)
            } else {
                CalDetailGrid(
                    weeks: weeks,
                    metrics: scale.metrics,
                    showsNames: showsNames,
                    width: size.width,
                    rowHeight: detailRowHeight,
                    today: today,
                    selectedDay: selectedDay,
                    calendar: calendar,
                    actions: actions
                )
                .transition(gridTransition)
            }
        }
        // 월·주나 일정명 표시를 바꾸면 이 높이만 움직여서 아래 하루 내용이 미끄러지듯 올라온다
        .frame(width: size.width, height: gridHeight, alignment: .top)
        .clipped()
    }

    private var gridTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.98, anchor: .top)), removal: .quickFade)
    }

    private var detailRowHeight: CGFloat {
        CalPageLayout.rowHeight(showsNames: showsNames, metrics: scale.metrics)
    }

    private var gridHeight: CGFloat {
        let rowHeight: CGFloat = style == .stack ? stackMetrics.rowHeight : detailRowHeight
        return rowHeight * CGFloat(weeks.count)
    }

    // MARK: Day panel

    private func panel(_ day: DayKey) -> some View {
        // 머리글이 탭 바 위로 다 올라와 있으려면 이만큼은 보여야 한다
        let needed: CGFloat = CalPageLayout.panelHeaderHeight + bottomInset
        return ZStack(alignment: .top) {
            CalDayPanel(day: day)
                .equatable()
                .id(day)
                .transition(panelTransition)
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .environment(\.dynamicTypeSize, textSize)
        // 날짜를 눌렀는데 하루 내용이 탭 바 밑에 있으면 여기까지 보이게 내린다
        .background(alignment: .top) {
            Color.clear
                .frame(width: 1, height: CalPageLayout.panelReveal + bottomInset)
                .id(CalScrollSpot.panel)
        }
        .onGeometryChange(for: Bool.self) { proxy in
            guard let visible = proxy.bounds(of: .scrollView(axis: .vertical)) else { return true }
            return visible.maxY >= needed
        } action: { isVisible in
            watch.isHeaderVisible = isVisible
        }
    }

    private var panelTransition: AnyTransition {
        guard !reduceMotion else {
            return .asymmetric(insertion: .opacity, removal: .quickFade)
        }
        return .asymmetric(insertion: .opacity.combined(with: .offset(y: 10)), removal: .quickFade)
    }

    // MARK: Actions

    private func actions(scroller: ScrollViewProxy) -> CalDayActions {
        CalDayActions(
            select: { day in select(day, scroller: scroller) },
            open: { day in
                watch.tappedDay = day
                router.showDay(day)
            },
            add: { kind, day in
                watch.tappedDay = day
                CalQuickDate.present(kind, on: day, store: store, router: router)
            }
        )
    }

    /// 처음 누르면 아래에 그 날이 나오고, 이미 고른 날을 또 누르면 하루 창이 열린다
    private func select(_ day: DayKey, scroller: ScrollViewProxy) {
        guard day != router.selectedDay else {
            router.showDay(day)
            return
        }
        Haptics.selection()
        watch.tappedDay = day
        withAnimation(reduceMotion ? Theme.quick : Motion.settle) {
            router.selectedDay = day
        }
        guard !watch.isHeaderVisible else { return }
        withAnimation(reduceMotion ? nil : Motion.settle) {
            scroller.scrollTo(CalScrollSpot.panel, anchor: .bottom)
        }
    }
}

private enum CalScrollSpot: Hashable {
    case top
    case panel
}

/// 바뀌어도 화면을 다시 그리지 않도록 상태가 아닌 참조로 둔다.
private final class CalPanelWatch {
    /// 하루 내용의 머리글이 보이는지
    var isHeaderVisible = true
    /// 칸을 눌러 막 고른 날 (그 칸은 이미 보이므로 맨 위로 되돌리지 않는다)
    var tappedDay: DayKey?
    var resetTask: Task<Void, Never>?
}

// MARK: - Detail grid

/// 상세형 격자: 칸마다 일정(이름이나 점)과 금액
struct CalDetailGrid: View {
    let weeks: [CalWeekLayout]
    let metrics: CalGridMetrics
    let showsNames: Bool
    /// 화면 너비 (좌우 여백까지)
    let width: CGFloat
    let rowHeight: CGFloat
    let today: DayKey
    let selectedDay: DayKey
    let calendar: Calendar
    let actions: CalDayActions

    var body: some View {
        VStack(spacing: 0) {
            ForEach(weeks) { week in
                CalWeekRowView(
                    week: week,
                    metrics: metrics,
                    showsNames: showsNames,
                    cellWidth: max(width - CalPageLayout.sidePadding * 2, 0) / 7,
                    rowHeight: rowHeight,
                    today: today,
                    selectedDay: week.contains(selectedDay) ? selectedDay : nil,
                    calendar: calendar,
                    actions: actions
                )
                .equatable()
            }
        }
        .padding(.horizontal, CalPageLayout.sidePadding)
    }
}

// MARK: - Week row

/// 한 주: 아래층은 누를 수 있는 날짜 칸 7개, 위층은 일정 막대(터치는 아래 칸으로 지나간다).
/// 배치와 고른 날이 그대로면 다시 그리지 않는다 (하는 일은 늘 같으므로 비교에서 뺀다).
private struct CalWeekRowView: View, Equatable {
    let week: CalWeekLayout
    let metrics: CalGridMetrics
    let showsNames: Bool
    let cellWidth: CGFloat
    let rowHeight: CGFloat
    let today: DayKey
    /// 이 주에 고른 날이 있으면 그 날, 없으면 nil
    let selectedDay: DayKey?
    let calendar: Calendar
    let actions: CalDayActions

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    nonisolated static func == (lhs: CalWeekRowView, rhs: CalWeekRowView) -> Bool {
        lhs.selectedDay == rhs.selectedDay
            && lhs.today == rhs.today
            && lhs.cellWidth == rhs.cellWidth
            && lhs.rowHeight == rhs.rowHeight
            && lhs.showsNames == rhs.showsNames
            && lhs.metrics == rhs.metrics
            && lhs.week == rhs.week
    }

    var body: some View {
        let resolved = showsNames
            ? CalLayoutBuilder.resolve(
                week: week,
                metrics: metrics,
                cellWidth: cellWidth,
                rowHeight: rowHeight,
                titleLimit: CalPageLayout.titleLimit,
                wrapsLongTitles: false
            )
            : nil
        return ZStack(alignment: .topLeading) {
            cells(resolved)
            if let resolved {
                lanes(plan: resolved.plan)
                    .transition(.opacity)
            }
        }
        .frame(width: rowWidth, height: rowHeight, alignment: .topLeading)
    }

    private var rowWidth: CGFloat { cellWidth * 7 }

    private func cells(_ resolved: CalRowResolved?) -> some View {
        HStack(spacing: 0) {
            ForEach(week.days, id: \.column) { info in
                CalDayButton(
                    info: info,
                    isSelected: info.day != nil && info.day == selectedDay,
                    width: cellWidth,
                    height: rowHeight,
                    calendar: calendar,
                    actions: actions
                ) { day in
                    CalDayCellView(
                        info: info,
                        day: day,
                        isToday: day == today,
                        isSelected: day == selectedDay,
                        amountLines: amountLines(info, resolved),
                        dots: resolved == nil ? CalEventDots.colors(of: info) : [],
                        metrics: metrics,
                        width: cellWidth,
                        height: rowHeight
                    )
                }
            }
        }
    }

    /// 이름을 보여 줄 때는 이름과 겹치지 않는 만큼, 점만 찍을 때는 늘 두 줄까지
    private func amountLines(_ info: CalDayInfo, _ resolved: CalRowResolved?) -> Int {
        guard let resolved else { return info.amountLineCount }
        return resolved.cellAmountLines.indices.contains(info.column) ? resolved.cellAmountLines[info.column] : 0
    }

    private func lanes(plan: CalRowPlan) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(plan.pieces) { piece in
                pieceView(piece)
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
        // 일정을 적거나 지우면 그 띠만 톡 나타나거나 사라지고 나머지는 자리를 옮긴다
        .animation(reduceMotion ? nil : Motion.settle, value: plan.pieces.map(\.id))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func pieceView(_ piece: CalLanePiece) -> some View {
        let rect = metrics.rect(for: piece, cellWidth: cellWidth)
        // 띠는 왼쪽 위에 놓였다가 offset 으로 옮겨지므로, 커지는 가운데도 그만큼 옮겨 준다
        let center = UnitPoint(x: rect.midX / max(rect.width, 1), y: rect.midY / max(rect.height, 1))
        return CalPieceView(piece: piece, rect: rect, metrics: metrics)
            .transition(.scale(scale: 0.8, anchor: center).combined(with: .opacity))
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
                height: rect.height,
                fontSize: metrics.chipFontSize
            )
        }
    }
}

/// 옅은 색 일정 칩 (아이폰 캘린더처럼 아주 옅은 바탕에 같은 색의 밝은 글자. 사용자 요청 2026-12-27).
/// 높이가 고르게 늘 한 줄이다 (사용자 요청 2026-12-31. 전에는 긴 제목이 두 줄이었다). 다 읽고 싶으면 날짜를 누른다.
private struct CalChipView: View {
    /// 이어지는 띠의 뒤쪽 조각이면 nil
    let title: String?
    let palette: PaletteColor
    let roundsLeading: Bool
    let roundsTrailing: Bool
    let width: CGFloat
    let height: CGFloat
    let fontSize: CGFloat

    var body: some View {
        label
            .frame(width: width, height: height, alignment: .leading)
            .background {
                shape.fill(palette.eventFill)
            }
            .clipShape(shape)
    }

    private var shape: UnevenRoundedRectangle {
        let radius: CGFloat = 5
        let leading: CGFloat = roundsLeading ? radius : 0
        let trailing: CGFloat = roundsTrailing ? radius : 0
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
            CalChipTitle(title: title, color: palette.eventText, fontSize: fontSize)
                .padding(.leading, CalGridStyle.chipTextLeading)
        } else {
            Color.clear
        }
    }
}

/// 한 줄 제목. 다 안 들어가면 "…"을 붙이는 대신 끝 글자가 옅어진다. 좁은 칸에서는 "…" 자리만큼 두 글자쯤 더 읽힌다
private struct CalChipTitle: View {
    let title: String
    let color: Color
    let fontSize: CGFloat

    private let fade: CGFloat = 9

    var body: some View {
        ViewThatFits(in: .horizontal) {
            text
                .padding(.trailing, CalGridStyle.chipTextTrailing)
            text
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                .mask {
                    HStack(spacing: 0) {
                        Rectangle()
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: fade)
                    }
                }
        }
    }

    private var text: some View {
        Text(title)
            .font(.system(size: fontSize, weight: CalGridStyle.chipFontWeight))
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
    }
}

/// 날짜 아래의 색 점: 공휴일과 일정마다 하나, 넷까지. 이름은 날짜를 누르면 아래에 나온다
private struct CalEventDots: View {
    let colors: [Color]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(colors.enumerated()), id: \.offset) { _, color in
                Circle()
                    .fill(color)
                    .frame(width: CalPageLayout.dotSize, height: CalPageLayout.dotSize)
            }
        }
        .accessibilityHidden(true)
    }

    static func colors(of info: CalDayInfo) -> [Color] {
        let holiday: [Color] = info.holidayNames.isEmpty ? [] : [Theme.holiday.opacity(0.75)]
        let events = info.occurrences.map { $0.color.color.opacity(0.75) }
        return Array((holiday + events).prefix(CalPageLayout.dotLimit))
    }
}

/// "외 2건". 칸이 아주 좁으면 "+2"
private struct CalOverflowView: View {
    let count: Int
    let rect: CGRect
    let metrics: CalGridMetrics

    var body: some View {
        ViewThatFits(in: .horizontal) {
            label("외 " + String(count) + "건")
            label("+" + String(count))
        }
        // 위의 일정 이름과 글자가 시작하는 자리를 맞춘다
        .padding(.leading, CalGridStyle.chipTextLeading)
        .frame(width: rect.width, height: rect.height, alignment: .leading)
        .clipped()
        .offset(x: rect.minX, y: rect.minY)
    }

    private func label(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: metrics.chipFontSize, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
            .fixedSize()
    }
}

// MARK: - Day cell

/// 누를 수 있는 날짜 칸 (길게 누르면 추가 메뉴 + 그 날 미리보기). 칸의 모습은 보기 방식마다 다르다
struct CalDayButton<Cell: View>: View {
    private let info: CalDayInfo
    private let isSelected: Bool
    private let width: CGFloat
    private let height: CGFloat
    private let calendar: Calendar
    private let actions: CalDayActions
    private let cell: (DayKey) -> Cell

    /// - Parameter cell: 칸의 모습 (이 달의 날짜일 때만 부른다)
    init(
        info: CalDayInfo,
        isSelected: Bool,
        width: CGFloat,
        height: CGFloat,
        calendar: Calendar,
        actions: CalDayActions,
        @ViewBuilder cell: @escaping (DayKey) -> Cell
    ) {
        self.info = info
        self.isSelected = isSelected
        self.width = width
        self.height = height
        self.calendar = calendar
        self.actions = actions
        self.cell = cell
    }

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
        let traits: AccessibilityTraits = isSelected ? [.isSelected] : []
        let hint = isSelected ? "두 번 탭하면 이 날을 크게 열어요" : "두 번 탭하면 달력 아래에 이 날의 일정과 내역이 나와요"
        return Button {
            actions.select(day)
        } label: {
            cell(day)
        }
        .buttonStyle(CalCellPressStyle())
        .contextMenu {
            menuItems(for: day)
        } preview: {
            CalDayPeekCard(info: info, day: day, calendar: calendar)
        }
        .accessibilityLabel(info.accessibilityText)
        .accessibilityHint(hint)
        .accessibilityAddTraits(traits)
        .accessibilityAction(named: Text("이 날 자세히 보기")) { actions.open(day) }
        .accessibilityAction(named: Text("일정 추가")) { actions.add(.event, day) }
        .accessibilityAction(named: Text("지출 입력")) { actions.add(.expense, day) }
        .accessibilityAction(named: Text("수입 입력")) { actions.add(.income, day) }
    }

    @ViewBuilder
    private func menuItems(for day: DayKey) -> some View {
        Button {
            actions.add(.event, day)
        } label: {
            Label("일정 추가", systemImage: QuickAddKind.event.systemImage)
        }
        Button {
            actions.add(.expense, day)
        } label: {
            Label("지출 입력", systemImage: QuickAddKind.expense.systemImage)
        }
        Button {
            actions.add(.income, day)
        } label: {
            Label("수입 입력", systemImage: QuickAddKind.income.systemImage)
        }
        Divider()
        Button {
            actions.open(day)
        } label: {
            Label("이 날 자세히 보기", systemImage: "list.bullet")
        }
    }
}

/// 날짜 칸의 모습: 맨 위에 날짜 숫자, 그 아래 색 점, 맨 아래에 하루 금액 (일정 이름은 위층에 따로 놓인다)
private struct CalDayCellView: View {
    let info: CalDayInfo
    let day: DayKey
    let isToday: Bool
    let isSelected: Bool
    let amountLines: Int
    /// 일정의 색 점 (이름을 보여 줄 때는 비어 있다)
    let dots: [Color]
    let metrics: CalGridMetrics
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        ZStack(alignment: .top) {
            numberBadge
                .padding(.top, metrics.topPadding)
            if !dots.isEmpty {
                CalEventDots(colors: dots)
                    .padding(.top, metrics.topBlock + 2)
                    .transition(.opacity)
            }
            amountStack
                .padding(.bottom, metrics.bottomPadding)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(width: width, height: height, alignment: .top)
    }

    /// 동그라미는 숫자 줄보다 위아래로 1pt 씩 크다. 줄 높이에는 넣지 않아 일정 자리가 줄지 않는다
    private var numberBadge: some View {
        CalDayBadge(
            day: day.day,
            isToday: isToday,
            isSelected: isSelected,
            numberColor: Theme.dayNumberColor(weekday: info.weekday, isHoliday: !info.holidayNames.isEmpty),
            fontSize: metrics.numberFontSize,
            height: metrics.badgeHeight,
            diameter: metrics.badgeHeight + 2
        )
    }

    private var amountStack: some View {
        VStack(spacing: 0) {
            ForEach(displayedAmounts) { line in
                Text(line.text)
                    .font(.system(size: metrics.amountFontSize, weight: isSelected ? .bold : line.weight, design: .rounded))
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
    /// 일정보다 앞서 보이지 않게 지출은 회색, 수입은 빨강. 고른 날만 조금 진하게.
    private var displayedAmounts: [CalAmountLine] {
        guard amountLines > 0 else { return [] }
        var lines: [CalAmountLine] = []
        let hasExpense = info.expense > 0
        if info.income > 0 && (!hasExpense || amountLines >= 2) {
            lines.append(CalAmountLine(
                id: "income",
                text: WonFormat.compactSigned(info.income, kind: .income),
                color: Theme.income,
                weight: .semibold
            ))
        }
        if hasExpense {
            lines.append(CalAmountLine(
                id: "expense",
                text: WonFormat.compactSigned(info.expense, kind: .expense),
                color: isSelected ? Theme.textPrimary : Theme.textSecondary,
                weight: .medium
            ))
        }
        return Array(lines.suffix(amountLines))
    }
}

private struct CalAmountLine: Identifiable {
    var id: String
    var text: String
    var color: Color
    var weight: Font.Weight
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
            Text(CalEventText.short(of: occurrence, calendar: calendar))
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .layoutPriority(1)
        }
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
