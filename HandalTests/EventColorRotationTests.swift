import XCTest
@testable import Handal

final class EventColorRotationTests: XCTestCase {
    private func event(_ color: PaletteColor, _ title: String = "일정", createdAt seconds: TimeInterval) -> CalendarEvent {
        let start = TestDates.date(2026, 12, 23, 10, 0)
        return CalendarEvent(
            title: title, start: start, end: start.addingTimeInterval(3600),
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

    func testOldBlueEventsGetDifferentColorsByTitle() {
        var events = [
            event(.blue, "헬스", createdAt: 1), event(.blue, "약속", createdAt: 2),
            event(.blue, "헬스", createdAt: 3), event(.orange, "치과", createdAt: 4),
            event(.blue, "스터디", createdAt: 5)
        ]
        let changed = EventColorRotation.spreadBlue(in: &events)
        // 주황은 직접 고른 일정이 이미 쓰고 있어서 건너뛴다
        XCTAssertEqual(events.map(\.color), [.blue, .green, .blue, .orange, .purple])
        XCTAssertEqual(changed, [events[1].id, events[4].id])
    }

    @MainActor
    func testOldFileIsRecoloredOnlyOnceAndCanBeUndone() throws {
        let directory = TestFactory.makeTemporaryDirectory()
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let now = TestDates.date(2026, 12, 23, 12)
        func launch() -> AppStore {
            AppStore(fileStore: DataFileStore(directory: directory), now: now, sideEffectsEnabled: false)
        }
        var old = launch().data
        old.events = [event(.blue, "헬스", createdAt: 1), event(.blue, "약속", createdAt: 2)]
        old.settings.hasSpreadEventColors = false
        try DataFileStore(directory: directory).save(old)

        let first = launch()
        XCTAssertEqual(first.data.events.map(\.color), [.blue, .orange])
        XCTAssertNotNil(first.toast?.undo)
        first.toast?.undo?()
        XCTAssertEqual(first.data.events.map(\.color), [.blue, .blue])
        // 되돌린 뒤에는 다시 켜도 바꾸지 않는다
        let second = launch()
        XCTAssertEqual(second.data.events.map(\.color), [.blue, .blue])
        XCTAssertNil(second.toast)
    }
}
