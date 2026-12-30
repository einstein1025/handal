import XCTest
@testable import Handal

/// 달력 탭의 세 가지 보기(상세형·스택형·목록)에서 화면 없이 확인할 수 있는 계산
final class CalendarViewsTests: XCTestCase {
    // MARK: - 상세형 한 주의 높이

    private let metrics = CalGridMetrics(
        numberFontSize: 15,
        badgeHeight: 22,
        laneHeight: 16,
        laneSpacing: 3,
        chipFontSize: 11,
        holidayFontSize: 11,
        amountFontSize: 11,
        amountLineHeight: 14
    )

    func testDetailRowsLeaveRoomForTheDayPanel() {
        let height = CalPageLayout.detailRowHeight(available: 700, weekCount: 5, metrics: metrics)
        XCTAssertEqual(height, 120)
        XCTAssertGreaterThanOrEqual(700 - height * 5, CalPageLayout.panelPeek)
        XCTAssertGreaterThan(CalPageLayout.panelPeek, CalPageLayout.panelHeaderHeight)
    }

    /// 다섯 주짜리 달: 수입과 지출이 다 있는 날에도 일정 두 줄(긴 제목 하나)이 들어간다
    func testFiveWeekRowsFitTwoEventLinesAboveTwoAmounts() {
        // 393×852 아이폰
        let height = CalPageLayout.detailRowHeight(available: 600, weekCount: 5, metrics: metrics)
        XCTAssertEqual(metrics.laneCapacity(rowHeight: height, amountLines: 2), 2)
        // 402×874 아이폰
        let tall = CalPageLayout.detailRowHeight(available: 619, weekCount: 5, metrics: metrics)
        XCTAssertEqual(metrics.laneCapacity(rowHeight: tall, amountLines: 1), 3)
    }

    func testDetailRowsAlwaysFitTwoEventsAndOneAmount() {
        let height = CalPageLayout.detailRowHeight(available: 420, weekCount: 6, metrics: metrics)
        XCTAssertEqual(height, 83)
        XCTAssertEqual(metrics.laneCapacity(rowHeight: height, amountLines: 1), 2)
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
