import Foundation
import WidgetKit

// MARK: - Entry

/// 위젯 타임라인 항목 하나. 그 시각을 기준으로 계산한 값을 담는다.
struct WidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

// MARK: - Snapshot

/// 위젯이 그리는 데 필요한 값 묶음. 모든 위젯 종류가 같은 스냅샷을 쓴다.
/// "오늘", 예정/실제 구분, 아직 기록되지 않은 반복 내역은 모두 `date` 기준으로 계산되어 있다.
struct WidgetSnapshot {
    /// 이 장면의 기준 시각
    let date: Date
    let today: DayKey
    let month: MonthKey
    let hidesAmounts: Bool
    let weekStartsOnMonday: Bool
    /// 이번 달 예산 상태 (spent = 예정 제외 실제 지출)
    let budget: BudgetStatus
    /// 이번 달 실제 수입
    let monthIncome: Won
    /// 오늘 실제 지출
    let todayExpense: Won
    /// 오늘 공휴일 (설정에서 끄면 빈 배열)
    let todayHolidays: [Holiday]
    /// 오늘에 걸친 모든 일정 (하루 안 정렬 순서)
    let todayOccurrences: [EventOccurrence]
    /// 오늘 남은 일정과 7일 안에 시작하는 일정 (시작 순, 최대 3개)
    let upcoming: [EventOccurrence]
    /// 다음 일정 하나 (30일 안). 오늘 남은 시간 일정 → 오늘 하루 종일 일정 → 그 뒤 일정 순으로 고른다.
    let nextOccurrence: EventOccurrence?
    /// 다음 일정 바로 뒤의 일정 (같은 순서, 30일 안)
    let followingOccurrence: EventOccurrence?
    /// 이번 달 달력 격자 (그 달이 아닌 칸은 nil)
    let weeks: [[DayKey?]]
    /// 오늘이 든 한 주 (7일, 달이 바뀌어도 이어진다)
    let weekDays: [DayKey]
    /// 이번 달과 이번 주, 그 바로 앞뒤 날의 일정 (앞뒤 날은 같은 일정의 띠를 잇는지 볼 때 쓴다)
    let occurrencesByDay: [DayKey: [EventOccurrence]]
    /// 이번 달과 이번 주의 공휴일. 설정에서 끄면 비어 있다
    let holidaysByDay: [DayKey: [Holiday]]

    var isOverBudget: Bool { budget.hasBudget && budget.spent > budget.budget }

    /// "12,000원" (금액 숨기기면 "•••••")
    func amount(_ value: Won) -> String {
        hidesAmounts ? WonFormat.hiddenText : WonFormat.full(value)
    }

    /// "1.2만" (금액 숨기기면 "•••••")
    func compactAmount(_ value: Won) -> String {
        hidesAmounts ? WonFormat.hiddenText : WonFormat.compact(value)
    }

    /// 아직 끝나지 않은 오늘 일정 (하루 종일 일정은 하루 내내 남아 있다)
    var remainingTodayOccurrences: [EventOccurrence] {
        todayOccurrences.filter { $0.isAllDay || $0.end > date }
    }

    /// 지금 진행 중인 시간 일정인지
    func isInProgress(_ occurrence: EventOccurrence) -> Bool {
        !occurrence.isAllDay && occurrence.start <= date && date < occurrence.end
    }
}

// MARK: - Builder

/// 앱 데이터로 위젯 스냅샷과 타임라인을 만든다.
enum WidgetSnapshotBuilder {
    /// 하루 안에 추가로 만드는 항목 수 상한 (일정 시작·끝 시각)
    static let maxIntradayEntries = 30
    /// 중간 크기 위젯의 "다가오는 일정" 범위
    static let upcomingWithinDays = 7
    /// "다음 일정" 범위
    static let nextEventWithinDays = 30

    /// 특정 시각 기준 스냅샷
    static func snapshot(data: AppData, date: Date, calendar: Calendar = .app) -> WidgetSnapshot {
        let facts = WidgetDayFacts(data: data, date: date, calendar: calendar)
        return snapshot(data: data, facts: facts, date: date, calendar: calendar)
    }

    /// 지금 → 오늘 남은 일정의 시작·끝 → 자정 → 내일 일정의 시작·끝 → 모레 자정.
    /// 자정이 지나면 새 타임라인을 받는다. 시스템이 새로고침을 늦게 해 줘도 내일 하루는
    /// 날짜·"오늘/내일" 표기·진행 중 일정이 맞게 보이도록 미리 만들어 둔다.
    static func timeline(data: AppData, now: Date, calendar: Calendar = .app) -> Timeline<WidgetEntry> {
        let facts = WidgetDayFacts(data: data, date: now, calendar: calendar)
        var entries: [WidgetEntry] = [
            WidgetEntry(date: now, snapshot: snapshot(data: data, facts: facts, date: now, calendar: calendar))
        ]

        let midnight = facts.today.adding(days: 1, calendar: calendar).date(calendar: calendar)
        // 날짜 계산이 어긋나도 위젯이 새로고침을 쉬지 않고 반복하지 않게 한 시간 뒤에 다시 받는다.
        guard midnight > now else {
            return Timeline(entries: entries, policy: .after(now.addingTimeInterval(60 * 60)))
        }
        entries.append(contentsOf: intradayEntries(data: data, facts: facts, after: now, before: midnight, calendar: calendar))

        let tomorrowFacts = WidgetDayFacts(data: data, date: midnight, calendar: calendar)
        let midnightItem = snapshot(data: data, facts: tomorrowFacts, date: midnight, calendar: calendar)
        entries.append(WidgetEntry(date: midnight, snapshot: midnightItem))

        let nextMidnight = tomorrowFacts.today.adding(days: 1, calendar: calendar).date(calendar: calendar)
        if nextMidnight > midnight {
            entries.append(contentsOf: intradayEntries(data: data, facts: tomorrowFacts, after: midnight, before: nextMidnight, calendar: calendar))
            let dayAfterFacts = WidgetDayFacts(data: data, date: nextMidnight, calendar: calendar)
            let dayAfterItem = snapshot(data: data, facts: dayAfterFacts, date: nextMidnight, calendar: calendar)
            entries.append(WidgetEntry(date: nextMidnight, snapshot: dayAfterItem))
        }
        return Timeline(entries: entries, policy: .after(midnight))
    }

    /// 그날(facts.today) 시간 일정이 시작하거나 끝나는 시각마다 한 장면. start < 시각 < end 인 것만.
    private static func intradayEntries(
        data: AppData,
        facts: WidgetDayFacts,
        after start: Date,
        before end: Date,
        calendar: Calendar
    ) -> [WidgetEntry] {
        var changeTimes = Set<Date>()
        let dayList: [EventOccurrence] = facts.occurrencesByDay[facts.today] ?? []
        for occurrence in dayList where !occurrence.isAllDay {
            if occurrence.start > start && occurrence.start < end {
                changeTimes.insert(occurrence.start)
            }
            if occurrence.end > start && occurrence.end < end {
                changeTimes.insert(occurrence.end)
            }
        }
        var result: [WidgetEntry] = []
        for time in changeTimes.sorted().prefix(maxIntradayEntries) {
            let item = snapshot(data: data, facts: facts, date: time, calendar: calendar)
            result.append(WidgetEntry(date: time, snapshot: item))
        }
        return result
    }

    /// 보여 줄 만한 데이터가 있는지 (위젯 갤러리 미리보기에서 예시 데이터를 쓸지 정할 때)
    static func hasContent(_ data: AppData) -> Bool {
        !data.transactions.isEmpty
            || !data.events.isEmpty
            || !data.recurringRules.isEmpty
            || data.settings.defaultMonthlyBudget > 0
    }

    private static func snapshot(data: AppData, facts: WidgetDayFacts, date: Date, calendar: Calendar) -> WidgetSnapshot {
        let upcoming = EventExpander.upcoming(
            events: data.events,
            after: date,
            limit: 3,
            withinDays: upcomingWithinDays,
            calendar: calendar
        )
        // 오늘 일정(하루 종일 포함)이 있으면 그날 내내 그것을 먼저 보여 준다.
        let nextTwo = EventExpander.nextList(
            events: data.events,
            after: date,
            limit: 2,
            withinDays: nextEventWithinDays,
            calendar: calendar
        )

        return WidgetSnapshot(
            date: date,
            today: facts.today,
            month: facts.month,
            hidesAmounts: data.settings.hideAmountsInWidgets,
            weekStartsOnMonday: data.settings.weekStartsOnMonday,
            budget: facts.budget,
            monthIncome: facts.monthIncome,
            todayExpense: facts.todayExpense,
            todayHolidays: facts.todayHolidays,
            todayOccurrences: facts.occurrencesByDay[facts.today] ?? [],
            upcoming: upcoming,
            nextOccurrence: nextTwo.first,
            followingOccurrence: nextTwo.dropFirst().first,
            weeks: facts.weeks,
            weekDays: facts.weekDays,
            occurrencesByDay: facts.occurrencesByDay,
            holidaysByDay: facts.holidaysByDay
        )
    }
}

/// 하루 동안 바뀌지 않는 값 (가계부·예산·달력). 같은 날의 항목끼리 한 번만 계산한다.
private struct WidgetDayFacts {
    let today: DayKey
    let month: MonthKey
    let budget: BudgetStatus
    let monthIncome: Won
    let todayExpense: Won
    let todayHolidays: [Holiday]
    let weeks: [[DayKey?]]
    let weekDays: [DayKey]
    let occurrencesByDay: [DayKey: [EventOccurrence]]
    let holidaysByDay: [DayKey: [Holiday]]

    init(data: AppData, date: Date, calendar: Calendar) {
        let todayKey = DayKey(date: date, calendar: calendar)
        let monthKey = todayKey.monthKey
        let settings = data.settings
        let ledger = LedgerCalculator.ledger(for: monthKey, data: data, today: date, calendar: calendar)

        today = todayKey
        month = monthKey
        budget = BudgetCalculator.status(settings: settings, ledger: ledger, calendar: calendar)
        monthIncome = ledger.incomeTotal
        todayExpense = ledger.dayTotal(on: todayKey).expense

        weeks = CalendarMath.weeks(of: monthKey, weekStartsOnMonday: settings.weekStartsOnMonday, calendar: calendar)

        let column = CalendarMath.column(
            ofWeekday: todayKey.weekday(calendar: calendar),
            weekStartsOnMonday: settings.weekStartsOnMonday
        )
        let week = (0..<7).map { todayKey.adding(days: $0 - column, calendar: calendar) }
        weekDays = week

        // 달을 벗어나는 이번 주 날짜와, 띠가 이어지는지 볼 앞뒤 날도 채운다
        let monthDays = monthKey.days(calendar: calendar)
        var outside: Set<DayKey> = []
        for days in [week, monthDays] {
            guard let first = days.first, let last = days.last else { continue }
            outside.formUnion(days)
            outside.insert(first.adding(days: -1, calendar: calendar))
            outside.insert(last.adding(days: 1, calendar: calendar))
        }
        outside = outside.filter { $0.monthKey != monthKey }

        var occurrences = EventExpander.occurrencesByDay(events: data.events, in: monthKey, calendar: calendar)
        for day in outside {
            occurrences[day] = EventExpander.occurrences(events: data.events, on: day, calendar: calendar)
        }
        occurrencesByDay = occurrences

        var holidays: [DayKey: [Holiday]] = [:]
        if settings.showHolidays {
            holidays = KoreanHolidays.holidaysByDay(in: monthKey)
            for day in week where day.monthKey != monthKey {
                holidays[day] = KoreanHolidays.holidays(on: day)
            }
        }
        holidaysByDay = holidays
        todayHolidays = holidays[todayKey] ?? []
    }
}

// MARK: - Provider

/// 모든 한달 위젯이 함께 쓰는 타임라인 공급자. App Group 의 데이터 파일을 읽기만 한다.
struct WidgetTimelineProvider: TimelineProvider {
    typealias Entry = WidgetEntry

    func placeholder(in context: Context) -> WidgetEntry {
        let now = Date()
        let sample = SampleData.make(now: now)
        return WidgetEntry(date: now, snapshot: WidgetSnapshotBuilder.snapshot(data: sample, date: now))
    }

    func getSnapshot(in context: Context, completion: @escaping (WidgetEntry) -> Void) {
        let now = Date()
        var data = DataFileStore.shared.load()
        // 위젯 갤러리에서 아직 기록이 없으면 예시 데이터로 보여 준다.
        if context.isPreview && !WidgetSnapshotBuilder.hasContent(data) {
            data = SampleData.make(now: now)
        }
        completion(WidgetEntry(date: now, snapshot: WidgetSnapshotBuilder.snapshot(data: data, date: now)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WidgetEntry>) -> Void) {
        let data = DataFileStore.shared.load()
        completion(WidgetSnapshotBuilder.timeline(data: data, now: Date()))
    }
}
