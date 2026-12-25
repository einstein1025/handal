import XCTest
@testable import Handal

final class CalChipPackingTests: XCTestCase {
    private func lanes(_ slots: [CalChipPacking.Slot]?) -> [Int]? { slots?.map { $0.lane } }
    private func lines(_ slots: [CalChipPacking.Slot]?) -> [Int]? { slots?.map { $0.lines } }

    func testLongTitlePushesLowerChipsDown() {
        // 팀 회의 / 엄마랑 백화점… (두 줄) / 스터디
        let slots = CalChipPacking.slots(wantsTwoLines: [false, true, false], blocked: [], capacity: 4)
        XCTAssertEqual(lanes(slots), [0, 1, 3])
        XCTAssertEqual(lines(slots), [1, 2, 1])
    }

    func testUpperLongTitlesGetTheSpaceFirst() {
        let slots = CalChipPacking.slots(wantsTwoLines: [true, true, true], blocked: [], capacity: 4)
        XCTAssertEqual(lanes(slots), [0, 2, 3])
        XCTAssertEqual(lines(slots), [2, 1, 1])
    }

    func testFullCellKeepsEveryChipOnOneLine() {
        let slots = CalChipPacking.slots(wantsTwoLines: [true, true, true], blocked: [], capacity: 3)
        XCTAssertEqual(lanes(slots), [0, 1, 2])
        XCTAssertEqual(lines(slots), [1, 1, 1])
    }

    func testBlockedLanesStayWhereTheyAre() {
        // 0번 줄은 공휴일 이름, 2번 줄은 여러 날 막대
        let slots = CalChipPacking.slots(wantsTwoLines: [true, true], blocked: [0, 2], capacity: 5)
        XCTAssertEqual(lanes(slots), [1, 3])
        XCTAssertEqual(lines(slots), [1, 2])
    }

    func testOverflowMarkLineIsNotUsed() {
        // 마지막 줄은 "+2"
        let slots = CalChipPacking.slots(wantsTwoLines: [true, false, false], blocked: [3], capacity: 4)
        XCTAssertEqual(lanes(slots), [0, 1, 2])
        XCTAssertEqual(lines(slots), [1, 1, 1])
    }

    func testReturnsNilWhenChipsDoNotFit() {
        XCTAssertNil(CalChipPacking.slots(wantsTwoLines: [false, false], blocked: [0], capacity: 2))
        XCTAssertEqual(CalChipPacking.slots(wantsTwoLines: [], blocked: [], capacity: 0), [])
    }
}
