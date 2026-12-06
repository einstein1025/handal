import XCTest
@testable import Handal

final class RecurringEngineTests: XCTestCase {
    func testDueDayClampsToMonthLength() {
        let rule31 = TestFactory.rule(day: 31, start: TestDates.month(2026, 1))
        XCTAssertEqual(RecurringEngine.dueDay(for: rule31, in: TestDates.month(2026, 1)), TestDates.day(2026, 1, 31))
        XCTAssertEqual(RecurringEngine.dueDay(for: rule31, in: TestDates.month(2026, 2)), TestDates.day(2026, 2, 28))
        XCTAssertEqual(RecurringEngine.dueDay(for: rule31, in: TestDates.month(2028, 2)), TestDates.day(2028, 2, 29))
        XCTAssertEqual(RecurringEngine.dueDay(for: rule31, in: TestDates.month(2026, 4)), TestDates.day(2026, 4, 30))

        let rule30 = TestFactory.rule(day: 30, start: TestDates.month(2026, 1))
        XCTAssertEqual(RecurringEngine.dueDay(for: rule30, in: TestDates.month(2026, 2)), TestDates.day(2026, 2, 28))
        XCTAssertEqual(RecurringEngine.dueDay(for: rule30, in: TestDates.month(2026, 3)), TestDates.day(2026, 3, 30))

        let rule29 = TestFactory.rule(day: 29, start: TestDates.month(2026, 1))
        XCTAssertEqual(RecurringEngine.dueDay(for: rule29, in: TestDates.month(2026, 2)), TestDates.day(2026, 2, 28))
        XCTAssertEqual(RecurringEngine.dueDay(for: rule29, in: TestDates.month(2028, 2)), TestDates.day(2028, 2, 29))

        let dueDate = RecurringEngine.dueDate(for: rule31, in: TestDates.month(2026, 2))
        XCTAssertEqual(dueDate, TestDates.date(2026, 2, 28, 9, 0))
    }

    func testIsScheduledRespectsRangeSkipAndPause() {
        let start = TestDates.month(2026, 3)
        let end = TestDates.month(2026, 6)
        let rule = TestFactory.rule(day: 10, start: start, end: end, skipped: [TestDates.month(2026, 4)])

        XCTAssertFalse(RecurringEngine.isScheduled(rule, in: TestDates.month(2026, 2)))
        XCTAssertTrue(RecurringEngine.isScheduled(rule, in: TestDates.month(2026, 3)))
        XCTAssertFalse(RecurringEngine.isScheduled(rule, in: TestDates.month(2026, 4)))
        XCTAssertTrue(RecurringEngine.isScheduled(rule, in: TestDates.month(2026, 6)))
        XCTAssertFalse(RecurringEngine.isScheduled(rule, in: TestDates.month(2026, 7)))

        var paused = rule
        paused.isActive = false
        XCTAssertFalse(RecurringEngine.isScheduled(paused, in: TestDates.month(2026, 3)))
    }

    func testMissingTransactionsBackfillsDueMonths() {
        let category = UUID()
        let payment = UUID()
        var rule = TestFactory.rule(title: "통신비", amount: 55_000, day: 15, start: TestDates.month(2026, 9), payment: payment)
        rule.categoryID = category
        rule.note = "알뜰폰"
        let today = TestDates.date(2026, 12, 10, 12)

        let created = RecurringEngine.missingTransactions(rules: [rule], existing: [], today: today)
        XCTAssertEqual(created.map { $0.recurringMonth }, [
            TestDates.month(2026, 9),
            TestDates.month(2026, 10),
            TestDates.month(2026, 11),
        ])
        XCTAssertTrue(created.allSatisfy { $0.recurringRuleID == rule.id })
        XCTAssertTrue(created.allSatisfy { $0.amount == 55_000 && $0.title == "통신비" && $0.kind == .expense })
        XCTAssertTrue(created.allSatisfy { $0.categoryID == category && $0.paymentMethodID == payment && $0.note == "알뜰폰" })
        XCTAssertEqual(created.first?.date, TestDates.date(2026, 9, 15, 9, 0))
    }

    func testMissingTransactionsIncludesDueToday() {
        let rule = TestFactory.rule(day: 15, start: TestDates.month(2026, 12))
        let beforeDue = RecurringEngine.missingTransactions(rules: [rule], existing: [], today: TestDates.date(2026, 12, 14, 23, 59))
        XCTAssertTrue(beforeDue.isEmpty)
        let onDue = RecurringEngine.missingTransactions(rules: [rule], existing: [], today: TestDates.date(2026, 12, 15, 0, 1))
        XCTAssertEqual(onDue.count, 1)
    }

    func testMissingTransactionsIsIdempotent() {
        let rule = TestFactory.rule(day: 5, start: TestDates.month(2026, 10))
        let today = TestDates.date(2026, 12, 20)
        let first = RecurringEngine.missingTransactions(rules: [rule], existing: [], today: today)
        XCTAssertEqual(first.count, 3)
        let second = RecurringEngine.missingTransactions(rules: [rule], existing: first, today: today)
        XCTAssertTrue(second.isEmpty)
    }

    func testExistingTransactionInOtherMonthStillCountsForItsRecurringMonth() {
        // 사용자가 자동 기록된 내역의 날짜를 다른 달로 옮겨도 그 회차는 기록된 것으로 본다
        let rule = TestFactory.rule(day: 5, start: TestDates.month(2026, 12))
        var moved = RecurringEngine.makeTransaction(for: rule, month: TestDates.month(2026, 12))
        moved.date = TestDates.date(2027, 1, 2)
        let created = RecurringEngine.missingTransactions(rules: [rule], existing: [moved], today: TestDates.date(2026, 12, 20))
        XCTAssertTrue(created.isEmpty)
    }

    func testSkippedMonthIsNotRecreated() {
        let rule = TestFactory.rule(day: 5, start: TestDates.month(2026, 10), skipped: [TestDates.month(2026, 11)])
        let created = RecurringEngine.missingTransactions(rules: [rule], existing: [], today: TestDates.date(2026, 12, 20))
        XCTAssertEqual(created.compactMap { $0.recurringMonth }, [TestDates.month(2026, 10), TestDates.month(2026, 12)])
    }

    func testPausedRuleCreatesNothing() {
        let rule = TestFactory.rule(day: 5, start: TestDates.month(2026, 10), isActive: false)
        let created = RecurringEngine.missingTransactions(rules: [rule], existing: [], today: TestDates.date(2026, 12, 20))
        XCTAssertTrue(created.isEmpty)
    }

    func testResumedRuleDoesNotBackfillPausedMonths() {
        // 다시 켜면 시작 월이 이번 달로 옮겨진다 (AppStore.setRuleActive). 그 뒤에는 이번 달만 기록된다.
        let rule = TestFactory.rule(day: 5, start: TestDates.month(2026, 12))
        let existingOld = RecurringEngine.makeTransaction(for: rule, month: TestDates.month(2026, 9))
        let created = RecurringEngine.missingTransactions(rules: [rule], existing: [existingOld], today: TestDates.date(2026, 12, 20))
        XCTAssertEqual(created.compactMap { $0.recurringMonth }, [TestDates.month(2026, 12)])
    }

    func testEndMonthStopsGeneration() {
        let rule = TestFactory.rule(day: 1, start: TestDates.month(2026, 9), end: TestDates.month(2026, 10))
        let created = RecurringEngine.missingTransactions(rules: [rule], existing: [], today: TestDates.date(2026, 12, 20))
        XCTAssertEqual(created.count, 2)
    }

    func testThirtyFirstInFebruaryIsRecordedOnLastDay() {
        let rule = TestFactory.rule(day: 31, start: TestDates.month(2026, 2))
        let created = RecurringEngine.missingTransactions(rules: [rule], existing: [], today: TestDates.date(2026, 3, 1))
        XCTAssertEqual(created.count, 1)
        XCTAssertEqual(created.first?.date, TestDates.date(2026, 2, 28, 9, 0))
    }

    func testFutureStartMonthCreatesNothing() {
        let rule = TestFactory.rule(day: 1, start: TestDates.month(2027, 1))
        let created = RecurringEngine.missingTransactions(rules: [rule], existing: [], today: TestDates.date(2026, 12, 20))
        XCTAssertTrue(created.isEmpty)
    }

    func testVirtualEntriesPendingAndDue() {
        let late = TestFactory.rule(title: "통신비", amount: 55_000, day: 25, start: TestDates.month(2026, 12))
        let early = TestFactory.rule(title: "넷플릭스", amount: 17_000, day: 5, start: TestDates.month(2026, 12))
        let today = TestDates.date(2026, 12, 10)
        let december = TestDates.month(2026, 12)

        let entries = RecurringEngine.virtualEntries(rules: [late, early], existing: [], month: december, today: today)
        XCTAssertEqual(entries.count, 2)
        let lateEntry = entries.first { $0.recurringRuleID == late.id }
        XCTAssertEqual(lateEntry?.isPending, true)
        XCTAssertEqual(lateEntry?.isVirtual, true)
        XCTAssertEqual(lateEntry?.origin, .recurring)
        XCTAssertNil(lateEntry?.transactionID)
        XCTAssertEqual(lateEntry?.id, "r-\(late.id.uuidString)-2026-12")
        XCTAssertEqual(lateEntry?.day, TestDates.day(2026, 12, 25))
        let earlyEntry = entries.first { $0.recurringRuleID == early.id }
        XCTAssertEqual(earlyEntry?.isPending, false)

        // 기록된 회차는 계산 항목으로 다시 나오지 않는다
        let recorded = RecurringEngine.makeTransaction(for: early, month: december)
        let afterRecording = RecurringEngine.virtualEntries(rules: [late, early], existing: [recorded], month: december, today: today)
        XCTAssertEqual(afterRecording.map { $0.recurringRuleID }, [late.id])

        // 다음 달은 모두 예정
        let january = RecurringEngine.virtualEntries(rules: [late, early], existing: [recorded], month: TestDates.month(2027, 1), today: today)
        XCTAssertEqual(january.count, 2)
        XCTAssertTrue(january.allSatisfy { $0.isPending })
    }

    func testMonthItemsStatuses() {
        let december = TestDates.month(2026, 12)
        let recordedRule = TestFactory.rule(title: "넷플릭스", day: 5, start: TestDates.month(2026, 11))
        let upcomingRule = TestFactory.rule(title: "통신비", day: 25, start: TestDates.month(2026, 11))
        let skippedRule = TestFactory.rule(title: "유튜브", day: 15, start: TestDates.month(2026, 11), skipped: [december])
        let pausedRule = TestFactory.rule(title: "헬스", day: 1, start: TestDates.month(2026, 11), isActive: false)
        let dueRule = TestFactory.rule(title: "ChatGPT", day: 8, start: TestDates.month(2026, 12))
        let today = TestDates.date(2026, 12, 10)
        let recorded = RecurringEngine.makeTransaction(for: recordedRule, month: december)

        let items = RecurringEngine.monthItems(
            rules: [recordedRule, upcomingRule, skippedRule, pausedRule, dueRule],
            transactions: [recorded],
            month: december,
            today: today
        )
        var statusByTitle: [String: RecurringMonthItem.Status] = [:]
        for item in items {
            statusByTitle[item.title] = item.status
        }
        XCTAssertEqual(statusByTitle["넷플릭스"], .recorded)
        XCTAssertEqual(statusByTitle["통신비"], .upcoming)
        XCTAssertEqual(statusByTitle["유튜브"], .skipped)
        XCTAssertEqual(statusByTitle["헬스"], .paused)
        XCTAssertEqual(statusByTitle["ChatGPT"], .due)
        // 예정일 순
        XCTAssertEqual(items.map { $0.day.day }, [1, 5, 8, 15, 25])
    }

    // MARK: - 규칙 날짜를 따라가는 기록

    /// 규칙으로 자동 기록된 내역 (edited 면 나중에 손으로 고친 기록)
    private func record(for rule: RecurringRule, month: MonthKey, on date: Date, edited: Bool = false) -> TransactionRecord {
        var record = RecurringEngine.makeTransaction(for: rule, month: month, now: TestDates.fixedCreatedAt)
        record.date = date
        if edited {
            record.updatedAt = TestDates.fixedCreatedAt.addingTimeInterval(3_600)
        }
        return record
    }

    func testMonthItemsShowsRecordAheadOfTodayAsUpcoming() {
        let december = TestDates.month(2026, 12)
        let rule = TestFactory.rule(kind: .income, title: "알바비", amount: 420_000, day: 10, start: december)
        let early = record(for: rule, month: december, on: TestDates.date(2026, 12, 10, 9))

        let before = RecurringEngine.monthItems(rules: [rule], transactions: [early], month: december, today: TestDates.date(2026, 12, 7, 12))
        XCTAssertEqual(before.first?.status, .upcoming)
        XCTAssertEqual(before.first?.transactionID, early.id)
        XCTAssertEqual(before.first?.day, TestDates.day(2026, 12, 10))

        let onTheDay = RecurringEngine.monthItems(rules: [rule], transactions: [early], month: december, today: TestDates.date(2026, 12, 10, 12))
        XCTAssertEqual(onTheDay.first?.status, .recorded)
    }

    func testAlignRecordsMovesUntouchedRecordToNewRuleDay() {
        // 12월 7일에 "매달 7일"로 등록해 바로 기록됨 → 나중에 "매달 10일"로 바꿈
        let december = TestDates.month(2026, 12)
        let today = TestDates.date(2026, 12, 7, 15)
        var rule = TestFactory.rule(kind: .income, title: "알바비", amount: 420_000, day: 7, start: december)
        var transactions = [record(for: rule, month: december, on: TestDates.date(2026, 12, 7, 9))]
        rule.dayOfMonth = 10

        XCTAssertTrue(RecurringEngine.alignRecords(&transactions, with: [rule], today: today))
        XCTAssertEqual(transactions.first?.date, TestDates.date(2026, 12, 10, 9))
        // 여러 번 불러도 결과가 같다
        XCTAssertFalse(RecurringEngine.alignRecords(&transactions, with: [rule], today: today))

        let items = RecurringEngine.monthItems(rules: [rule], transactions: transactions, month: december, today: today)
        XCTAssertEqual(items.first?.status, .upcoming)
        XCTAssertEqual(items.first?.day, TestDates.day(2026, 12, 10))
    }

    func testAlignRecordsKeepsHandMovedAndPastRecords() {
        let november = TestDates.month(2026, 11)
        let december = TestDates.month(2026, 12)
        var rule = TestFactory.rule(day: 5, start: november)
        let past = record(for: rule, month: november, on: TestDates.date(2026, 11, 5, 9))
        // 12월 기록은 손으로 3일로 옮겨 둠
        let handMoved = record(for: rule, month: december, on: TestDates.date(2026, 12, 3, 9), edited: true)
        var transactions = [past, handMoved]
        let old = rule
        rule.dayOfMonth = 20

        XCTAssertFalse(RecurringEngine.alignRecords(&transactions, with: [rule], previous: [old.id: old], today: TestDates.date(2026, 12, 7, 15)))
        XCTAssertEqual(transactions.map { $0.date }, [past.date, handMoved.date])
    }

    func testAlignRecordsMovesEditedRecordStillOnOldRuleDay() {
        let december = TestDates.month(2026, 12)
        let today = TestDates.date(2026, 12, 7, 15)
        var rule = TestFactory.rule(day: 5, start: december)
        var edited = record(for: rule, month: december, on: TestDates.date(2026, 12, 5, 9), edited: true)
        edited.amount = 18_000
        var transactions = [edited]
        let old = rule
        rule.dayOfMonth = 6

        // 바꾸기 전 규칙을 모르면 손댄 기록은 그대로 둔다
        XCTAssertFalse(RecurringEngine.alignRecords(&transactions, with: [rule], today: today))
        // 금액만 고치고 날짜는 예전 예정일 그대로면 함께 옮긴다 (금액은 그대로)
        XCTAssertTrue(RecurringEngine.alignRecords(&transactions, with: [rule], previous: [old.id: old], today: today))
        XCTAssertEqual(transactions.first?.date, TestDates.date(2026, 12, 6, 9))
        XCTAssertEqual(transactions.first?.amount, 18_000)
    }

    func testAlignRecordsLeavesPausedRule() {
        let december = TestDates.month(2026, 12)
        var rule = TestFactory.rule(day: 5, start: december)
        var transactions = [record(for: rule, month: december, on: TestDates.date(2026, 12, 5, 9))]
        rule.dayOfMonth = 9
        rule.isActive = false
        XCTAssertFalse(RecurringEngine.alignRecords(&transactions, with: [rule], today: TestDates.date(2026, 12, 7, 15)))
        XCTAssertEqual(transactions.first?.date, TestDates.date(2026, 12, 5, 9))
    }

    func testMonthlyAmountAndNextDueDay() {
        let a = TestFactory.rule(amount: 10_000, day: 5, start: TestDates.month(2026, 1))
        let b = TestFactory.rule(amount: 20_000, day: 20, start: TestDates.month(2026, 1))
        let paused = TestFactory.rule(amount: 99_000, day: 1, start: TestDates.month(2026, 1), isActive: false)
        let income = TestFactory.rule(kind: .income, amount: 500_000, day: 1, start: TestDates.month(2026, 1))
        let rules = [a, b, paused, income]
        XCTAssertEqual(RecurringEngine.monthlyAmount(of: rules, kind: .expense, in: TestDates.month(2026, 12)), 30_000)
        XCTAssertEqual(RecurringEngine.monthlyAmount(of: rules, kind: .income, in: TestDates.month(2026, 12)), 500_000)

        let today = TestDates.date(2026, 12, 10)
        XCTAssertEqual(RecurringEngine.nextDueDay(for: a, today: today), TestDates.day(2027, 1, 5))
        XCTAssertEqual(RecurringEngine.nextDueDay(for: b, today: today), TestDates.day(2026, 12, 20))
        XCTAssertNil(RecurringEngine.nextDueDay(for: paused, today: today))
    }
}
