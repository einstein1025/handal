import Observation
import XCTest
@testable import Handal

/// AppStore 변경 함수 테스트. 임시 폴더에 저장하고, 위젯·알림 같은 부수 효과는 끈다.
@MainActor
final class AppStoreTests: XCTestCase {
    private var november: MonthKey { TestDates.month(2026, 11) }
    private var december: MonthKey { TestDates.month(2026, 12) }

    private func makeDirectory() -> URL {
        let directory = TestFactory.makeTemporaryDirectory()
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directory)
        }
        return directory
    }

    /// 기준 시각: 2026-12-10 12:00
    private func makeStore(now: Date? = nil) -> AppStore {
        let directory = makeDirectory()
        let reference = now ?? TestDates.date(2026, 12, 10, 12)
        return AppStore(fileStore: DataFileStore(directory: directory), now: reference, sideEffectsEnabled: false)
    }

    private func weeklyStudy() -> CalendarEvent {
        TestFactory.event(
            "스터디",
            start: TestDates.date(2026, 12, 1, 20),
            end: TestDates.date(2026, 12, 1, 22),
            repeatRule: .weekly
        )
    }

    private func titles(on day: DayKey, in store: AppStore) -> [String] {
        store.occurrences(on: day).map { $0.title }
    }

    // MARK: - 시작

    func testFirstLaunchStartsWithDefaults() {
        let store = makeStore()
        XCTAssertNotNil(store.paymentMethod(PaymentMethod.cashID))
        XCTAssertFalse(store.categories(for: .expense).isEmpty)
        XCTAssertFalse(store.categories(for: .income).isEmpty)
        XCTAssertFalse(store.hasAnyRecords)
        XCTAssertEqual(store.today, TestDates.day(2026, 12, 10))
        XCTAssertEqual(store.currentMonth, december)
        XCTAssertNil(store.toast)
    }

    func testChangesArePersisted() {
        let directory = makeDirectory()
        let now = TestDates.date(2026, 12, 10, 12)
        let store = AppStore(fileStore: DataFileStore(directory: directory), now: now, sideEffectsEnabled: false)
        store.save(TestFactory.expense(12_000, on: TestDates.date(2026, 12, 3), title: "점심"))
        store.setDefaultBudget(500_000)

        let reopened = AppStore(fileStore: DataFileStore(directory: directory), now: now, sideEffectsEnabled: false)
        XCTAssertEqual(reopened.data.transactions.map { $0.title }, ["점심"])
        XCTAssertEqual(reopened.settings.defaultMonthlyBudget, 500_000)
    }

    // MARK: - 반복 내역

    func testSavingRuleRecordsDueMonths() {
        let store = makeStore()
        let rule = TestFactory.rule(title: "넷플릭스", amount: 17_000, day: 5, start: november)
        store.save(rule)

        let months = store.data.transactions.compactMap { $0.recurringMonth }.sorted()
        XCTAssertEqual(months, [november, december])
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 17_000)
        XCTAssertEqual(store.recurringEntries(in: december).first?.status, .recorded)
    }

    func testDeletingRecurringTransactionSkipsMonthAndUndoRestoresIt() throws {
        let store = makeStore()
        let rule = TestFactory.rule(title: "넷플릭스", amount: 17_000, day: 5, start: november)
        store.save(rule)
        XCTAssertEqual(store.data.transactions.count, 2)

        let decemberRecord = try XCTUnwrap(store.data.transactions.first(where: { $0.recurringMonth == december }))
        store.deleteTransaction(decemberRecord.id)

        XCTAssertNil(store.transaction(decemberRecord.id))
        XCTAssertEqual(store.data.transactions.count, 1)
        XCTAssertEqual(store.rule(rule.id)?.skippedMonths.contains(december), true)
        XCTAssertEqual(store.recurringEntries(in: december).first?.status, .skipped)

        let toast = try XCTUnwrap(store.toast)
        XCTAssertTrue(toast.hasUndo)
        XCTAssertEqual(toast.message, "이번 회차를 삭제했어요")
        store.performUndo(of: toast)

        XCTAssertNotNil(store.transaction(decemberRecord.id))
        XCTAssertEqual(store.data.transactions.count, 2)
        XCTAssertEqual(store.rule(rule.id)?.skippedMonths.isEmpty, true)
    }

    func testSavingSeveralQuickEntriesAndUndo() throws {
        let store = makeStore()
        store.setDefaultBudget(100_000)
        store.save(TestFactory.expense(10_000, on: TestDates.date(2026, 12, 3), title: "전부터 있던 것"))
        store.save(newTransactions: [
            TestFactory.expense(12_000, on: TestDates.date(2026, 12, 10), title: " 점심 "),
            TestFactory.expense(70_000, on: TestDates.date(2026, 12, 10), title: "신발"),
            TestFactory.expense(0, on: TestDates.date(2026, 12, 10), title: "금액 없음"),
        ])
        XCTAssertEqual(Set(store.data.transactions.map(\.title)), ["전부터 있던 것", "점심", "신발"])
        // 예산 알림과 되돌리기를 한 토스트로 함께 보여 준다
        let toast = try XCTUnwrap(store.toast)
        XCTAssertTrue(toast.message.hasPrefix("2건을 저장했어요"), toast.message)
        XCTAssertTrue(toast.message.contains("80%"), toast.message)
        XCTAssertTrue(toast.hasUndo)
        store.performUndo(of: toast)
        XCTAssertEqual(store.data.transactions.map(\.title), ["전부터 있던 것"])
        XCTAssertNil(store.settings.budgetAlertMarks["2026-12"])
    }

    /// 지출·고정 지출·일정을 한 번에 저장하고, 되돌리면 고정 지출이 저절로 적은 내역까지 지운다
    func testSavingMixedQuickEntriesAndUndo() throws {
        let store = makeStore()
        store.save(
            newTransactions: [TestFactory.expense(12_000, on: TestDates.date(2026, 12, 10), title: "점심")],
            rules: [TestFactory.rule(title: "넷플릭스", amount: 17_000, day: 5, start: december)],
            events: [TestFactory.event("치과", start: TestDates.date(2026, 12, 11, 15), end: TestDates.date(2026, 12, 11, 16))]
        )
        XCTAssertEqual(Set(store.data.transactions.map(\.title)), ["점심", "넷플릭스"])
        XCTAssertEqual(store.data.recurringRules.map(\.title), ["넷플릭스"])
        XCTAssertEqual(store.data.events.map(\.title), ["치과"])
        let toast = try XCTUnwrap(store.toast)
        XCTAssertEqual(toast.message, "3건을 저장했어요")
        store.performUndo(of: toast)
        XCTAssertTrue(store.data.transactions.isEmpty)
        XCTAssertTrue(store.data.recurringRules.isEmpty)
        XCTAssertTrue(store.data.events.isEmpty)
    }

    func testDeletingPlainTransactionAndUndo() throws {
        let store = makeStore()
        let record = TestFactory.expense(8_000, on: TestDates.date(2026, 12, 9), title: "커피")
        store.save(record)
        store.deleteTransaction(record.id)
        XCTAssertNil(store.transaction(record.id))

        let toast = try XCTUnwrap(store.toast)
        XCTAssertEqual(toast.message, "삭제했어요")
        store.performUndo(of: toast)
        XCTAssertEqual(store.transaction(record.id)?.title, "커피")
    }

    func testResumingPausedRuleStartsFromCurrentMonth() {
        let store = makeStore()
        let rule = TestFactory.rule(title: "헬스", amount: 50_000, day: 5, start: TestDates.month(2026, 9), isActive: false)
        store.save(rule)
        XCTAssertTrue(store.data.transactions.isEmpty)
        XCTAssertEqual(store.recurringEntries(in: december).first?.status, .paused)

        store.setRuleActive(rule.id, true)
        XCTAssertEqual(store.rule(rule.id)?.isActive, true)
        XCTAssertEqual(store.rule(rule.id)?.startMonth, december)
        XCTAssertEqual(store.data.transactions.compactMap { $0.recurringMonth }, [december])
    }

    func testSkipRecurringRemovesRecordAndUndoRestoresIt() throws {
        let store = makeStore()
        let rule = TestFactory.rule(title: "넷플릭스", amount: 17_000, day: 5, start: november)
        store.save(rule)

        store.skipRecurring(rule.id, month: november)
        XCTAssertEqual(store.data.transactions.compactMap { $0.recurringMonth }, [december])
        XCTAssertEqual(store.recurringEntries(in: november).first?.status, .skipped)

        let toast = try XCTUnwrap(store.toast)
        XCTAssertEqual(toast.message, "11월은 건너뛸게요")
        store.performUndo(of: toast)
        XCTAssertEqual(store.data.transactions.count, 2)
        XCTAssertEqual(store.rule(rule.id)?.skippedMonths.isEmpty, true)
    }

    func testSaveCreatingRuleLinksFirstRecordWithoutDuplicate() {
        let store = makeStore()
        let record = TestFactory.expense(55_000, on: TestDates.date(2026, 12, 3, 9), title: "통신비")
        let rule = TestFactory.rule(title: "통신비", amount: 55_000, day: 3, start: december)
        store.save(record, creatingRule: rule)

        XCTAssertEqual(store.data.transactions.count, 1)
        XCTAssertEqual(store.data.recurringRules.count, 1)
        XCTAssertEqual(store.transaction(record.id)?.recurringRuleID, rule.id)
        XCTAssertEqual(store.transaction(record.id)?.recurringMonth, december)

        // 다음 달이 되면 자동으로 기록된다
        store.refreshNow(to: TestDates.date(2027, 1, 4, 9))
        XCTAssertEqual(store.data.transactions.count, 2)
        XCTAssertEqual(store.recurringEntries(in: TestDates.month(2027, 1)).first?.status, .recorded)
    }

    func testChangingRuleDayMovesThisMonthsRecord() throws {
        // 12월 7일에 "매달 7일" 고정 수입을 등록하면 오늘 바로 기록된다
        let store = makeStore(now: TestDates.date(2026, 12, 7, 15))
        var rule = TestFactory.rule(kind: .income, title: "알바비", amount: 420_000, day: 7, start: december)
        store.save(rule)
        let recordID = try XCTUnwrap(store.data.transactions.first?.id)
        XCTAssertEqual(store.recurringEntries(in: december).first?.status, .recorded)

        // "매달 10일"로 바꾸면 이번 달 기록도 10일로 옮겨지고, 그날까지는 예정이다
        rule.dayOfMonth = 10
        store.save(rule)
        XCTAssertEqual(store.data.transactions.count, 1)
        XCTAssertEqual(store.transaction(recordID)?.date, TestDates.date(2026, 12, 10, 9))
        let item = try XCTUnwrap(store.recurringEntries(in: december).first)
        XCTAssertEqual(item.status, .upcoming)
        XCTAssertEqual(item.day, TestDates.day(2026, 12, 10))
        XCTAssertEqual(store.ledger(for: december).incomeTotal, 0)
        XCTAssertEqual(store.ledger(for: december).pendingIncomeTotal, 420_000)
    }

    func testRecordLeftOnOldRuleDayIsFixedWhenAppOpens() throws {
        // 예전 버전에서 규칙만 10일로 바뀌고 기록은 7일에 남은 데이터
        let directory = makeDirectory()
        let now = TestDates.date(2026, 12, 7, 15)
        let fileStore = DataFileStore(directory: directory)
        let store = AppStore(fileStore: fileStore, now: now, sideEffectsEnabled: false)
        let rule = TestFactory.rule(kind: .income, title: "알바비", amount: 420_000, day: 7, start: december)
        store.save(rule)
        var stale = store.data
        let ruleIndex = try XCTUnwrap(stale.recurringRules.firstIndex { $0.id == rule.id })
        stale.recurringRules[ruleIndex].dayOfMonth = 10
        try fileStore.save(stale)

        let reopened = AppStore(fileStore: DataFileStore(directory: directory), now: now, sideEffectsEnabled: false)
        XCTAssertEqual(reopened.data.transactions.count, 1)
        XCTAssertEqual(reopened.data.transactions.first?.date, TestDates.date(2026, 12, 10, 9))
        XCTAssertEqual(reopened.recurringEntries(in: december).first?.status, .upcoming)
    }

    func testDeleteRuleKeepsRecordsAsPlainTransactions() throws {
        let store = makeStore()
        let rule = TestFactory.rule(title: "넷플릭스", amount: 17_000, day: 5, start: november)
        store.save(rule)

        store.deleteRule(rule.id, removeRecordedTransactions: false)
        XCTAssertNil(store.rule(rule.id))
        XCTAssertEqual(store.data.transactions.count, 2)
        XCTAssertTrue(store.data.transactions.allSatisfy { $0.recurringRuleID == nil && $0.recurringMonth == nil })

        let toast = try XCTUnwrap(store.toast)
        store.performUndo(of: toast)
        XCTAssertNotNil(store.rule(rule.id))
        XCTAssertEqual(store.data.transactions.count, 2)
        XCTAssertTrue(store.data.transactions.allSatisfy { $0.recurringRuleID == rule.id })
    }

    // MARK: - 할부

    func testPayOffInstallmentAndUndo() throws {
        let store = makeStore()
        let purchase = TestFactory.expense(600_000, on: TestDates.date(2026, 10, 10, 9), title: "노트북", installment: Installment(months: 6))
        store.save(purchase)
        let before = try XCTUnwrap(store.transaction(purchase.id))
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 100_000)

        store.payOffInstallment(purchase.id, in: december)
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 400_000)
        XCTAssertTrue(store.ledger(for: TestDates.month(2027, 1)).entries.isEmpty)
        XCTAssertEqual(store.installmentSummaries(in: december).first?.isPaidOff, true)

        let toast = try XCTUnwrap(store.toast)
        store.performUndo(of: toast)
        XCTAssertNil(store.transaction(purchase.id)?.installment?.paidOffMonth)
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 100_000)
        // 되돌리기는 상환 전 기록을 그대로 (수정 시각 포함) 돌려놓는다
        XCTAssertEqual(store.transaction(purchase.id), before)
    }

    // MARK: - 복사 · 재실행 · 날짜 변경

    func testDuplicatingRecurringRecordKeepsOriginal() throws {
        let store = makeStore()
        let rule = TestFactory.rule(title: "넷플릭스", amount: 17_000, day: 5, start: december)
        store.save(rule)
        let original = try XCTUnwrap(store.data.transactions.first(where: { $0.recurringMonth == december }))

        // "복사해서 새로 기록": 새 ID 로 같은 내용을 저장해도 원래 회차가 지워지면 안 된다
        var duplicate = original
        duplicate.id = UUID()
        duplicate.date = TestDates.date(2026, 12, 10, 12)
        store.save(duplicate)

        XCTAssertNotNil(store.transaction(original.id))
        let saved = try XCTUnwrap(store.transaction(duplicate.id))
        XCTAssertNil(saved.recurringRuleID)
        XCTAssertNil(saved.recurringMonth)
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 34_000)
        XCTAssertEqual(store.recurringEntries(in: december).first?.transactionID, original.id)
    }

    func testDuplicatedInstallmentStartsWithoutPayoff() {
        let store = makeStore()
        var installment = Installment(months: 3)
        installment.paidOffMonth = TestDates.month(2026, 11)
        let copy = TestFactory.expense(300_000, on: TestDates.date(2026, 12, 2), title: "에어팟", installment: installment)
        store.save(copy)
        XCTAssertNil(store.transaction(copy.id)?.installment?.paidOffMonth)
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 100_000)
    }

    func testReactivatingRuleThroughSaveDoesNotBackfill() throws {
        let store = makeStore()
        let rule = TestFactory.rule(title: "헬스", amount: 50_000, day: 5, start: TestDates.month(2026, 9), isActive: false)
        store.save(rule)
        XCTAssertTrue(store.data.transactions.isEmpty)

        // 편집 화면의 "사용 중" 토글로 다시 켜고 저장
        var edited = try XCTUnwrap(store.rule(rule.id))
        edited.isActive = true
        store.save(edited)

        XCTAssertEqual(store.rule(rule.id)?.startMonth, december)
        XCTAssertEqual(store.data.transactions.compactMap { $0.recurringMonth }, [december])
    }

    func testDeletedRecurringInstanceIsNotRecreatedAfterReopen() throws {
        let directory = makeDirectory()
        let store = AppStore(fileStore: DataFileStore(directory: directory), now: TestDates.date(2026, 12, 10, 12), sideEffectsEnabled: false)
        store.save(TestFactory.rule(title: "넷플릭스", amount: 17_000, day: 5, start: november))
        let decemberRecord = try XCTUnwrap(store.data.transactions.first(where: { $0.recurringMonth == december }))
        store.deleteTransaction(decemberRecord.id)

        let reopened = AppStore(fileStore: DataFileStore(directory: directory), now: TestDates.date(2027, 1, 6, 9), sideEffectsEnabled: false)
        let months = reopened.data.transactions.compactMap { $0.recurringMonth }.sorted()
        XCTAssertEqual(months, [november, TestDates.month(2027, 1)])
    }

    func testDay31RuleBackfillsClampedDatesAfterLongAbsence() {
        let directory = makeDirectory()
        let store = AppStore(fileStore: DataFileStore(directory: directory), now: TestDates.date(2026, 9, 2, 12), sideEffectsEnabled: false)
        store.save(TestFactory.rule(title: "월세", amount: 500_000, day: 31, start: TestDates.month(2026, 9)))
        XCTAssertTrue(store.data.transactions.isEmpty)

        // 반년 가까이 앱을 열지 않았다가 다시 연다
        let reopened = AppStore(fileStore: DataFileStore(directory: directory), now: TestDates.date(2027, 3, 1, 8), sideEffectsEnabled: false)
        let days = reopened.data.transactions.map { DayKey(date: $0.date) }.sorted()
        XCTAssertEqual(days, [
            TestDates.day(2026, 9, 30),
            TestDates.day(2026, 10, 31),
            TestDates.day(2026, 11, 30),
            TestDates.day(2026, 12, 31),
            TestDates.day(2027, 1, 31),
            TestDates.day(2027, 2, 28),
        ])
    }

    func testRefreshNowRollsPendingIntoSpent() {
        let store = makeStore(now: TestDates.date(2026, 12, 10, 23, 50))
        store.save(TestFactory.expense(30_000, on: TestDates.date(2026, 12, 11, 12), title: "공연 예매"))
        XCTAssertEqual(store.ledger(for: december).pendingExpenseTotal, 30_000)
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 0)

        store.refreshNow(to: TestDates.date(2026, 12, 11, 0, 5))
        XCTAssertEqual(store.today, TestDates.day(2026, 12, 11))
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 30_000)
        XCTAssertEqual(store.ledger(for: december).pendingExpenseTotal, 0)
    }

    func testImportingInvalidBackupLeavesDataUntouched() throws {
        let store = makeStore()
        store.save(TestFactory.expense(10_000, on: TestDates.date(2026, 12, 3), title: "점심"))
        let before = store.data

        let folder = makeDirectory()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("깨진-백업.json")
        try Data("{ 깨진 파일".utf8).write(to: url)

        XCTAssertThrowsError(try store.importBackup(from: url))
        XCTAssertEqual(store.data, before)
    }

    // MARK: - 예산 알림

    func testBudgetAlertLevels() {
        XCTAssertEqual(AppStore.budgetAlertLevel(spent: 79_999, budget: 100_000), 0)
        XCTAssertEqual(AppStore.budgetAlertLevel(spent: 80_000, budget: 100_000), 80)
        XCTAssertEqual(AppStore.budgetAlertLevel(spent: 99_999, budget: 100_000), 80)
        XCTAssertEqual(AppStore.budgetAlertLevel(spent: 100_000, budget: 100_000), 100)
        XCTAssertEqual(AppStore.budgetAlertLevel(spent: 500_000, budget: 0), 0)
    }

    func testBudgetAlertMarksAreRecordedOnceAndReset() {
        let store = makeStore()
        store.setDefaultBudget(100_000)

        store.save(TestFactory.expense(50_000, on: TestDates.date(2026, 12, 3)))
        XCTAssertNil(store.settings.budgetAlertMarks["2026-12"])

        store.save(TestFactory.expense(30_000, on: TestDates.date(2026, 12, 4)))
        XCTAssertEqual(store.settings.budgetAlertMarks["2026-12"], 80)
        XCTAssertEqual(store.toast?.message, "이번 달 예산의 80%를 썼어요")

        store.save(TestFactory.expense(25_000, on: TestDates.date(2026, 12, 5)))
        XCTAssertEqual(store.settings.budgetAlertMarks["2026-12"], 100)
        XCTAssertEqual(store.toast?.message, "이번 달 예산을 넘었어요")

        // 예산을 늘리면 단계가 다시 낮아져, 나중에 다시 넘으면 또 알려 준다
        store.setDefaultBudget(1_000_000)
        XCTAssertNil(store.settings.budgetAlertMarks["2026-12"])
    }

    func testPastMonthExpenseDoesNotTriggerBudgetAlert() {
        let store = makeStore()
        store.setDefaultBudget(100_000)
        store.save(TestFactory.expense(500_000, on: TestDates.date(2026, 11, 3)))
        XCTAssertNil(store.settings.budgetAlertMarks["2026-12"])
        XCTAssertNil(store.settings.budgetAlertMarks["2026-11"])
    }

    // MARK: - 일정

    func testDeleteEventScopes() throws {
        let store = makeStore()
        let event = weeklyStudy()
        store.save(event)
        XCTAssertEqual(titles(on: TestDates.day(2026, 12, 8), in: store), ["스터디"])

        store.deleteEvent(event.id, scope: .thisOccurrence, occurrenceDay: TestDates.day(2026, 12, 8))
        XCTAssertTrue(titles(on: TestDates.day(2026, 12, 8), in: store).isEmpty)
        XCTAssertEqual(titles(on: TestDates.day(2026, 12, 15), in: store), ["스터디"])

        store.deleteEvent(event.id, scope: .thisAndFollowing, occurrenceDay: TestDates.day(2026, 12, 22))
        XCTAssertTrue(titles(on: TestDates.day(2026, 12, 22), in: store).isEmpty)
        XCTAssertTrue(titles(on: TestDates.day(2026, 12, 29), in: store).isEmpty)
        XCTAssertEqual(titles(on: TestDates.day(2026, 12, 15), in: store), ["스터디"])

        store.deleteEvent(event.id, scope: .all, occurrenceDay: TestDates.day(2026, 12, 15))
        XCTAssertNil(store.event(event.id))

        let toast = try XCTUnwrap(store.toast)
        XCTAssertEqual(toast.message, "일정을 삭제했어요")
        store.performUndo(of: toast)
        XCTAssertNotNil(store.event(event.id))
        XCTAssertEqual(titles(on: TestDates.day(2026, 12, 15), in: store), ["스터디"])
        XCTAssertTrue(titles(on: TestDates.day(2026, 12, 8), in: store).isEmpty)
    }

    func testDeletingFromFirstOccurrenceRemovesWholeSeries() {
        let store = makeStore()
        let event = weeklyStudy()
        store.save(event)
        store.deleteEvent(event.id, scope: .thisAndFollowing, occurrenceDay: TestDates.day(2026, 12, 1))
        XCTAssertNil(store.event(event.id))
    }

    func testEditingSingleOccurrenceDetachesIt() {
        let store = makeStore()
        let event = weeklyStudy()
        store.save(event)

        var edited = event
        edited.title = "특강"
        edited.start = TestDates.date(2026, 12, 15, 19)
        edited.end = TestDates.date(2026, 12, 15, 21)
        store.save(edited, scope: .thisOccurrence, occurrenceStart: TestDates.date(2026, 12, 15, 20))

        XCTAssertEqual(store.data.events.count, 2)
        XCTAssertEqual(store.event(event.id)?.title, "스터디")
        XCTAssertEqual(store.event(event.id)?.excludedDays.contains(TestDates.day(2026, 12, 15)), true)
        XCTAssertEqual(titles(on: TestDates.day(2026, 12, 15), in: store), ["특강"])
        XCTAssertEqual(titles(on: TestDates.day(2026, 12, 22), in: store), ["스터디"])
    }

    func testEditingThisAndFollowingSplitsSeries() {
        let store = makeStore()
        let event = weeklyStudy()
        store.save(event)

        var edited = event
        edited.title = "심화 스터디"
        edited.start = TestDates.date(2026, 12, 15, 20)
        edited.end = TestDates.date(2026, 12, 15, 22)
        store.save(edited, scope: .thisAndFollowing, occurrenceStart: TestDates.date(2026, 12, 15, 20))

        XCTAssertEqual(store.data.events.count, 2)
        XCTAssertEqual(titles(on: TestDates.day(2026, 12, 8), in: store), ["스터디"])
        XCTAssertEqual(titles(on: TestDates.day(2026, 12, 15), in: store), ["심화 스터디"])
        XCTAssertEqual(titles(on: TestDates.day(2026, 12, 29), in: store), ["심화 스터디"])
    }

    func testEditingAllOccurrencesShiftsSeriesStart() {
        let store = makeStore()
        let event = weeklyStudy()
        store.save(event)

        var edited = event
        edited.start = TestDates.date(2026, 12, 15, 19)
        edited.end = TestDates.date(2026, 12, 15, 21)
        store.save(edited, scope: .all, occurrenceStart: TestDates.date(2026, 12, 15, 20))

        XCTAssertEqual(store.data.events.count, 1)
        XCTAssertEqual(store.event(event.id)?.start, TestDates.date(2026, 12, 1, 19))
        XCTAssertEqual(store.occurrences(on: TestDates.day(2026, 12, 8)).first?.start, TestDates.date(2026, 12, 8, 19))
    }

    func testDeletingMultiDayOccurrenceFromLaterDayUsesItsStartDay() {
        let store = makeStore()
        // 12/5(토)–12/6(일), 매주
        let camping = TestFactory.event(
            "주말 캠핑",
            start: TestDates.date(2026, 12, 5, 0),
            end: TestDates.date(2026, 12, 6, 0),
            allDay: true,
            repeatRule: .weekly
        )
        store.save(camping)

        // 일요일(둘째 날) 화면에서 "이 일정만" 삭제
        store.deleteEvent(camping.id, scope: .thisOccurrence, occurrenceDay: TestDates.day(2026, 12, 13))
        XCTAssertEqual(store.event(camping.id)?.excludedDays, Set([TestDates.day(2026, 12, 12)]))
        XCTAssertTrue(titles(on: TestDates.day(2026, 12, 12), in: store).isEmpty)
        XCTAssertTrue(titles(on: TestDates.day(2026, 12, 13), in: store).isEmpty)
        XCTAssertEqual(titles(on: TestDates.day(2026, 12, 19), in: store), ["주말 캠핑"])
        XCTAssertEqual(titles(on: TestDates.day(2026, 12, 20), in: store), ["주말 캠핑"])
    }

    func testDeletingFollowingWhenEarlierOccurrencesWereRemovedDeletesEvent() {
        let store = makeStore()
        let event = weeklyStudy()
        store.save(event)
        store.deleteEvent(event.id, scope: .thisOccurrence, occurrenceDay: TestDates.day(2026, 12, 1))
        store.deleteEvent(event.id, scope: .thisAndFollowing, occurrenceDay: TestDates.day(2026, 12, 8))

        // 보이는 회차가 하나도 남지 않으므로 일정 자체가 지워진다 (검색에도 안 나온다)
        XCTAssertNil(store.event(event.id))
        XCTAssertTrue(store.search("스터디").events.isEmpty)
    }

    func testDetachingNonRepeatingEventDoesNotDuplicate() {
        let store = makeStore()
        let dentist = TestFactory.event("치과", start: TestDates.date(2026, 12, 12, 10), end: TestDates.date(2026, 12, 12, 11))
        store.save(dentist)

        var edited = dentist
        edited.title = "치과 스케일링"
        store.detachOccurrence(eventID: dentist.id, day: TestDates.day(2026, 12, 12), edited: edited)

        XCTAssertEqual(store.data.events.count, 1)
        XCTAssertEqual(store.event(dentist.id)?.title, "치과 스케일링")
    }

    func testEditingAllOccurrencesMovesExclusionsWithTheSeries() {
        let store = makeStore()
        // 화요일 스터디, 12/8 회차는 지운 상태
        var event = weeklyStudy()
        event.excludedDays = [TestDates.day(2026, 12, 8)]
        store.save(event)

        // 12/15 회차를 수요일(12/16)로 옮기며 "모든 일정"
        var edited = event
        edited.start = TestDates.date(2026, 12, 16, 20)
        edited.end = TestDates.date(2026, 12, 16, 22)
        store.save(edited, scope: .all, occurrenceStart: TestDates.date(2026, 12, 15, 20))

        XCTAssertEqual(store.event(event.id)?.start, TestDates.date(2026, 12, 2, 20))
        XCTAssertEqual(store.event(event.id)?.excludedDays, Set([TestDates.day(2026, 12, 9)]))
        XCTAssertTrue(titles(on: TestDates.day(2026, 12, 9), in: store).isEmpty)
        XCTAssertEqual(titles(on: TestDates.day(2026, 12, 16), in: store), ["스터디"])
    }

    func testAllDayEventIsNormalizedToStartOfDay() {
        let store = makeStore()
        let event = TestFactory.event("기념일", start: TestDates.date(2026, 12, 13, 15), end: TestDates.date(2026, 12, 13, 18), allDay: true)
        store.save(event)
        XCTAssertEqual(store.event(event.id)?.start, TestDates.date(2026, 12, 13, 0))
        XCTAssertEqual(store.event(event.id)?.end, TestDates.date(2026, 12, 13, 0))
    }

    // MARK: - 결제수단 · 카테고리

    func testCashCannotBeDeletedAndUsedCardIsProtected() {
        let store = makeStore()
        XCTAssertFalse(store.deletePaymentMethod(PaymentMethod.cashID))

        let card = PaymentMethod(name: "국민카드", kind: .credit, createdAt: TestDates.fixedCreatedAt)
        store.save(card)
        XCTAssertEqual(store.activeCards.map { $0.id }, [card.id])

        store.save(TestFactory.expense(10_000, on: TestDates.date(2026, 12, 3), payment: card.id))
        XCTAssertTrue(store.isPaymentMethodInUse(card.id))
        XCTAssertFalse(store.deletePaymentMethod(card.id))
        XCTAssertNotNil(store.paymentMethod(card.id))

        let unused = PaymentMethod(name: "신한카드", kind: .debit, createdAt: TestDates.fixedCreatedAt)
        store.save(unused)
        XCTAssertTrue(store.deletePaymentMethod(unused.id))
        XCTAssertNil(store.paymentMethod(unused.id))
    }

    func testDeletingUsedCategoryArchivesIt() throws {
        let store = makeStore()
        let category = try XCTUnwrap(store.categories(for: .expense).first)
        store.save(TestFactory.expense(10_000, on: TestDates.date(2026, 12, 3), category: category.id))

        XCTAssertFalse(store.deleteCategory(category.id))
        XCTAssertEqual(store.category(category.id)?.isArchived, true)
        XCTAssertFalse(store.categories(for: .expense).contains { $0.id == category.id })
        XCTAssertTrue(store.categories(for: .expense, includeArchived: true).contains { $0.id == category.id })
    }

    func testMovedMatchesListOnMoveRules() {
        let items = ["a", "b", "c", "d"]
        XCTAssertEqual(AppStore.moved(items, fromOffsets: IndexSet(integer: 0), toOffset: 3), ["b", "c", "a", "d"])
        XCTAssertEqual(AppStore.moved(items, fromOffsets: IndexSet(integer: 3), toOffset: 0), ["d", "a", "b", "c"])
        XCTAssertEqual(AppStore.moved(items, fromOffsets: IndexSet(integer: 1), toOffset: 4), ["a", "c", "d", "b"])
        XCTAssertEqual(AppStore.moved(items, fromOffsets: IndexSet([0, 1]), toOffset: 4), ["c", "d", "a", "b"])
    }

    // MARK: - 전체 데이터

    func testEraseAllDataKeepsOnboardingAndCanBeUndone() throws {
        let store = makeStore()
        store.updateSettings { $0.hasCompletedOnboarding = true }
        store.save(TestFactory.expense(10_000, on: TestDates.date(2026, 12, 3)))
        store.save(weeklyStudy())
        XCTAssertTrue(store.hasAnyRecords)

        store.eraseAllData()
        XCTAssertFalse(store.hasAnyRecords)
        XCTAssertTrue(store.settings.hasCompletedOnboarding)
        XCTAssertNotNil(store.paymentMethod(PaymentMethod.cashID))
        XCTAssertFalse(store.categories(for: .expense).isEmpty)

        let toast = try XCTUnwrap(store.toast)
        store.performUndo(of: toast)
        XCTAssertEqual(store.data.transactions.count, 1)
        XCTAssertEqual(store.data.events.count, 1)
    }

    /// 캘린더를 보는 방식만 바꾸면 계산해 둔 것은 그대로 두고, 파일에는 바로 적는다
    func testCalendarStyleAloneIsSavedWithoutStartingOver() {
        let directory = makeDirectory()
        let now = TestDates.date(2026, 12, 10, 12)
        let store = AppStore(fileStore: DataFileStore(directory: directory), now: now, sideEffectsEnabled: false)
        store.save(TestFactory.expense(10_000, on: TestDates.date(2026, 12, 3)))
        let version = store.version
        let spent = store.ledger(for: store.currentMonth).expenseTotal

        store.updateSettings { $0.calendarStyle = .stack }
        XCTAssertEqual(store.settings.calendarStyle, .stack)
        XCTAssertEqual(store.version, version)
        XCTAssertEqual(store.ledger(for: store.currentMonth).expenseTotal, spent)
        XCTAssertEqual(DataFileStore(directory: directory).load().settings.calendarStyle, .stack)

        // 다른 설정이 함께 바뀌면 전처럼 모두 새로 계산한다
        store.updateSettings { settings in
            settings.calendarStyle = .list
            settings.weekStartsOnMonday.toggle()
        }
        XCTAssertGreaterThan(store.version, version)
        XCTAssertEqual(DataFileStore(directory: directory).load().settings.calendarStyle, .list)
    }

    /// 보기 방식만 바꾸면 그 값을 읽는 화면에만 알린다. 미리 그려 둔 옆 달까지 다시 그리지 않게
    func testCalendarStyleAloneTellsOnlyWhoeverReadsIt() {
        let store = makeStore()
        let everyone = expectation(description: "data")
        everyone.isInverted = true
        let styleReader = expectation(description: "calendarStyle")
        withObservationTracking {
            _ = store.settings.showHolidays
            _ = store.version
        } onChange: {
            everyone.fulfill()
        }
        withObservationTracking {
            _ = store.calendarStyle
        } onChange: {
            styleReader.fulfill()
        }
        store.updateSettings { $0.calendarStyle = .stack }
        wait(for: [styleReader, everyone], timeout: 0.1)
        XCTAssertEqual(store.calendarStyle, .stack)

        // 다른 설정이 바뀌어도 보기 방식을 읽는 화면은 새 값을 받는다
        let afterOtherChange = expectation(description: "calendarStyle again")
        withObservationTracking {
            _ = store.calendarStyle
        } onChange: {
            afterOtherChange.fulfill()
        }
        store.updateSettings { settings in
            settings.calendarStyle = .list
            settings.showHolidays.toggle()
        }
        wait(for: [afterOtherChange], timeout: 0.1)
        XCTAssertEqual(store.calendarStyle, .list)
    }

    /// "일정명 표시"도 보기 방식처럼 그 값만 저장하고 다른 계산은 다시 하지 않는다
    func testEventNamesInCalendarAreSavedWithoutStartingOver() {
        let directory = makeDirectory()
        let now = TestDates.date(2026, 12, 10, 12)
        let store = AppStore(fileStore: DataFileStore(directory: directory), now: now, sideEffectsEnabled: false)
        XCTAssertFalse(store.showsEventNamesInCalendar)
        let version = store.version
        store.updateSettings { $0.showEventNamesInCalendar = true }
        XCTAssertTrue(store.showsEventNamesInCalendar)
        XCTAssertEqual(store.version, version)
        XCTAssertTrue(DataFileStore(directory: directory).load().settings.showEventNamesInCalendar)
    }

    func testLoadSampleDataKeepsDisplaySettings() {
        let store = makeStore()
        store.updateSettings { settings in
            settings.weekStartsOnMonday = true
            settings.showHolidays = false
        }
        store.loadSampleData()
        XCTAssertTrue(store.hasAnyRecords)
        XCTAssertTrue(store.settings.weekStartsOnMonday)
        XCTAssertFalse(store.settings.showHolidays)
        XCTAssertTrue(store.settings.hasCompletedOnboarding)
        XCTAssertGreaterThan(store.settings.defaultMonthlyBudget, 0)
    }
}
