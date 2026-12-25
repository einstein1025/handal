import XCTest
@testable import Handal

final class CalSpanJoiningTests: XCTestCase {
    private func span(_ title: String, _ start: Int, _ end: Int, color: PaletteColor = .blue) -> CalSpanJoining.Span {
        CalSpanJoining.Span(key: CalSpanJoining.Key(title: title, color: color), startColumn: start, endColumn: end)
    }

    func testSameEventOnNextDayIsJoined() {
        let groups = CalSpanJoining.groups([span("시험", 1, 1), span("시험", 2, 2), span("회의", 2, 2)])
        XCTAssertEqual(groups, [[0, 1], [2]])
    }

    func testMultiDayEventJoinsWithTheFollowingDay() {
        let groups = CalSpanJoining.groups([span("여행", 0, 2), span("여행", 3, 3), span("여행", 5, 5)])
        XCTAssertEqual(groups, [[0, 1], [2]])
    }

    func testDifferentColorOrTitleStaysApart() {
        let groups = CalSpanJoining.groups([span("알바", 0, 0), span("알바", 1, 1, color: .pink), span("알바 2", 1, 1)])
        XCTAssertEqual(groups, [[0], [1], [2]])
    }

    func testTwoSameEventsOnOneDayAreNotMerged() {
        let groups = CalSpanJoining.groups([span("수업", 0, 0), span("수업", 0, 0), span("수업", 1, 1)])
        XCTAssertEqual(groups, [[0, 2], [1]])
    }

    func testEmptyTitlesAreNeverJoined() {
        XCTAssertNil(CalSpanJoining.Key(title: "  ", color: .blue))
        let groups = CalSpanJoining.groups([span(" ", 0, 0), span("", 1, 1)])
        XCTAssertEqual(groups, [[0], [1]])
    }

    func testSpacesAroundTitleAreIgnored() {
        let groups = CalSpanJoining.groups([span("헬스 ", 3, 3), span("헬스", 4, 4)])
        XCTAssertEqual(groups, [[0, 1]])
    }
}
