import XCTest
@testable import Handal

final class AgendaListTests: XCTestCase {
    private func event(_ title: String, _ start: Date, hours: Double = 1, isAllDay: Bool = false) -> CalendarEvent {
        CalendarEvent(title: title, start: start, end: start.addingTimeInterval(hours * 3600), isAllDay: isAllDay)
    }

    private var sample: [CalendarEvent] {
        [
            event("캡스톤 회의", TestDates.date(2026, 12, 29, 14)),
            event("팀 회의", TestDates.date(2026, 12, 28, 16)),
            event("저녁 약속", TestDates.date(2026, 12, 29, 18, 30)),
            event("세미나", TestDates.date(2026, 12, 29, 10)),
        ]
    }

    func testTodayThenTomorrow() {
        let list = AgendaList(events: sample, now: TestDates.date(2026, 12, 28, 9), limit: 4)
        XCTAssertEqual(list.today.rows.map(\.time), ["16:00"])
        XCTAssertEqual(list.today.rows.map(\.title), ["팀 회의"])
        XCTAssertEqual(list.next?.label, "내일")
        XCTAssertEqual(list.next?.rows.map(\.time), ["10:00", "14:00", "18:30"])
        XCTAssertEqual(list.next?.rows.map(\.title), ["세미나", "캡스톤 회의", "저녁 약속"])
        XCTAssertEqual(list.rowCount, 4)
    }

    func testFinishedEventLeavesAndTomorrowMovesUp() {
        // 오늘 일정이 끝나면 비었다고 적는다
        let evening = AgendaList(events: sample, now: TestDates.date(2026, 12, 28, 17), limit: 4)
        XCTAssertTrue(evening.today.rows.isEmpty)
        XCTAssertEqual(evening.next?.rows.count, 3)
        // 자정이 지나면 내일 일정이 오늘로 올라온다
        let morning = AgendaList(events: sample, now: TestDates.date(2026, 12, 29, 0), limit: 4)
        XCTAssertEqual(morning.today.rows.count, 3)
        XCTAssertNil(morning.next)
    }

    func testEventInProgressStays() {
        let list = AgendaList(events: sample, now: TestDates.date(2026, 12, 28, 16, 30), limit: 4)
        XCTAssertEqual(list.today.rows.map(\.title), ["팀 회의"])
    }

    func testBusyTodayTakesEveryRow() {
        let events = (9...14).map { event("일정 \($0)", TestDates.date(2026, 12, 28, $0)) } + sample
        let list = AgendaList(events: events, now: TestDates.date(2026, 12, 28, 8), limit: 4)
        XCTAssertEqual(list.today.rows.map(\.time), ["09:00", "10:00", "11:00", "12:00"])
        XCTAssertEqual(list.today.hiddenCount, 3)
        XCTAssertNil(list.next)
    }

    func testEmptyTomorrowShowsTheNextDayWithEvents() {
        let events = [event("치과", TestDates.date(2027, 1, 3, 11)), event("생일", TestDates.date(2027, 1, 3, 0), hours: 0, isAllDay: true)]
        let list = AgendaList(events: events, now: TestDates.date(2026, 12, 28, 9), limit: 4)
        XCTAssertTrue(list.today.rows.isEmpty)
        XCTAssertEqual(list.next?.label, "3일")
        XCTAssertEqual(list.next?.rows.map(\.time), ["11:00", "종일"])
    }

    func testOvernightEventShowsWhenItEnds() {
        let events = [event("야간 근무", TestDates.date(2026, 12, 27, 22), hours: 4)]
        let list = AgendaList(events: events, now: TestDates.date(2026, 12, 28, 1), limit: 4)
        XCTAssertEqual(list.today.rows.map(\.time), ["~02:00"])
        XCTAssertNil(list.next)
    }

    /// 오늘 밤에 시작한 일정이 내일 새벽까지 이어져도 내일의 첫 일정을 가리지 않는다
    func testTailOfTonightComesAfterTomorrowsEvents() {
        let events = [
            event("아침 회의", TestDates.date(2026, 12, 28, 10)),
            event("팀 회의", TestDates.date(2026, 12, 28, 16)),
            event("야간 근무", TestDates.date(2026, 12, 28, 22), hours: 4),
            event("세미나", TestDates.date(2026, 12, 29, 10)),
        ]
        let list = AgendaList(events: events, now: TestDates.date(2026, 12, 28, 9), limit: 4)
        XCTAssertEqual(list.today.rows.map(\.title), ["아침 회의", "팀 회의", "야간 근무"])
        XCTAssertEqual(list.next?.rows.map(\.title), ["세미나"])
        XCTAssertEqual(list.next?.hiddenCount, 1)
    }

    /// 며칠 이어지는 일정은 가운데 날에 "종일"로, 시간이 있는 일정 뒤에 적는다
    func testLongEventIsWholeDayInTheMiddle() {
        let events = [
            event("출장", TestDates.date(2026, 12, 27, 22), hours: 26),
            event("팀 회의", TestDates.date(2026, 12, 28, 16)),
        ]
        let list = AgendaList(events: events, now: TestDates.date(2026, 12, 28, 9), limit: 4)
        XCTAssertEqual(list.today.rows.map(\.time), ["16:00", "종일"])
        XCTAssertEqual(list.today.rows.map(\.title), ["팀 회의", "출장"])
    }

    func testMomentLeavesWhenItComes() {
        let events = [event("약 먹기", TestDates.date(2026, 12, 28, 14), hours: 0)]
        let before = AgendaList(events: events, now: TestDates.date(2026, 12, 28, 13, 59), limit: 4)
        XCTAssertEqual(before.today.rows.map(\.time), ["14:00"])
        let after = AgendaList(events: events, now: TestDates.date(2026, 12, 28, 14), limit: 4)
        XCTAssertTrue(after.today.rows.isEmpty)
    }

    func testNothingPlanned() {
        let list = AgendaList(events: [], now: TestDates.date(2026, 12, 28, 9), limit: 4)
        XCTAssertTrue(list.today.rows.isEmpty)
        XCTAssertNil(list.next)
        XCTAssertEqual(list.rowCount, 1)
    }
}
