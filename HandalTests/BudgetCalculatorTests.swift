import XCTest
@testable import Handal

final class BudgetCalculatorTests: XCTestCase {
    private let december = TestDates.month(2026, 12)

    private func data(budget: Won, transactions: [TransactionRecord]) -> AppData {
        var data = TestFactory.baseData()
        data.settings.defaultMonthlyBudget = budget
        data.transactions = transactions
        return data
    }

    func testCurrentMonthAllowanceAndPace() {
        let transactions = [
            TestFactory.expense(60_000, on: TestDates.date(2026, 12, 2)),
            TestFactory.expense(40_000, on: TestDates.date(2026, 12, 11, 8)),
            TestFactory.expense(10_000, on: TestDates.date(2026, 12, 20)),
        ]
        let status = BudgetCalculator.status(
            for: december,
            data: data(budget: 310_000, transactions: transactions),
            today: TestDates.date(2026, 12, 11, 12)
        )

        XCTAssertEqual(status.phase, .current)
        XCTAssertEqual(status.budget, 310_000)
        XCTAssertEqual(status.spent, 100_000)
        XCTAssertEqual(status.pendingExpense, 10_000)
        XCTAssertEqual(status.remaining, 210_000)
        XCTAssertEqual(status.remainingAfterPending, 200_000)
        XCTAssertEqual(status.daysInMonth, 31)
        XCTAssertEqual(status.daysElapsed, 11)
        XCTAssertEqual(status.daysLeft, 21)
        XCTAssertEqual(status.dailyAllowance, 200_000 / 21)
        XCTAssertEqual(status.expectedPace, 11.0 / 31.0, accuracy: 0.0001)
        XCTAssertEqual(status.progress, 100_000.0 / 310_000.0, accuracy: 0.0001)
        XCTAssertEqual(status.paceState, .onTrack)
        XCTAssertEqual(status.percentUsed, 32)
    }

    func testOverBudget() {
        let status = BudgetCalculator.status(
            for: december,
            data: data(budget: 100_000, transactions: [TestFactory.expense(132_000, on: TestDates.date(2026, 12, 3))]),
            today: TestDates.date(2026, 12, 10)
        )
        XCTAssertEqual(status.paceState, .over)
        XCTAssertEqual(status.overAmount, 32_000)
        XCTAssertEqual(status.remaining, -32_000)
        XCTAssertEqual(status.dailyAllowance, 0)
        XCTAssertGreaterThan(status.progress, 1)
    }

    /// 시안의 검수 기준: 80만원 예산에 933,390원을 썼으면 116.7%, 133,390원 넘음
    func testOverBudgetByThePlannedNumbers() {
        let status = BudgetCalculator.status(
            for: december,
            data: data(budget: 800_000, transactions: [TestFactory.expense(933_390, on: TestDates.date(2026, 12, 20))]),
            today: TestDates.date(2026, 12, 28)
        )
        XCTAssertEqual(status.progress * 100, 116.7, accuracy: 0.05)
        XCTAssertEqual(status.percentUsed, 117)
        XCTAssertEqual(status.overAmount, 133_390)
        XCTAssertEqual(status.remaining, -133_390)
        XCTAssertEqual(status.paceState, .over)
        XCTAssertEqual(DuckLook(spent: status.progress), .fainted)
    }

    /// 딱 50%, 80%, 100% 인 날: 다 쓴 것은 넘은 것이 아니다
    func testExactBoundaries() {
        let cases: [(spent: Won, percent: Int, look: DuckLook)] = [
            (499_999, 50, .calm),
            (500_000, 50, .full),
            (799_999, 80, .full),
            (800_000, 80, .tired),
            (1_000_000, 100, .tired),
            (1_000_001, 100, .fainted),
        ]
        for item in cases {
            let status = BudgetCalculator.status(
                for: december,
                data: data(budget: 1_000_000, transactions: [TestFactory.expense(item.spent, on: TestDates.date(2026, 12, 20))]),
                today: TestDates.date(2026, 12, 31, 12)
            )
            XCTAssertEqual(status.percentUsed, item.percent, "\(item.spent)")
            XCTAssertEqual(DuckLook(spent: status.progress), item.look, "\(item.spent)")
            XCTAssertEqual(status.overAmount, max(0, item.spent - 1_000_000), "\(item.spent)")
            XCTAssertEqual(status.paceState == .over, item.spent > 1_000_000, "\(item.spent)")
        }
    }

    func testFastPaceWhenProjectionExceedsBudget() {
        let status = BudgetCalculator.status(
            for: december,
            data: data(budget: 300_000, transactions: [TestFactory.expense(200_000, on: TestDates.date(2026, 12, 5))]),
            today: TestDates.date(2026, 12, 10)
        )
        XCTAssertEqual(status.paceState, .fast)
        XCTAssertGreaterThan(status.projectedTotal, 300_000)
        XCTAssertGreaterThan(status.projectedOverAmount, 0)
    }

    func testFastWhenPendingWouldExceedBudget() {
        let transactions = [
            TestFactory.expense(50_000, on: TestDates.date(2026, 12, 1)),
            TestFactory.expense(60_000, on: TestDates.date(2026, 12, 25)),
        ]
        let status = BudgetCalculator.status(
            for: december,
            data: data(budget: 100_000, transactions: transactions),
            today: TestDates.date(2026, 12, 2)
        )
        XCTAssertEqual(status.paceState, .fast)
        XCTAssertEqual(status.dailyAllowance, 0)
    }

    func testComfortablePace() {
        let status = BudgetCalculator.status(
            for: december,
            data: data(budget: 1_000_000, transactions: [TestFactory.expense(10_000, on: TestDates.date(2026, 12, 3))]),
            today: TestDates.date(2026, 12, 20)
        )
        XCTAssertEqual(status.paceState, .comfortable)
    }

    func testLastDayOfMonthHasOneDayLeft() {
        let status = BudgetCalculator.status(
            for: december,
            data: data(budget: 300_000, transactions: [TestFactory.expense(250_000, on: TestDates.date(2026, 12, 15))]),
            today: TestDates.date(2026, 12, 31, 23, 30)
        )
        XCTAssertEqual(status.phase, .current)
        XCTAssertEqual(status.daysElapsed, 31)
        XCTAssertEqual(status.daysLeft, 1)
        XCTAssertEqual(status.dailyAllowance, 50_000)
        XCTAssertEqual(status.expectedPace, 1, accuracy: 0.0001)
        XCTAssertEqual(status.projectedTotal, 250_000)
    }

    func testFirstDayOfMonthDoesNotExtrapolateWildly() {
        let status = BudgetCalculator.status(
            for: december,
            data: data(budget: 300_000, transactions: [TestFactory.expense(50_000, on: TestDates.date(2026, 12, 1, 9))]),
            today: TestDates.date(2026, 12, 1, 12)
        )
        XCTAssertEqual(status.daysElapsed, 1)
        XCTAssertEqual(status.daysLeft, 31)
        XCTAssertEqual(status.dailyAllowance, 250_000 / 31)
        // 첫날 하나만 보고 "빠름"이라고 하지 않는다 (3일 이상 지나야 추정치로 판단)
        XCTAssertNotEqual(status.paceState, .fast)
    }

    func testNoBudget() {
        let status = BudgetCalculator.status(
            for: december,
            data: data(budget: 0, transactions: [TestFactory.expense(10_000, on: TestDates.date(2026, 12, 3))]),
            today: TestDates.date(2026, 12, 20)
        )
        XCTAssertFalse(status.hasBudget)
        XCTAssertEqual(status.paceState, .noBudget)
        XCTAssertEqual(status.progress, 0)
        XCTAssertEqual(status.dailyAllowance, 0)
        XCTAssertEqual(status.spent, 10_000)
    }

    func testMonthOverrideBeatsDefault() {
        var appData = data(budget: 500_000, transactions: [])
        appData.settings.setBudget(800_000, for: december)
        let today = TestDates.date(2026, 12, 1)
        XCTAssertEqual(BudgetCalculator.status(for: december, data: appData, today: today).budget, 800_000)
        XCTAssertEqual(BudgetCalculator.status(for: TestDates.month(2027, 1), data: appData, today: today).budget, 500_000)

        appData.settings.setBudget(nil, for: december)
        XCTAssertEqual(BudgetCalculator.status(for: december, data: appData, today: today).budget, 500_000)
    }

    func testPastAndFutureMonths() {
        let transactions = [
            TestFactory.expense(100_000, on: TestDates.date(2026, 11, 3)),
            TestFactory.expense(70_000, on: TestDates.date(2027, 1, 3)),
        ]
        let appData = data(budget: 300_000, transactions: transactions)
        let today = TestDates.date(2026, 12, 10)

        let past = BudgetCalculator.status(for: TestDates.month(2026, 11), data: appData, today: today)
        XCTAssertEqual(past.phase, .past)
        XCTAssertEqual(past.daysElapsed, 30)
        XCTAssertEqual(past.daysLeft, 0)
        XCTAssertEqual(past.dailyAllowance, 0)
        XCTAssertEqual(past.expectedPace, 1, accuracy: 0.0001)
        XCTAssertEqual(past.projectedTotal, 100_000)
        XCTAssertEqual(past.paceState, .comfortable)

        let future = BudgetCalculator.status(for: TestDates.month(2027, 1), data: appData, today: today)
        XCTAssertEqual(future.phase, .future)
        XCTAssertEqual(future.daysElapsed, 0)
        XCTAssertEqual(future.daysLeft, 31)
        XCTAssertEqual(future.spent, 0)
        XCTAssertEqual(future.pendingExpense, 70_000)
        XCTAssertEqual(future.projectedTotal, 70_000)
        XCTAssertEqual(future.paceState, .comfortable)
    }
}
