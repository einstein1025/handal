import XCTest
@testable import Handal

final class DuckMealTests: XCTestCase {
    private let month = MonthKey(year: 2026, month: 12)
    private let now = Date(timeIntervalSince1970: 1_798_000_000)
    private var folder = URL(fileURLWithPath: NSTemporaryDirectory())

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("duck-meal-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    func testRecordingLeavesAReceipt() {
        XCTAssertEqual(DuckMeal.following(nil, month: month, before: 100, after: 150)?.before, 100)
        XCTAssertNil(DuckMeal.following(nil, month: month, before: 100, after: 100))
        XCTAssertNil(DuckMeal.following(nil, month: month, before: 100, after: 40))
    }

    func testSeveralRecordsStartFromTheFirstLook() throws {
        let first = try XCTUnwrap(DuckMeal.following(nil, month: month, before: 100, after: 150, at: now))
        let second = DuckMeal.following(first, month: month, before: 150, after: 300, at: now.addingTimeInterval(60))
        XCTAssertEqual(second?.before, 100)
        XCTAssertEqual(second?.id, first.id)
        XCTAssertEqual(second?.recorded, now.addingTimeInterval(60))
        // 하나를 지워도 처음보다 많으면 남고, 다 되돌리면 없어진다
        XCTAssertEqual(DuckMeal.following(second, month: month, before: 300, after: 150), second)
        XCTAssertNil(DuckMeal.following(second, month: month, before: 150, after: 100))
    }

    func testReceiptAlreadyServedIsNotReused() {
        let old = DuckMeal(month: month, before: 100, recorded: now, served: now)
        XCTAssertEqual(DuckMeal.following(old, month: month, before: 150, after: 200)?.before, 150)
    }

    func testDuckWaitsWhileTheAppIsOpen() {
        let meal = DuckMeal(month: month, before: 100, recorded: now)
        XCTAssertEqual(meal.plan(at: now, start: nil).map(\.step), [.waiting, .done])
        // 앱을 닫았다는 소식이 끝내 없으면 지금 모습으로
        XCTAssertTrue(meal.plan(at: now.addingTimeInterval(DuckMeal.longestWait), start: nil).isEmpty)
    }

    func testStepsPlayInOrderAndEndWithTheLatestLook() {
        let meal = DuckMeal(month: month, before: 100, recorded: now, served: now)
        let start = now.addingTimeInterval(DuckMeal.lead)
        let plan = meal.plan(at: now, start: start)
        XCTAssertEqual(plan.map(\.step), [.waiting, .flying, .eating, .cheering, .done])
        XCTAssertEqual(plan.map(\.date), plan.map(\.date).sorted())
        for (earlier, later) in zip(plan, plan.dropFirst()) {
            XCTAssertGreaterThanOrEqual(later.date.timeIntervalSince(earlier.date), 0.99)
        }
        // 도중에 다시 물으면 그 자리에서 이어지고, 끝난 뒤에는 다시 하지 않는다
        XCTAssertEqual(meal.plan(at: start.addingTimeInterval(1.5), start: start).map(\.step), [.eating, .cheering, .done])
        XCTAssertTrue(meal.plan(at: start.addingTimeInterval(6), start: start).isEmpty)
    }

    func testStoreServesOnceAndRemembersTheStart() throws {
        let store = DuckMealStore(directory: folder)
        XCTAssertFalse(store.serve(at: now))
        store.save(DuckMeal(month: month, before: 100, recorded: now))
        XCTAssertTrue(store.serve(at: now))
        XCTAssertFalse(store.serve(at: now.addingTimeInterval(5)))
        let meal = try XCTUnwrap(store.load())
        XCTAssertEqual(try XCTUnwrap(meal.served).timeIntervalSince(now), 0, accuracy: 0.001)

        XCTAssertFalse(store.hasStarted(meal))
        let start = try XCTUnwrap(store.start(of: meal, for: DuckMealStore.home, at: now.addingTimeInterval(1)))
        XCTAssertTrue(store.hasStarted(meal))
        XCTAssertEqual(start.timeIntervalSince(now), 1 + DuckMeal.lead, accuracy: 0.001)
        let again = try XCTUnwrap(store.start(of: meal, for: DuckMealStore.home, at: now.addingTimeInterval(3)))
        XCTAssertEqual(again.timeIntervalSince(start), 0, accuracy: 0.001)
        // 한참 뒤에야 새로 고쳐지면 그냥 지금 모습
        XCTAssertNil(store.start(of: meal, for: DuckMealStore.lock, at: now.addingTimeInterval(DuckMeal.patience + 1)))
        store.save(nil)
        XCTAssertNil(store.load())
    }

    /// 위젯이 벌써 지금 모습으로 바뀌었으면 옛 모습으로 되돌려 먹지 않는다
    func testReceiptIsDroppedAfterTheLongestWait() {
        let store = DuckMealStore(directory: folder)
        store.save(DuckMeal(month: month, before: 100, recorded: now))
        XCTAssertFalse(store.serve(at: now.addingTimeInterval(DuckMeal.longestWait)))
        XCTAssertNil(store.load())
    }

    /// 앱을 금방 다시 열면 위젯이 받아 가지 않은 영수증만 거둔다
    func testReopeningTakesBackOnlyWhatNobodyTook() throws {
        let store = DuckMealStore(directory: folder)
        store.save(DuckMeal(month: month, before: 100, recorded: now))
        store.serve(at: now)
        store.takeBack(at: now.addingTimeInterval(2))
        XCTAssertNil(try XCTUnwrap(store.load()).served)

        XCTAssertTrue(store.serve(at: now.addingTimeInterval(20)))
        let meal = try XCTUnwrap(store.load())
        XCTAssertNotNil(store.start(of: meal, for: DuckMealStore.lock, at: now.addingTimeInterval(21)))
        store.takeBack(at: now.addingTimeInterval(22))
        XCTAssertNotNil(try XCTUnwrap(store.load()).served)
    }
}
