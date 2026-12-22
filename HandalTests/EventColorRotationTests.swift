import XCTest
@testable import Handal

final class EventColorRotationTests: XCTestCase {
    private func event(_ color: PaletteColor, createdAt seconds: TimeInterval) -> CalendarEvent {
        let start = TestDates.date(2026, 12, 23, 10, 0)
        return CalendarEvent(
            title: "일정", start: start, end: start.addingTimeInterval(3600),
            color: color, createdAt: Date(timeIntervalSince1970: seconds)
        )
    }

    func testFirstEventIsBlueAndNextOnesDiffer() {
        XCTAssertEqual(EventColorRotation.next(after: []), .blue)
        XCTAssertEqual(EventColorRotation.next(after: [event(.blue, createdAt: 1)]), .orange)
    }

    func testEveryColorComesOnceBeforeRepeating() {
        var events: [CalendarEvent] = []
        for index in 0..<EventColorRotation.order.count {
            events.append(event(EventColorRotation.next(after: events), createdAt: TimeInterval(index + 1)))
        }
        XCTAssertEqual(events.map(\.color), EventColorRotation.order)
        // 한 바퀴 돌면 가장 오래전에 쓴 색부터 다시
        XCTAssertEqual(EventColorRotation.next(after: events), .blue)
    }

    func testRedAndGrayAreNeverPickedAutomatically() {
        XCTAssertFalse(EventColorRotation.order.contains(.red))
        XCTAssertFalse(EventColorRotation.order.contains(.gray))
        XCTAssertEqual(Set(EventColorRotation.order).count, PaletteColor.allCases.count - 2)
    }
}
