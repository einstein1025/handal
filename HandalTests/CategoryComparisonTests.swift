import XCTest
@testable import Handal

/// 분석 화면의 카테고리별 비교 (사용자가 준 시안 v4.3, 2026-12-29). 숫자는 시안의 검수 기준과 같다
final class CategoryComparisonTests: XCTestCase {
    private let december = TestDates.month(2026, 12)
    private let november = TestDates.month(2026, 11)
    private let food = UUID()
    private let subscription = UUID()
    /// 기준 시각: 2026-12-28 12:00
    private var now: Date { TestDates.date(2026, 12, 28, 12) }

    private var records: [TransactionRecord] {
        [
            TestFactory.expense(500_000, on: TestDates.date(2026, 12, 5), category: food),
            TestFactory.expense(71_350, on: TestDates.date(2026, 12, 28, 9), category: food),
            TestFactory.expense(144_200, on: TestDates.date(2026, 12, 12), category: subscription),
            TestFactory.expense(529_050, on: TestDates.date(2026, 11, 28), category: food),
            // 28일이 지난 뒤에 쓴 것은 같은 기간이 아니다
            TestFactory.expense(30_000, on: TestDates.date(2026, 11, 29), category: food),
            TestFactory.expense(156_100, on: TestDates.date(2026, 11, 12), category: subscription),
        ]
    }

    private func ledger(_ month: MonthKey, _ transactions: [TransactionRecord]) -> MonthLedger {
        LedgerCalculator.ledger(for: month, transactions: transactions, rules: [], today: now)
    }

    private func rows(_ transactions: [TransactionRecord], month: MonthKey) -> [CategoryComparison] {
        CategoryComparisonCalculator.rows(
            current: ledger(month, transactions),
            previous: ledger(month.previous, transactions)
        )
    }

    func testComparesTheSamePeriodOfTheMonthBefore() throws {
        let result = rows(records, month: december)
        XCTAssertEqual(result.map(\.categoryID), [food, subscription])
        let first = try XCTUnwrap(result.first)
        XCTAssertEqual(first.amount, 571_350)
        XCTAssertEqual(first.previousAmount, 529_050)
        XCTAssertEqual(first.difference, 42_300)
        XCTAssertEqual(first.share, 571_350.0 / 715_550.0, accuracy: 0.0001)
        let last = try XCTUnwrap(result.last)
        XCTAssertEqual(last.amount, 144_200)
        XCTAssertEqual(last.previousAmount, 156_100)
        XCTAssertEqual(last.difference, -11_900)
    }

    func testFinishedMonthIsComparedAsAWhole() throws {
        let earlier = records + [
            TestFactory.expense(400_000, on: TestDates.date(2026, 10, 31), category: food),
        ]
        let result = rows(earlier, month: november)
        let first = try XCTUnwrap(result.first)
        XCTAssertEqual(first.categoryID, food)
        XCTAssertEqual(first.amount, 559_050)
        XCTAssertEqual(first.previousAmount, 400_000)
    }

    /// 지난달에만 쓴 카테고리는 0원으로 뒤에 붙고, 이번 달에만 쓴 것은 지난달이 0원이다
    func testCategoriesOfOnlyOneMonth() {
        let gift = UUID()
        let trip = UUID()
        let transactions = [
            TestFactory.expense(10_000, on: TestDates.date(2026, 12, 3), category: gift),
            TestFactory.expense(20_000, on: TestDates.date(2026, 11, 3), category: food),
            TestFactory.expense(90_000, on: TestDates.date(2026, 11, 4), category: trip),
            TestFactory.expense(5_000, on: TestDates.date(2026, 11, 30), category: subscription),
        ]
        let result = rows(transactions, month: december)
        XCTAssertEqual(result.map(\.categoryID), [gift, trip, food])
        XCTAssertEqual(result.map(\.amount), [10_000, 0, 0])
        XCTAssertEqual(result.map(\.previousAmount), [0, 90_000, 20_000])
        XCTAssertEqual(result.map(\.difference), [10_000, -90_000, -20_000])
    }

    /// 아직 오지 않은 날의 지출은 이번 달 금액에 넣지 않는다
    func testPendingIsLeftOut() {
        let transactions = records + [TestFactory.expense(99_000, on: TestDates.date(2026, 12, 30), category: food)]
        XCTAssertEqual(rows(transactions, month: december).first?.amount, 571_350)
    }

    func testUncategorizedIsOneRow() {
        let transactions = [
            TestFactory.expense(3_000, on: TestDates.date(2026, 12, 3)),
            TestFactory.expense(1_000, on: TestDates.date(2026, 11, 3)),
        ]
        let result = rows(transactions, month: december)
        XCTAssertEqual(result.count, 1)
        XCTAssertNil(result.first?.categoryID)
        XCTAssertEqual(result.first?.difference, 2_000)
    }

    func testFutureMonthHasNothingToCompare() {
        let january = TestDates.month(2027, 1)
        let transactions = records + [TestFactory.expense(1_000, on: TestDates.date(2027, 1, 3), category: food)]
        XCTAssertTrue(rows(transactions, month: january).isEmpty)
        XCTAssertFalse(CategoryComparisonCalculator.hasBasis(
            current: ledger(january, transactions),
            previous: ledger(december, transactions)
        ))
    }

    /// 지난달 기록이 없으면 더 썼다, 덜 썼다를 말하지 않는다
    func testBasisNeedsARecordInTheMonthBefore() {
        XCTAssertTrue(CategoryComparisonCalculator.hasBasis(
            current: ledger(december, records),
            previous: ledger(november, records)
        ))
        XCTAssertFalse(CategoryComparisonCalculator.hasBasis(
            current: ledger(november, records),
            previous: ledger(november.previous, records)
        ))
    }
}
