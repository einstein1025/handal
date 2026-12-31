import XCTest
@testable import Handal

/// 달력 탭의 세 가지 보기(상세형·스택형·목록)에서 화면 없이 확인할 수 있는 계산
final class CalendarViewsTests: XCTestCase {
    // MARK: - 상세형 한 주의 높이

    private let metrics = CalGridMetrics(
        numberFontSize: 12,
        badgeHeight: 20,
        laneHeight: 16,
        laneSpacing: 3,
        chipFontSize: 11,
        holidayFontSize: 11,
        amountFontSize: 11,
        amountLineHeight: 14
    )

    /// 이름을 켜면 어느 주든 이름 두 줄과 "외 2건", 금액이 겹치지 않고 들어간다
    func testNameRowsFitTwoTitlesTheRestAndTheAmount() {
        let height = CalPageLayout.rowHeight(showsNames: true, metrics: metrics)
        XCTAssertEqual(metrics.laneCapacity(rowHeight: height, amountLines: 1), CalPageLayout.titleLimit + 1)
        // 수입과 지출이 다 있는 날에도 이름 두 줄은 들어간다
        XCTAssertEqual(metrics.laneCapacity(rowHeight: height, amountLines: 2), CalPageLayout.titleLimit)
    }

    /// 이름을 끄면 줄이 낮아져 아래 하루 내용이 더 보인다
    func testDotRowsAreShorterAndFitBothAmounts() {
        let dots = CalPageLayout.rowHeight(showsNames: false, metrics: metrics)
        XCTAssertLessThan(dots, CalPageLayout.rowHeight(showsNames: true, metrics: metrics))
        let dotsEnd = metrics.topBlock + 2 + CalPageLayout.dotSize
        XCTAssertGreaterThan(dots - metrics.amountBlock(lines: 2), dotsEnd)
    }

    /// 한 칸에 이름은 두 개까지, 나머지는 "외 N건" (사용자 요청 2026-12-31)
    func testCellsShowTwoTitlesAndCountTheRest() {
        let items = (0..<4).map { item("일정\($0)", 4, 4, lane: $0) } + [item("다른 날", 6, 6)]
        let plan = CalLayoutBuilder.plan(
            items: items,
            capacities: Array(repeating: 3, count: 7),
            titleLimit: 2,
            wrapsLongTitles: false
        ) { _ in true }
        XCTAssertEqual(plan.pieces.filter { $0.startColumn == 4 }.count, 2)
        XCTAssertEqual(plan.overflow.map(\.column), [4])
        XCTAssertEqual(plan.overflow.first?.count, 2)
        // 제목이 길어도 모두 한 줄이라 높이가 고르다
        XCTAssertTrue(plan.pieces.allSatisfy { $0.extraLanes == 0 })
    }

    /// 자리가 남아도 셋째 일정은 이름 대신 "외 1건"
    func testThirdTitleIsCountedEvenWithRoom() {
        let items = (0..<3).map { item("일정\($0)", 2, 2, lane: $0) }
        let plan = CalLayoutBuilder.plan(
            items: items,
            capacities: Array(repeating: 6, count: 7),
            titleLimit: 2,
            wrapsLongTitles: false
        ) { _ in false }
        XCTAssertEqual(plan.pieces.count, 2)
        XCTAssertEqual(plan.overflow.first?.count, 1)
        // 두 개뿐이면 그대로 다 보인다
        let two = CalLayoutBuilder.plan(
            items: Array(items.prefix(2)),
            capacities: Array(repeating: 6, count: 7),
            titleLimit: 2,
            wrapsLongTitles: false
        ) { _ in false }
        XCTAssertEqual(two.pieces.count, 2)
        XCTAssertTrue(two.overflow.isEmpty)
    }

    // MARK: - 주 보기

    func testWeekStartsOnTheChosenWeekday() {
        // 2026-12-31 은 목요일
        let day = TestDates.day(2026, 12, 31)
        XCTAssertEqual(CalWeekRange.start(of: day, firstWeekday: 1, calendar: TestDates.calendar), TestDates.day(2026, 12, 27))
        XCTAssertEqual(CalWeekRange.start(of: day, firstWeekday: 2, calendar: TestDates.calendar), TestDates.day(2026, 12, 28))
        let sunday = TestDates.day(2026, 12, 27)
        XCTAssertEqual(CalWeekRange.start(of: sunday, firstWeekday: 1, calendar: TestDates.calendar), sunday)
        XCTAssertEqual(CalWeekRange.start(of: sunday, firstWeekday: 2, calendar: TestDates.calendar), TestDates.day(2026, 12, 21))
    }

    // MARK: - 스택형 막대

    private func item(_ id: String, _ start: Int, _ end: Int, lane: Int = 0, isHoliday: Bool = false, toNext: Bool = false) -> CalLaneItem {
        CalLaneItem(
            id: id,
            title: id,
            palette: .blue,
            isHoliday: isHoliday,
            startColumn: start,
            endColumn: end,
            lane: lane,
            continuesFromPrevious: false,
            continuesToNext: toNext
        )
    }

    func testStackBarsSkipHolidaysAndCloseTheGap() {
        let bars = CalStackLayout.bars(for: [
            item("성탄절", 2, 2, lane: 0, isHoliday: true),
            item("여행", 1, 3, lane: 1),
            item("회의", 1, 1, lane: 0),
        ])
        XCTAssertEqual(bars.map(\.id), ["여행", "회의"])
        XCTAssertEqual(bars.map(\.lane), [0, 1])
        XCTAssertEqual(bars.first?.startColumn, 1)
        XCTAssertEqual(bars.first?.endColumn, 3)
    }

    func testStackBarsShowAtMostThreeADay() {
        let items = (0..<5).map { item("일정\($0)", 4, 4, lane: $0) } + [item("다른 날", 6, 6)]
        let bars = CalStackLayout.bars(for: items)
        XCTAssertEqual(bars.map(\.id), ["일정0", "일정1", "일정2", "다른 날"])
        XCTAssertEqual(bars.map(\.lane), [0, 1, 2, 0])
    }

    func testStackBarsStayOpenWhereTheEventContinues() {
        let bars = CalStackLayout.bars(for: [item("여행", 5, 6, toNext: true)])
        XCTAssertEqual(bars.first?.roundsLeading, true)
        XCTAssertEqual(bars.first?.roundsTrailing, false)

        let stack = CalStackMetrics(numberFontSize: 15, badgeHeight: 22)
        let rect = stack.rect(for: bars[0], cellWidth: 50)
        XCTAssertEqual(rect.maxX, 350)
        XCTAssertGreaterThan(rect.minX, 250)
        XCTAssertLessThan(rect.maxY, stack.rowHeight)
    }

    // MARK: - 목록

    private func info(_ day: DayKey?, holidays: [String] = [], expense: Won = 0) -> CalDayInfo {
        CalDayInfo(
            column: 0,
            day: day,
            weekday: 1,
            holidayNames: holidays,
            occurrences: [],
            expense: expense,
            income: 0,
            isPending: false,
            accessibilityText: ""
        )
    }

    func testAgendaKeepsOnlyDaysWithSomething() {
        let spent = TestDates.day(2026, 12, 3)
        let holiday = TestDates.day(2026, 12, 25)
        let weeks = [
            CalWeekLayout(id: 0, days: [info(nil), info(TestDates.day(2026, 12, 1)), info(spent, expense: 5_000)], items: []),
            CalWeekLayout(id: 1, days: [info(holiday, holidays: ["성탄절"])], items: []),
        ]
        let days = CalAgendaBuilder.days(from: weeks)
        XCTAssertEqual(days.map(\.day), [spent, holiday])

        // 그 날이 없으면 바로 다음 날, 뒤에 없으면 마지막 날
        XCTAssertEqual(CalAgendaBuilder.target(in: days, near: spent), spent)
        XCTAssertEqual(CalAgendaBuilder.target(in: days, near: TestDates.day(2026, 12, 10)), holiday)
        XCTAssertEqual(CalAgendaBuilder.target(in: days, near: TestDates.day(2026, 12, 30)), holiday)
        XCTAssertNil(CalAgendaBuilder.target(in: [], near: spent))
    }

    // MARK: - 일정의 시간 글자

    private func occurrence(_ start: Date, _ end: Date, allDay: Bool = false, location: String = "") -> EventOccurrence {
        EventOccurrence(
            eventID: UUID(),
            title: "여행",
            start: start,
            end: end,
            isAllDay: allDay,
            color: .blue,
            location: location,
            isRepeating: false
        )
    }

    /// 장소를 적어 둔 일정도 줄에는 시간만 적는다
    func testEventDetailTextFollowsTheDay() {
        let trip = occurrence(TestDates.date(2026, 12, 22, 14), TestDates.date(2026, 12, 24, 10), location: " 강릉 ")
        XCTAssertEqual(CalEventText.detail(of: trip, on: TestDates.day(2026, 12, 22)), DateText.time(trip.start) + "부터")
        XCTAssertEqual(CalEventText.detail(of: trip, on: TestDates.day(2026, 12, 23)), "하루 종일")
        XCTAssertEqual(CalEventText.detail(of: trip, on: TestDates.day(2026, 12, 24)), DateText.time(trip.end) + "까지")
        XCTAssertEqual(CalEventText.short(of: trip, calendar: TestDates.calendar), "12.22 – 12.24")
    }

    func testEventTextForOneDay() {
        let meeting = occurrence(TestDates.date(2026, 12, 4, 14), TestDates.date(2026, 12, 4, 15))
        let day = TestDates.day(2026, 12, 4)
        XCTAssertEqual(CalEventText.detail(of: meeting, on: day), DateText.timeRange(start: meeting.start, end: meeting.end))
        XCTAssertEqual(CalEventText.short(of: meeting, calendar: TestDates.calendar), DateText.time(meeting.start))

        let birthday = occurrence(TestDates.date(2026, 12, 4, 0), TestDates.date(2026, 12, 4, 0), allDay: true)
        XCTAssertEqual(CalEventText.detail(of: birthday, on: day), "하루 종일")
        XCTAssertEqual(CalEventText.short(of: birthday, calendar: TestDates.calendar), "하루 종일")
    }
}
