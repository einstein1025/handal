import XCTest
@testable import Handal

final class EventExpanderTests: XCTestCase {
    private let december = TestDates.month(2026, 12)

    private func occurrenceDays(_ event: CalendarEvent, from: Date, to: Date) -> [DayKey] {
        EventExpander.occurrences(of: event, from: from, to: to).map { DayKey(date: $0.start) }
    }

    func testWeeklyRepeat() {
        let event = TestFactory.event("스터디", start: TestDates.date(2026, 12, 1, 20), end: TestDates.date(2026, 12, 1, 22), repeatRule: .weekly)
        let days = occurrenceDays(event, from: december.firstDay(), to: december.endDate())
        XCTAssertEqual(days.map { $0.day }, [1, 8, 15, 22, 29])
    }

    func testBiweeklyRepeat() {
        let event = TestFactory.event("청소", start: TestDates.date(2026, 12, 1, 9), end: TestDates.date(2026, 12, 1, 10), repeatRule: .biweekly)
        let days = occurrenceDays(event, from: december.firstDay(), to: december.endDate())
        XCTAssertEqual(days.map { $0.day }, [1, 15, 29])
    }

    func testDailyRepeatEndIsInclusive() {
        let event = TestFactory.event(
            "운동",
            start: TestDates.date(2026, 12, 1, 7),
            end: TestDates.date(2026, 12, 1, 8),
            repeatRule: .daily,
            repeatEnd: TestDates.date(2026, 12, 5, 0)
        )
        let days = occurrenceDays(event, from: december.firstDay(), to: december.endDate())
        XCTAssertEqual(days.map { $0.day }, [1, 2, 3, 4, 5])
    }

    func testWeeklyRepeatEndIsInclusive() {
        let event = TestFactory.event(
            "회의",
            start: TestDates.date(2026, 12, 1, 10),
            end: TestDates.date(2026, 12, 1, 11),
            repeatRule: .weekly,
            repeatEnd: TestDates.date(2026, 12, 15, 0)
        )
        let days = occurrenceDays(event, from: december.firstDay(), to: december.endDate())
        XCTAssertEqual(days.map { $0.day }, [1, 8, 15])
    }

    func testMonthlyOn31stSkipsShortMonths() {
        let event = TestFactory.event("월말 정산", start: TestDates.date(2026, 1, 31, 18), end: TestDates.date(2026, 1, 31, 19), repeatRule: .monthly)
        let days = occurrenceDays(event, from: TestDates.date(2026, 1, 1, 0), to: TestDates.date(2026, 8, 1, 0))
        XCTAssertEqual(days, [
            TestDates.day(2026, 1, 31),
            TestDates.day(2026, 3, 31),
            TestDates.day(2026, 5, 31),
            TestDates.day(2026, 7, 31),
        ])
    }

    func testMonthlyKeepsTime() {
        let event = TestFactory.event("월세", start: TestDates.date(2026, 1, 15, 9, 30), end: TestDates.date(2026, 1, 15, 10), repeatRule: .monthly)
        let occurrences = EventExpander.occurrences(of: event, from: december.firstDay(), to: december.endDate())
        XCTAssertEqual(occurrences.count, 1)
        XCTAssertEqual(occurrences.first?.start, TestDates.date(2026, 12, 15, 9, 30))
        XCTAssertEqual(occurrences.first?.end, TestDates.date(2026, 12, 15, 10))
    }

    func testYearlyFeb29OnlyInLeapYears() {
        let event = TestFactory.event(
            "윤일 기념일",
            start: TestDates.date(2024, 2, 29, 0),
            end: TestDates.date(2024, 2, 29, 0),
            allDay: true,
            repeatRule: .yearly
        )
        let days = occurrenceDays(event, from: TestDates.date(2024, 1, 1, 0), to: TestDates.date(2033, 1, 1, 0))
        XCTAssertEqual(days, [
            TestDates.day(2024, 2, 29),
            TestDates.day(2028, 2, 29),
            TestDates.day(2032, 2, 29),
        ])
    }

    func testYearlyRepeat() {
        let event = TestFactory.event("엄마 생신", start: TestDates.date(2020, 12, 13, 0), end: TestDates.date(2020, 12, 13, 0), allDay: true, repeatRule: .yearly)
        let byDay = EventExpander.occurrencesByDay(events: [event], in: december)
        XCTAssertEqual(Array(byDay.keys), [TestDates.day(2026, 12, 13)])
    }

    func testExcludedDaysAreSkipped() {
        let event = TestFactory.event(
            "스터디",
            start: TestDates.date(2026, 12, 1, 20),
            end: TestDates.date(2026, 12, 1, 22),
            repeatRule: .weekly,
            excluded: [TestDates.day(2026, 12, 8), TestDates.day(2026, 12, 22)]
        )
        let days = occurrenceDays(event, from: december.firstDay(), to: december.endDate())
        XCTAssertEqual(days.map { $0.day }, [1, 15, 29])
    }

    func testMultiDayAllDayEventAppearsInEveryCoveredDay() {
        let trip = TestFactory.event(
            "제주 여행",
            start: TestDates.date(2026, 12, 30, 0),
            end: TestDates.date(2027, 1, 2, 0),
            allDay: true
        )
        let decByDay = EventExpander.occurrencesByDay(events: [trip], in: december)
        XCTAssertEqual(Set(decByDay.keys), [TestDates.day(2026, 12, 30), TestDates.day(2026, 12, 31)])

        let janByDay = EventExpander.occurrencesByDay(events: [trip], in: TestDates.month(2027, 1))
        XCTAssertEqual(Set(janByDay.keys), [TestDates.day(2027, 1, 1), TestDates.day(2027, 1, 2)])
        XCTAssertEqual(janByDay[TestDates.day(2027, 1, 1)]?.first?.title, "제주 여행")
    }

    func testTimedEventCrossingMidnightAndEndingAtMidnight() {
        let lateNight = TestFactory.event("야간 근무", start: TestDates.date(2026, 12, 10, 22), end: TestDates.date(2026, 12, 11, 2))
        let endsAtMidnight = TestFactory.event("파티", start: TestDates.date(2026, 12, 11, 20), end: TestDates.date(2026, 12, 12, 0))
        let byDay = EventExpander.occurrencesByDay(events: [lateNight, endsAtMidnight], in: december)

        XCTAssertEqual(byDay[TestDates.day(2026, 12, 10)]?.map { $0.title }, ["야간 근무"])
        XCTAssertEqual(Set(byDay[TestDates.day(2026, 12, 11)]?.map { $0.title } ?? []), ["야간 근무", "파티"])
        XCTAssertNil(byDay[TestDates.day(2026, 12, 12)])
    }

    func testRepeatingMultiDayEventCoversEachOccurrence() {
        let weekend = TestFactory.event(
            "주말 캠핑",
            start: TestDates.date(2026, 12, 5, 0),
            end: TestDates.date(2026, 12, 6, 0),
            allDay: true,
            repeatRule: .weekly
        )
        let byDay = EventExpander.occurrencesByDay(events: [weekend], in: december)
        let days = byDay.keys.map { $0.day }.sorted()
        XCTAssertEqual(days, [5, 6, 12, 13, 19, 20, 26, 27])
    }

    func testDaySortOrder() {
        let day = TestDates.day(2026, 12, 10)
        let longTrip = TestFactory.event("긴 여행", start: TestDates.date(2026, 12, 8, 0), end: TestDates.date(2026, 12, 14, 0), allDay: true)
        let shortTrip = TestFactory.event("짧은 여행", start: TestDates.date(2026, 12, 8, 0), end: TestDates.date(2026, 12, 11, 0), allDay: true)
        let laterTrip = TestFactory.event("출장", start: TestDates.date(2026, 12, 9, 0), end: TestDates.date(2026, 12, 20, 0), allDay: true)
        let allDay = TestFactory.event("기념일", start: TestDates.date(2026, 12, 10, 0), end: TestDates.date(2026, 12, 10, 0), allDay: true)
        let morning = TestFactory.event("치과", start: TestDates.date(2026, 12, 10, 9), end: TestDates.date(2026, 12, 10, 10))
        let afternoonB = TestFactory.event("나 회의", start: TestDates.date(2026, 12, 10, 14), end: TestDates.date(2026, 12, 10, 15))
        let afternoonA = TestFactory.event("가 회의", start: TestDates.date(2026, 12, 10, 14), end: TestDates.date(2026, 12, 10, 15))

        let events = [afternoonB, morning, allDay, laterTrip, shortTrip, afternoonA, longTrip]
        let titles = EventExpander.occurrences(events: events, on: day).map { $0.title }
        XCTAssertEqual(titles, ["긴 여행", "짧은 여행", "출장", "기념일", "치과", "가 회의", "나 회의"])

        let byDay = EventExpander.occurrencesByDay(events: events, in: december)
        XCTAssertEqual(byDay[day]?.map { $0.title }, titles)
    }

    func testFarFutureQueryOfOldDailyEvent() {
        let event = TestFactory.event("약 먹기", start: TestDates.date(2000, 1, 1, 8), end: TestDates.date(2000, 1, 1, 8, 10), repeatRule: .daily)
        let occurrences = EventExpander.occurrences(of: event, from: december.firstDay(), to: december.endDate())
        XCTAssertEqual(occurrences.count, 31)
        XCTAssertEqual(occurrences.first?.start, TestDates.date(2026, 12, 1, 8))

        let weekly = TestFactory.event("주간 회고", start: TestDates.date(2001, 1, 5, 18), end: TestDates.date(2001, 1, 5, 19), repeatRule: .weekly)
        let weeklyOccurrences = EventExpander.occurrences(of: weekly, from: december.firstDay(), to: december.endDate())
        XCTAssertEqual(weeklyOccurrences.count, 4)
        XCTAssertTrue(weeklyOccurrences.allSatisfy { DayKey(date: $0.start).weekday() == 6 })
    }

    func testNonRepeatingEventOutsideRangeIsExcluded() {
        let event = TestFactory.event("지난 일정", start: TestDates.date(2026, 11, 30, 10), end: TestDates.date(2026, 11, 30, 11))
        XCTAssertTrue(EventExpander.occurrences(of: event, from: december.firstDay(), to: december.endDate()).isEmpty)
    }

    func testUpcomingKeepsTodaysEventsUntilTheyEnd() {
        let now = TestDates.date(2026, 12, 10, 15)
        let ended = TestFactory.event("아침 회의", start: TestDates.date(2026, 12, 10, 9), end: TestDates.date(2026, 12, 10, 10))
        let ongoing = TestFactory.event("워크숍", start: TestDates.date(2026, 12, 10, 14), end: TestDates.date(2026, 12, 10, 16))
        let allDayToday = TestFactory.event("기념일", start: TestDates.date(2026, 12, 10, 0), end: TestDates.date(2026, 12, 10, 0), allDay: true)
        let tomorrow = TestFactory.event("치과", start: TestDates.date(2026, 12, 11, 10), end: TestDates.date(2026, 12, 11, 11))
        let startedYesterday = TestFactory.event("출장", start: TestDates.date(2026, 12, 9, 0), end: TestDates.date(2026, 12, 12, 0), allDay: true)
        let endedYesterday = TestFactory.event("세미나", start: TestDates.date(2026, 12, 8, 0), end: TestDates.date(2026, 12, 9, 0), allDay: true)
        let farAway = TestFactory.event("여행", start: TestDates.date(2027, 2, 1, 10), end: TestDates.date(2027, 2, 1, 11))

        let upcoming = EventExpander.upcoming(
            events: [ended, ongoing, allDayToday, tomorrow, startedYesterday, endedYesterday, farAway],
            after: now,
            limit: 10,
            withinDays: 30
        )
        XCTAssertEqual(upcoming.map { $0.title }, ["출장", "기념일", "워크숍", "치과"])

        let limited = EventExpander.upcoming(events: [ongoing, allDayToday, tomorrow], after: now, limit: 2, withinDays: 30)
        XCTAssertEqual(limited.count, 2)
    }

    func testNextShowsTodaysAllDayEventBeforeLaterDays() {
        // 오늘 하루 종일 일정이 있으면 그날이 되어도 내일 일정에 밀려나지 않는다.
        let now = TestDates.date(2026, 12, 10, 15)
        let allDayToday = TestFactory.event("엄마 생신", start: TestDates.date(2026, 12, 10, 0), end: TestDates.date(2026, 12, 10, 0), allDay: true)
        let tomorrow = TestFactory.event("치과", start: TestDates.date(2026, 12, 11, 10), end: TestDates.date(2026, 12, 11, 11))
        XCTAssertEqual(EventExpander.next(events: [allDayToday, tomorrow], after: now)?.title, "엄마 생신")

        // 밤 11시 59분까지 남아 있다가 자정이 지나면 다음 날 일정으로 넘어간다.
        XCTAssertEqual(EventExpander.next(events: [allDayToday, tomorrow], after: TestDates.date(2026, 12, 10, 23, 59))?.title, "엄마 생신")
        XCTAssertEqual(EventExpander.next(events: [allDayToday, tomorrow], after: TestDates.date(2026, 12, 11, 0))?.title, "치과")
    }

    func testNextPrefersTodaysRemainingTimedEvent() {
        let now = TestDates.date(2026, 12, 10, 15)
        let allDayToday = TestFactory.event("기념일", start: TestDates.date(2026, 12, 10, 0), end: TestDates.date(2026, 12, 10, 0), allDay: true)
        let ongoing = TestFactory.event("워크숍", start: TestDates.date(2026, 12, 10, 14), end: TestDates.date(2026, 12, 10, 16))
        let evening = TestFactory.event("저녁 약속", start: TestDates.date(2026, 12, 10, 19), end: TestDates.date(2026, 12, 10, 21))
        let ended = TestFactory.event("아침 회의", start: TestDates.date(2026, 12, 10, 9), end: TestDates.date(2026, 12, 10, 10))

        XCTAssertEqual(EventExpander.next(events: [allDayToday, ongoing, evening, ended], after: now)?.title, "워크숍")
        XCTAssertEqual(EventExpander.next(events: [allDayToday, evening, ended], after: now)?.title, "저녁 약속")
        // 오늘 시간 일정이 다 끝나면 하루 종일 일정이 남는다.
        XCTAssertEqual(EventExpander.next(events: [allDayToday, evening, ended], after: TestDates.date(2026, 12, 10, 21, 30))?.title, "기념일")
    }

    func testNextKeepsMultiDayEventGoingOnToday() {
        let now = TestDates.date(2026, 12, 20, 10)
        let trip = TestFactory.event("제주 여행", start: TestDates.date(2026, 12, 19, 0), end: TestDates.date(2026, 12, 21, 0), allDay: true)
        let later = TestFactory.event("팀 회의", start: TestDates.date(2026, 12, 21, 10), end: TestDates.date(2026, 12, 21, 11))
        XCTAssertEqual(EventExpander.next(events: [trip, later], after: now)?.title, "제주 여행")
    }

    func testNextSkipsEndedEventsAndFarAwayOnes() {
        let now = TestDates.date(2026, 12, 10, 15)
        let ended = TestFactory.event("아침 회의", start: TestDates.date(2026, 12, 10, 9), end: TestDates.date(2026, 12, 10, 10))
        let tomorrow = TestFactory.event("치과", start: TestDates.date(2026, 12, 11, 10), end: TestDates.date(2026, 12, 11, 11))
        let farAway = TestFactory.event("여행", start: TestDates.date(2027, 2, 1, 10), end: TestDates.date(2027, 2, 1, 11))

        XCTAssertEqual(EventExpander.next(events: [ended, tomorrow, farAway], after: now)?.title, "치과")
        XCTAssertNil(EventExpander.next(events: [ended, farAway], after: now))
    }

    /// 잠금 화면 위젯은 첫날과 마지막 날이 모두 오늘인 하루 종일 일정만 "오늘 하루 종일"로 적는다.
    func testAllDayEventCoversOnlyItsOwnDays() {
        let now = TestDates.date(2026, 12, 25, 9)
        let today = TestDates.day(2026, 12, 25)
        let birthday = TestFactory.event("엄마 생신", start: TestDates.date(2026, 12, 25, 0), end: TestDates.date(2026, 12, 25, 0), allDay: true)
        let trip = TestFactory.event("제주 여행", start: TestDates.date(2026, 12, 25, 0), end: TestDates.date(2026, 12, 27, 0), allDay: true)

        let oneDay = EventExpander.next(events: [birthday], after: now)
        XCTAssertNotNil(oneDay)
        XCTAssertEqual(oneDay.map { EventExpander.firstDay(of: $0) }, today)
        XCTAssertEqual(oneDay.map { EventExpander.lastDay(of: $0) }, today)

        let severalDays = EventExpander.next(events: [trip], after: now)
        XCTAssertNotNil(severalDays)
        XCTAssertEqual(severalDays.map { EventExpander.firstDay(of: $0) }, today)
        XCTAssertEqual(severalDays.map { EventExpander.lastDay(of: $0) }, TestDates.day(2026, 12, 27))
    }

    /// 잠금 화면 일정 위젯은 다음 일정 아래에 그다음 일정을 한 줄 더 보여 준다.
    func testNextListKeepsNextFirstAndNeverRepeatsAnEvent() {
        let now = TestDates.date(2026, 12, 10, 15)
        let trip = TestFactory.event("제주 여행", start: TestDates.date(2026, 12, 9, 0), end: TestDates.date(2026, 12, 12, 0), allDay: true)
        let evening = TestFactory.event("저녁 약속", start: TestDates.date(2026, 12, 10, 19), end: TestDates.date(2026, 12, 10, 21))
        let overnight = TestFactory.event("야간 근무", start: TestDates.date(2026, 12, 10, 22), end: TestDates.date(2026, 12, 11, 6))
        let tomorrow = TestFactory.event("치과", start: TestDates.date(2026, 12, 11, 10), end: TestDates.date(2026, 12, 11, 11))
        let farAway = TestFactory.event("여행", start: TestDates.date(2027, 2, 1, 10), end: TestDates.date(2027, 2, 1, 11))
        let events = [farAway, tomorrow, trip, overnight, evening]

        let all = EventExpander.nextList(events: events, after: now, limit: 10)
        XCTAssertEqual(all.map { $0.title }, ["저녁 약속", "야간 근무", "제주 여행", "치과"])
        XCTAssertEqual(EventExpander.nextList(events: events, after: now, limit: 2).map { $0.title }, ["저녁 약속", "야간 근무"])
        XCTAssertEqual(all.first, EventExpander.next(events: events, after: now))

        XCTAssertEqual(EventExpander.nextList(events: [tomorrow, farAway], after: now, limit: 2).map { $0.title }, ["치과"])
        XCTAssertTrue(EventExpander.nextList(events: [farAway], after: now, limit: 2).isEmpty)
        XCTAssertTrue(EventExpander.nextList(events: events, after: now, limit: 0).isEmpty)
    }

    func testNextListShowsEachRepeatOfTheSameEvent() {
        let now = TestDates.date(2026, 12, 10, 15)
        let daily = TestFactory.event("운동", start: TestDates.date(2026, 12, 1, 7), end: TestDates.date(2026, 12, 1, 8), repeatRule: .daily)
        let list = EventExpander.nextList(events: [daily], after: now, limit: 2)
        XCTAssertEqual(list.map { DayKey(date: $0.start).day }, [11, 12])
    }

    func testOccurrenceLookupByStart() {
        let event = TestFactory.event("스터디", start: TestDates.date(2026, 12, 1, 20), end: TestDates.date(2026, 12, 1, 22), repeatRule: .weekly)
        let found = EventExpander.occurrence(of: event, startingAt: TestDates.date(2026, 12, 15, 20))
        XCTAssertNotNil(found)
        XCTAssertEqual(found?.end, TestDates.date(2026, 12, 15, 22))
        XCTAssertNil(EventExpander.occurrence(of: event, startingAt: TestDates.date(2026, 12, 16, 20)))
    }
}
