import XCTest
@testable import Handal

/// 가계부 한 줄의 설명 글자: 조각 안에서는 줄을 바꾸지 않고 " · " 뒤에서만 바꾼다
final class TransactionSubtitleTests: XCTestCase {
    private let nbsp = "\u{00A0}"

    func testPiecesStayTogether() {
        let text = TransactionRow.subtitle(detail: "12.20 · 쇼핑 · 국민카드", badge: "할부 4/6")
        XCTAssertEqual(text, "12.20" + nbsp + "· 쇼핑" + nbsp + "· 국민카드" + nbsp + "· 할부" + nbsp + "4/6")
    }

    func testOnlyOnePart() {
        XCTAssertEqual(TransactionRow.subtitle(detail: "카페 · 신한 체크", badge: ""), "카페" + nbsp + "· 신한" + nbsp + "체크")
        XCTAssertEqual(TransactionRow.subtitle(detail: "", badge: "고정"), "고정")
        XCTAssertEqual(TransactionRow.subtitle(detail: "", badge: ""), "")
    }
}

/// 지출을 이을 일정 고르기: 그날 일정, 가까운 일정, 이미 이어 둔 일정
final class ExpenseEventChoicesTests: XCTestCase {
    private let day = TestDates.day(2026, 12, 23)

    private func allDay(_ title: String, _ month: Int, _ first: Int, _ last: Int, year: Int = 2026, repeatRule: EventRepeat = .none) -> CalendarEvent {
        TestFactory.event(
            title,
            start: TestDates.date(year, month, first, 0),
            end: TestDates.date(year, month, last, 0),
            allDay: true,
            repeatRule: repeatRule
        )
    }

    func testSameDayComesFirstAndNearbyIsSortedByDistance() {
        let trip = allDay("강릉 여행", 12, 22, 24)
        let party = allDay("송년회", 12, 30, 30)
        let dinner = allDay("저녁 약속", 12, 20, 20)
        let choices = ExpenseEventChoices.make(events: [party, trip, dinner], day: day, linked: nil, calendar: TestDates.calendar)
        XCTAssertEqual(choices.sameDay.map(\.title), ["강릉 여행"])
        XCTAssertEqual(choices.nearby.map(\.title), ["저녁 약속", "송년회"])
        XCTAssertEqual(choices.count, 3)
    }

    func testLooksFurtherAheadThanBack() {
        let bookedTrip = allDay("제주 여행", 3, 20, 22, year: 2027)
        let oldEvent = allDay("지난 모임", 10, 1, 1)
        let choices = ExpenseEventChoices.make(events: [bookedTrip, oldEvent], day: day, linked: nil, calendar: TestDates.calendar)
        XCTAssertEqual(choices.nearby.map(\.title), ["제주 여행"])
    }

    func testRepeatingEventDoesNotFillTheList() {
        let workout = allDay("운동", 12, 1, 1, repeatRule: .daily)
        let choices = ExpenseEventChoices.make(events: [workout], day: day, linked: nil, calendar: TestDates.calendar)
        XCTAssertEqual(choices.sameDay.count, 1)
        XCTAssertEqual(choices.nearby.count, ExpenseEventChoices.repeatLimit)
        XCTAssertEqual(choices.nearby.map(\.firstDay), [TestDates.day(2026, 12, 22), TestDates.day(2026, 12, 24)])
    }

    func testLinkedEventIsShownOnlyOnce() {
        let trip = allDay("강릉 여행", 12, 22, 24)
        let linked = EventExpander.baseOccurrence(of: trip, calendar: TestDates.calendar)
        let choices = ExpenseEventChoices.make(events: [trip], day: day, linked: linked, calendar: TestDates.calendar)
        XCTAssertEqual(choices.linked?.title, "강릉 여행")
        XCTAssertTrue(choices.sameDay.isEmpty)
        XCTAssertEqual(choices.count, 1)
        XCTAssertFalse(choices.isEmpty)
    }

    func testSearchFindsByNameAndInitials() {
        let choices = ExpenseEventChoices.make(
            events: [allDay("강릉 여행", 12, 22, 24), allDay("송년회", 12, 30, 30)],
            day: day,
            linked: nil,
            calendar: TestDates.calendar
        )
        XCTAssertEqual(choices.matching("여행").map(\.title), ["강릉 여행"])
        XCTAssertEqual(choices.matching("ㅅㄴㅎ").map(\.title), ["송년회"])
    }
}
