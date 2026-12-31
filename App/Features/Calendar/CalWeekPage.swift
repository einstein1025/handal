import SwiftUI

// MARK: - CalWeekPage

/// 한 주만 보는 캘린더 (머리글의 "주"). 한 줄짜리 달력을 옆으로 넘기고, 아래에 고른 날의 내용이 이어진다.
/// 칸의 모양은 한 달 달력과 똑같다. 달이 바뀌는 주에는 앞뒤 달의 날도 함께 보인다.
/// 옆으로 넘기면 고른 요일은 그대로 두고 앞뒤 주로 간다.
struct CalWeekPage: View {
    private let showsNames: Bool
    private let bottomInset: CGFloat
    private let textSize: DynamicTypeSize

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var scale = CalGridScale()

    /// - Parameters:
    ///   - showsNames: 일정 이름을 보여 줄지 (아니면 색 점)
    ///   - bottomInset: 탭 바에 가리는 높이
    ///   - textSize: 아이폰에 맞춰 둔 글자 크기 (격자는 xLarge 까지만, 아래 하루 내용은 더 커진다)
    init(showsNames: Bool, bottomInset: CGFloat, textSize: DynamicTypeSize) {
        self.showsNames = showsNames
        self.bottomInset = bottomInset
        self.textSize = min(textSize, .accessibility1)
    }

    var body: some View {
        let day = router.selectedDay
        GeometryReader { geometry in
            let width = geometry.size.width
            ScrollView {
                VStack(spacing: 0) {
                    if width > 1 {
                        CalWeekStrip(
                            day: day,
                            weekdayOrder: store.weekdayOrder,
                            width: width,
                            showsNames: showsNames,
                            metrics: scale.metrics,
                            actions: actions
                        )
                        // 한 주의 시작 요일을 바꾸면 처음부터 다시 센다
                        .id(store.weekdayOrder)
                    }
                    ZStack(alignment: .top) {
                        CalDayPanel(day: day)
                            .equatable()
                            .id(day)
                            .transition(panelTransition)
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                    .environment(\.dynamicTypeSize, textSize)
                }
                .padding(.bottom, 24 + bottomInset)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.top, scale.weekdayRowHeight)
    }

    private var panelTransition: AnyTransition {
        guard !reduceMotion else {
            return .asymmetric(insertion: .opacity, removal: .quickFade)
        }
        return .asymmetric(insertion: .opacity.combined(with: .offset(y: 10)), removal: .quickFade)
    }

    private var actions: CalDayActions {
        CalDayActions(
            select: { day in select(day) },
            open: { day in router.showDay(day) },
            add: { kind, day in CalQuickDate.present(kind, on: day, store: store, router: router) }
        )
    }

    /// 처음 누르면 아래에 그 날이 나오고, 이미 고른 날을 또 누르면 하루 창이 열린다 (한 달 달력과 같다)
    private func select(_ day: DayKey) {
        guard day != router.selectedDay else {
            router.showDay(day)
            return
        }
        Haptics.selection()
        withAnimation(reduceMotion ? Theme.quick : Motion.settle) {
            router.show(day: day)
        }
    }
}

// MARK: - CalWeekStrip

/// 옆으로 넘기는 한 주. 넘기는 방법은 `MonthPager` 와 같다: 화면이 손가락을 그대로 따라오고, 절반을 넘는 순간 그 주로 바뀐다.
/// 그리는 것은 보고 있는 주와 그 앞뒤뿐이다. 앞뒤 주에도 같은 요일을 미리 골라 두어서 넘어온 순간 동그라미가 튀지 않는다.
private struct CalWeekStrip: View {
    private let weekdayOrder: [Int]
    private let width: CGFloat
    private let showsNames: Bool
    private let metrics: CalGridMetrics
    private let actions: CalDayActions

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 페이지 번호 `CalWeekRange.radius` 에 해당하는 주의 첫날
    @State private var anchor: DayKey
    @State private var position: Int?
    /// 처음 나타난 직후 잠깐은 위치 보고를 무시한다 (첫 배치 중의 보고로 날이 바뀌지 않게)
    @State private var isSyncEnabled = false
    /// 단추로 밀려 가는 중인지. 가는 동안의 위치 보고는 무시한다
    @State private var isSliding = false
    @State private var stepFeedback = 0

    init(
        day: DayKey,
        weekdayOrder: [Int],
        width: CGFloat,
        showsNames: Bool,
        metrics: CalGridMetrics,
        actions: CalDayActions
    ) {
        self.weekdayOrder = weekdayOrder
        self.width = width
        self.showsNames = showsNames
        self.metrics = metrics
        self.actions = actions
        self._anchor = State(initialValue: CalWeekRange.start(of: day, firstWeekday: weekdayOrder.first ?? 1))
        self._position = State(initialValue: CalWeekRange.radius)
    }

    var body: some View {
        let rowHeight = CalPageLayout.rowHeight(showsNames: showsNames, metrics: metrics)
        let selectedDay = router.selectedDay
        let selectedIndex = index(of: selectedDay)
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(CalWeekRange.indices, id: \.self) { index in
                        slot(index, selectedDay: selectedDay, selectedIndex: selectedIndex, rowHeight: rowHeight)
                            .frame(width: width, height: rowHeight)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $position, anchor: .center)
            .scrollIndicators(.hidden)
            .frame(width: width, height: rowHeight)
            .onAppear {
                align(to: router.selectedDay, proxy: proxy)
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 300_000_000)
                    align(to: router.selectedDay, proxy: proxy)
                    isSyncEnabled = true
                }
            }
            .onDisappear {
                isSyncEnabled = false
            }
            .onChange(of: position) { _, newValue in
                handleScroll(to: newValue)
            }
            .onChange(of: selectedDay) { _, newDay in
                follow(newDay, proxy: proxy)
            }
        }
        .sensoryFeedback(.selection, trigger: stepFeedback)
    }

    @ViewBuilder
    private func slot(_ index: Int, selectedDay: DayKey, selectedIndex: Int, rowHeight: CGFloat) -> some View {
        let shown = position ?? selectedIndex
        if abs(index - shown) <= 1 {
            let calendar = store.calendar
            CalDetailGrid(
                weeks: layout(at: index),
                metrics: metrics,
                showsNames: showsNames,
                width: width,
                rowHeight: rowHeight,
                today: store.today,
                selectedDay: selectedDay.adding(days: (index - selectedIndex) * 7, calendar: calendar),
                calendar: calendar,
                actions: actions
            )
            .transition(.identity)
            .accessibilityHidden(index != shown)
        } else {
            Color.clear
        }
    }

    // MARK: Layout

    private func layout(at index: Int) -> [CalWeekLayout] {
        let calendar = store.calendar
        let start = anchor.adding(days: (index - CalWeekRange.radius) * 7, calendar: calendar)
        let days = (0..<7).map { start.adding(days: $0, calendar: calendar) }
        // 앞뒤 하루의 일정까지 넣어야 옆 주로 이어지는 띠의 끝이 맞는다
        var occurrences: [DayKey: [EventOccurrence]] = [:]
        for offset in -1...7 {
            let day = start.adding(days: offset, calendar: calendar)
            occurrences[day] = store.occurrences(on: day)
        }
        let showsAmounts = store.settings.showAmountsInCalendar
        var holidays: [DayKey: [Holiday]] = [:]
        var totals: [DayKey: MonthLedger.DayTotal] = [:]
        for day in days {
            holidays[day] = store.holidays(on: day)
            if showsAmounts {
                totals[day] = store.ledger(for: day.monthKey).dailyTotals[day]
            }
        }
        return CalLayoutBuilder.weeks(
            rows: [days.map { Optional($0) }],
            weekdayOrder: weekdayOrder,
            today: store.today,
            occurrencesByDay: occurrences,
            holidaysByDay: holidays,
            dailyTotals: totals,
            showsAmounts: showsAmounts,
            calendar: calendar
        )
    }

    // MARK: Sync

    private func index(of day: DayKey) -> Int {
        let start = CalWeekRange.start(of: day, firstWeekday: weekdayOrder.first ?? 1, calendar: store.calendar)
        return CalWeekRange.radius + anchor.days(to: start, calendar: store.calendar) / 7
    }

    /// 손으로 넘겨 절반을 넘었을 때: 같은 요일을 고른다
    private func handleScroll(to newValue: Int?) {
        guard let newValue, isSyncEnabled, !isSliding, router.tab == .calendar else { return }
        let steps = newValue - index(of: router.selectedDay)
        guard steps != 0 else { return }
        stepFeedback += 1
        let day = router.selectedDay.adding(days: steps * 7, calendar: store.calendar)
        withAnimation(reduceMotion ? Theme.quick : Motion.settle) {
            router.show(day: day)
        }
    }

    /// 다른 곳에서 날이 바뀌었을 때 (달 화살표, 오늘로, 하루 창의 ‹ ›). 바로 옆 주면 밀려 가고, 멀면 바로 옮긴다
    private func follow(_ day: DayKey, proxy: ScrollViewProxy) {
        let target = index(of: day)
        guard let position, position != target else { return }
        let slides = isSyncEnabled && !reduceMotion && router.sheet == nil && router.tab == .calendar
        guard slides, abs(target - position) == 1, CalWeekRange.indices.contains(target) else {
            align(to: day, proxy: proxy)
            return
        }
        isSliding = true
        withAnimation(.smooth(duration: 0.34)) {
            self.position = target
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 420_000_000)
            isSliding = false
            if self.position != index(of: router.selectedDay) {
                align(to: router.selectedDay, proxy: proxy)
            }
        }
    }

    /// 그 날이 있는 주로 애니메이션 없이 옮긴다. 범위를 벗어나면 그 주를 새 기준으로 삼는다
    private func align(to day: DayKey, proxy: ScrollViewProxy) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            var target = index(of: day)
            if !CalWeekRange.indices.contains(target) {
                anchor = CalWeekRange.start(of: day, firstWeekday: weekdayOrder.first ?? 1, calendar: store.calendar)
                target = CalWeekRange.radius
            }
            position = target
            proxy.scrollTo(target, anchor: .center)
        }
    }
}

/// 넘길 수 있는 주의 범위와 주의 첫날 계산
enum CalWeekRange {
    /// 앞뒤로 이만큼 (두 해). 더 멀리는 달 이름으로 간다
    static let radius = 104
    static let indices = 0..<(radius * 2 + 1)

    /// 그 날이 있는 주의 첫날
    /// - Parameter firstWeekday: 한 주가 시작하는 요일 (1 = 일요일, 2 = 월요일)
    static func start(of day: DayKey, firstWeekday: Int, calendar: Calendar = .app) -> DayKey {
        let back = (day.weekday(calendar: calendar) - firstWeekday + 7) % 7
        return day.adding(days: -back, calendar: calendar)
    }
}
