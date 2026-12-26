import XCTest
@testable import Handal

final class LedgerCalculatorTests: XCTestCase {
    private let december = TestDates.month(2026, 12)

    /// 빠른 입력으로 한 번에 적은 여러 건은 시각이 같다. 뒤섞이지 않고 나중에 적은 것이 위로 온다
    func testSameTimeEntriesKeepTheOrderTheyWereWritten() {
        let noon = TestDates.date(2026, 12, 5, 12)
        let written = ["아침", "점심", "커피", "저녁", "야식"].map { TestFactory.expense(1_000, on: noon, title: $0) }
        let ledger = LedgerCalculator.ledger(
            for: december,
            transactions: written,
            rules: [],
            today: TestDates.date(2026, 12, 10, 12)
        )
        XCTAssertEqual(ledger.entries.map { $0.title }, ["야식", "저녁", "커피", "점심", "아침"])
    }

    func testPendingEntriesAreExcludedFromTotals() {
        let today = TestDates.date(2026, 12, 10, 12)
        let past = TestFactory.expense(10_000, on: TestDates.date(2026, 12, 5), title: "김밥천국")
        let future = TestFactory.expense(20_000, on: TestDates.date(2026, 12, 20), title: "콘서트")
        let salary = TestFactory.income(500_000, on: TestDates.date(2026, 12, 1, 9))
        let bonus = TestFactory.income(100_000, on: TestDates.date(2026, 12, 25, 9))
        let otherMonth = TestFactory.expense(99_000, on: TestDates.date(2026, 11, 30))

        let ledger = LedgerCalculator.ledger(
            for: december,
            transactions: [past, future, salary, bonus, otherMonth],
            rules: [],
            today: today
        )

        XCTAssertEqual(ledger.entries.count, 4)
        XCTAssertEqual(ledger.expenseTotal, 10_000)
        XCTAssertEqual(ledger.pendingExpenseTotal, 20_000)
        XCTAssertEqual(ledger.incomeTotal, 500_000)
        XCTAssertEqual(ledger.pendingIncomeTotal, 100_000)
        XCTAssertEqual(ledger.net, 490_000)
        XCTAssertEqual(ledger.expenseTotalIncludingPending, 30_000)

        let futureEntry = ledger.entries.first { $0.transactionID == future.id }
        XCTAssertEqual(futureEntry?.isPending, true)
        XCTAssertEqual(futureEntry?.id, "t-\(future.id.uuidString)")
        XCTAssertEqual(futureEntry?.origin, .manual)
        XCTAssertEqual(ledger.pendingEntries.count, 2)

        // 최신순
        let dates = ledger.entries.map { $0.date }
        XCTAssertEqual(dates, dates.sorted(by: >))

        XCTAssertEqual(ledger.dayTotal(on: TestDates.day(2026, 12, 5)).expense, 10_000)
        XCTAssertEqual(ledger.dayTotal(on: TestDates.day(2026, 12, 20)).pendingExpense, 20_000)
        XCTAssertEqual(ledger.dayTotal(on: TestDates.day(2026, 12, 20)).expense, 0)
        XCTAssertFalse(ledger.dayTotal(on: TestDates.day(2026, 12, 2)).hasEntries)
    }

    func testEntryLaterTodayIsNotPending() {
        let now = TestDates.date(2026, 12, 10, 8)
        let laterToday = TestFactory.expense(5_000, on: TestDates.date(2026, 12, 10, 22))
        let ledger = LedgerCalculator.ledger(for: december, transactions: [laterToday], rules: [], today: now)
        XCTAssertEqual(ledger.entries.first?.isPending, false)
        XCTAssertEqual(ledger.expenseTotal, 5_000)
    }

    func testInstallmentPortionsAppearInEachMonth() {
        let card = UUID()
        let purchase = TestFactory.expense(
            359_000,
            on: TestDates.date(2026, 11, 20, 15),
            title: "에어팟",
            payment: card,
            installment: Installment(months: 3)
        )
        let today = TestDates.date(2026, 12, 25)

        let november = LedgerCalculator.ledger(for: TestDates.month(2026, 11), transactions: [purchase], rules: [], today: today)
        XCTAssertEqual(november.expenseTotal, 119_668)

        let dec = LedgerCalculator.ledger(for: december, transactions: [purchase], rules: [], today: today)
        XCTAssertEqual(dec.entries.count, 1)
        let entry = dec.entries.first
        XCTAssertEqual(entry?.amount, 119_666)
        XCTAssertEqual(entry?.origin, .installment)
        XCTAssertEqual(entry?.installmentRound, 2)
        XCTAssertEqual(entry?.installmentTotal, 3)
        XCTAssertEqual(entry?.transactionID, purchase.id)
        XCTAssertEqual(entry?.title, "에어팟")
        XCTAssertEqual(entry?.paymentMethodID, card)
        XCTAssertEqual(entry?.id, "i-\(purchase.id.uuidString)-2")
        XCTAssertEqual(entry?.isPending, false)

        let january = LedgerCalculator.ledger(for: TestDates.month(2027, 1), transactions: [purchase], rules: [], today: today)
        XCTAssertEqual(january.expenseTotal, 0)
        XCTAssertEqual(january.pendingExpenseTotal, 119_666)

        let february = LedgerCalculator.ledger(for: TestDates.month(2027, 2), transactions: [purchase], rules: [], today: today)
        XCTAssertTrue(february.isEmpty)
    }

    func testRecurringRecordedAndVirtualEntries() {
        let rule = TestFactory.rule(title: "넷플릭스", amount: 17_000, day: 5, start: TestDates.month(2026, 11))
        let recordedNovember = RecurringEngine.makeTransaction(for: rule, month: TestDates.month(2026, 11))
        let today = TestDates.date(2026, 12, 3)

        let november = LedgerCalculator.ledger(for: TestDates.month(2026, 11), transactions: [recordedNovember], rules: [rule], today: today)
        XCTAssertEqual(november.entries.count, 1)
        XCTAssertEqual(november.entries.first?.origin, .recurring)
        XCTAssertEqual(november.entries.first?.isVirtual, false)
        XCTAssertEqual(november.entries.first?.id, "t-\(recordedNovember.id.uuidString)")
        XCTAssertEqual(november.expenseTotal, 17_000)

        let dec = LedgerCalculator.ledger(for: december, transactions: [recordedNovember], rules: [rule], today: today)
        XCTAssertEqual(dec.entries.count, 1)
        XCTAssertEqual(dec.entries.first?.isVirtual, true)
        XCTAssertEqual(dec.entries.first?.isPending, true)
        XCTAssertEqual(dec.pendingExpenseTotal, 17_000)
        XCTAssertEqual(dec.expenseTotal, 0)

        // 예정일이 지났지만 아직 기록 전이면 실제 지출로 계산
        let afterDue = LedgerCalculator.ledger(for: december, transactions: [recordedNovember], rules: [rule], today: TestDates.date(2026, 12, 6))
        XCTAssertEqual(afterDue.expenseTotal, 17_000)
        XCTAssertEqual(afterDue.pendingExpenseTotal, 0)
    }

    func testDueRecurringIsCountedExactlyOnce() {
        // 오늘이 4일, 1일 용돈이 아직 기록 전이면 계산 항목이 실제 수입으로 한 번만, 기록 후에도 한 번만
        let rule = TestFactory.rule(kind: .income, title: "용돈", amount: 500_000, day: 1, start: TestDates.month(2026, 11))
        let today = TestDates.date(2026, 12, 4, 10)

        let virtualOnly = LedgerCalculator.ledger(for: december, transactions: [], rules: [rule], today: today)
        XCTAssertEqual(virtualOnly.entries.count, 1)
        XCTAssertEqual(virtualOnly.incomeTotal, 500_000)
        XCTAssertEqual(virtualOnly.pendingIncomeTotal, 0)

        let recorded = RecurringEngine.makeTransaction(for: rule, month: december)
        let materialized = LedgerCalculator.ledger(for: december, transactions: [recorded], rules: [rule], today: today)
        XCTAssertEqual(materialized.entries.count, 1)
        XCTAssertEqual(materialized.entries.first?.isVirtual, false)
        XCTAssertEqual(materialized.incomeTotal, 500_000)

        // 다음 달은 모두 예정
        let january = LedgerCalculator.ledger(for: TestDates.month(2027, 1), transactions: [recorded], rules: [rule], today: today)
        XCTAssertEqual(january.incomeTotal, 0)
        XCTAssertEqual(january.pendingIncomeTotal, 500_000)
    }

    func testCategoryAndPaymentBreakdown() {
        let food = UUID()
        let cafe = UUID()
        let card = UUID()
        let today = TestDates.date(2026, 12, 20)
        let transactions = [
            TestFactory.expense(30_000, on: TestDates.date(2026, 12, 1), category: food, payment: card),
            TestFactory.expense(10_000, on: TestDates.date(2026, 12, 2), category: cafe, payment: card),
            TestFactory.expense(20_000, on: TestDates.date(2026, 12, 3), category: food, payment: PaymentMethod.cashID),
            TestFactory.expense(50_000, on: TestDates.date(2026, 12, 28), category: cafe, payment: card),
        ]
        let ledger = LedgerCalculator.ledger(for: december, transactions: transactions, rules: [], today: today)

        XCTAssertEqual(ledger.expenseByCategory.map { $0.categoryID }, [food, cafe])
        XCTAssertEqual(ledger.expenseByCategory.map { $0.amount }, [50_000, 10_000])
        XCTAssertEqual(ledger.expenseByCategory.first?.count, 2)
        XCTAssertEqual(ledger.expenseByCategory.first?.share ?? 0, 50_000.0 / 60_000.0, accuracy: 0.0001)

        let withPending = ledger.categoryTotals(kind: .expense, includePending: true)
        XCTAssertEqual(withPending.first?.categoryID, cafe)
        XCTAssertEqual(withPending.first?.amount, 60_000)

        XCTAssertEqual(ledger.expenseByPaymentMethod.map { $0.paymentMethodID }, [card, PaymentMethod.cashID])
        XCTAssertEqual(ledger.expenseByPaymentMethod.map { $0.amount }, [40_000, 20_000])
        XCTAssertEqual(ledger.paymentMethodEntries(card).count, 3)
        XCTAssertEqual(ledger.categoryEntries(food, kind: .expense).count, 2)
    }

    func testCumulativeExpenseSeries() {
        let transactions = [
            TestFactory.expense(1_000, on: TestDates.date(2026, 12, 1)),
            TestFactory.expense(2_000, on: TestDates.date(2026, 12, 3)),
            TestFactory.expense(4_000, on: TestDates.date(2026, 12, 3)),
            TestFactory.expense(8_000, on: TestDates.date(2026, 12, 9)),
        ]

        let current = LedgerCalculator.ledger(for: december, transactions: transactions, rules: [], today: TestDates.date(2026, 12, 5))
        XCTAssertEqual(current.cumulativeExpense.map { $0.amount }, [1_000, 1_000, 7_000, 7_000, 7_000])
        XCTAssertEqual(current.spentThrough(day: 2), 1_000)
        XCTAssertEqual(current.spentThrough(day: 31), 7_000)

        let past = LedgerCalculator.ledger(for: december, transactions: transactions, rules: [], today: TestDates.date(2027, 1, 2))
        XCTAssertEqual(past.cumulativeExpense.count, 31)
        XCTAssertEqual(past.cumulativeExpense.last?.amount, 15_000)

        let future = LedgerCalculator.ledger(for: december, transactions: transactions, rules: [], today: TestDates.date(2026, 11, 2))
        XCTAssertTrue(future.cumulativeExpense.isEmpty)
        XCTAssertEqual(future.expenseTotal, 0)
        XCTAssertEqual(future.pendingExpenseTotal, 15_000)
    }

    func testDayGroupsNewestFirst() {
        let transactions = [
            TestFactory.expense(1_000, on: TestDates.date(2026, 12, 1, 9)),
            TestFactory.income(5_000, on: TestDates.date(2026, 12, 1, 10)),
            TestFactory.expense(2_000, on: TestDates.date(2026, 12, 3, 9)),
        ]
        let ledger = LedgerCalculator.ledger(for: december, transactions: transactions, rules: [], today: TestDates.date(2026, 12, 5))
        let groups = ledger.dayGroups()
        XCTAssertEqual(groups.map { $0.day }, [TestDates.day(2026, 12, 3), TestDates.day(2026, 12, 1)])
        XCTAssertEqual(groups.last?.entries.count, 2)
        XCTAssertEqual(groups.last?.expense, 1_000)
        XCTAssertEqual(groups.last?.income, 5_000)
        XCTAssertEqual(groups.last?.netIncludingPending, 4_000)

        let incomeOnly = ledger.dayGroups(kind: .income)
        XCTAssertEqual(incomeOnly.count, 1)
        XCTAssertEqual(ledger.dayEntries(TestDates.day(2026, 12, 1)).count, 2)
    }
}
