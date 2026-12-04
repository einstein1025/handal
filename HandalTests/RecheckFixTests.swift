import XCTest
@testable import Handal

/// 재점검 수정 사항 테스트
/// - 반복 내역 알림: 이미 기록된 회차의 날짜를 따른다 (NotificationPlanner)
/// - 할부 중도 상환: 예산 알림을 되돌리기 토스트에 함께 담는다 (AppStore.payOffInstallment)
/// - 밤 11시 이후 만든 일정: 지나지 않은 시작 시각이면 알림이 예약된다
@MainActor
final class RecheckFixTests: XCTestCase {
    private var december: MonthKey { TestDates.month(2026, 12) }
    private var january: MonthKey { TestDates.month(2027, 1) }
    private var february: MonthKey { TestDates.month(2027, 2) }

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

    private func recurringIdentifier(_ rule: RecurringRule, _ month: MonthKey) -> String {
        "\(NotificationPlanner.identifierPrefix)recurring.\(rule.id.uuidString).\(month.description)"
    }

    private func recurringPlans(_ plans: [PlannedNotification], rule: RecurringRule, month: MonthKey) -> [PlannedNotification] {
        let identifier = recurringIdentifier(rule, month)
        return plans.filter { $0.identifier == identifier }
    }

    private func linked(_ record: TransactionRecord, to rule: RecurringRule, month: MonthKey) -> TransactionRecord {
        var copy = record
        copy.recurringRuleID = rule.id
        copy.recurringMonth = month
        return copy
    }

    // MARK: - 반복 내역 알림 (이미 기록된 회차)

    func testLinkedRecordAfterTodayIsRemindedEveningBeforeItsOwnDate() throws {
        // 오늘: 2026-12-05 정오
        let now = TestDates.date(2026, 12, 5, 12)
        var rule = TestFactory.rule(kind: .income, title: "월급", amount: 3_000_000, day: 25, start: december)
        rule.remindDayBefore = true
        // 25일 월급을 이번 달은 오늘부터 10일 뒤(15일)로 미리 적고 '고정 수입으로 등록'을 켰다
        let record = linked(
            TestFactory.income(3_200_000, on: TestDates.date(2026, 12, 15), title: "월급"),
            to: rule,
            month: december
        )

        var data = TestFactory.baseData()
        data.settings.recurringRemindersEnabled = true
        data.recurringRules = [rule]
        data.transactions = [record]

        let plans = NotificationPlanner.plan(data: data, now: now, calendar: TestDates.calendar)

        // 이번 달: 규칙의 25일이 아니라 기록된 내역의 날짜(15일) 전날 오후 8시, 내역의 금액으로
        let decemberPlans = recurringPlans(plans, rule: rule, month: december)
        XCTAssertEqual(decemberPlans.count, 1)
        let decemberPlan = try XCTUnwrap(decemberPlans.first)
        XCTAssertEqual(decemberPlan.fireDate, TestDates.date(2026, 12, 14, NotificationPlanner.reminderHour))
        XCTAssertEqual(
            decemberPlan.fireDate,
            CalendarMath.date(on: TestDates.day(2026, 12, 14), hour: 20, calendar: TestDates.calendar)
        )
        XCTAssertEqual(decemberPlan.title, "내일 입금 예정이에요")
        XCTAssertEqual(decemberPlan.body, "내일 월급 \(NotificationPlanner.wonText(3_200_000))이 들어와요")
        XCTAssertFalse(decemberPlan.body.contains(NotificationPlanner.wonText(3_000_000)))
        XCTAssertEqual(decemberPlan.threadIdentifier, "\(NotificationPlanner.identifierPrefix)recurring")
        XCTAssertEqual(decemberPlan.url, HandalDeepLink.ledger(december).urlString)

        // 다음 달부터는 규칙대로 (25일 전날, 규칙의 금액)
        let januaryPlan = try XCTUnwrap(recurringPlans(plans, rule: rule, month: january).first)
        XCTAssertEqual(januaryPlan.fireDate, TestDates.date(2027, 1, 24, 20))
        XCTAssertEqual(januaryPlan.body, "내일 월급 \(NotificationPlanner.wonText(3_000_000))이 들어와요")

        // 90일 안: 12월 14일, 1월 24일, 2월 24일 (3월 24일은 범위 밖)
        let ruleIdentifiers = plans
            .filter { $0.identifier.hasPrefix("\(NotificationPlanner.identifierPrefix)recurring.\(rule.id.uuidString).") }
            .map { $0.identifier }
        XCTAssertEqual(ruleIdentifiers, [
            recurringIdentifier(rule, december),
            recurringIdentifier(rule, january),
            recurringIdentifier(rule, february),
        ])
    }

    func testLinkedRecordBeforeNowSkipsOnlyThatMonth() throws {
        // 오늘: 2026-12-05 정오
        let now = TestDates.date(2026, 12, 5, 12)
        var rule = TestFactory.rule(title: "통신비", amount: 55_000, day: 20, start: december)
        rule.remindDayBefore = true

        var data = TestFactory.baseData()
        data.settings.recurringRemindersEnabled = true
        data.recurringRules = [rule]

        // 기록이 없으면 이번 달도 20일 전날 알린다 (아래 결과가 기록 때문임을 확인)
        let withoutRecord = NotificationPlanner.plan(data: data, now: now, calendar: TestDates.calendar)
        let unrecordedPlan = try XCTUnwrap(recurringPlans(withoutRecord, rule: rule, month: december).first)
        XCTAssertEqual(unrecordedPlan.fireDate, TestDates.date(2026, 12, 19, 20))

        // 이번 달 회차를 3일(오늘보다 앞)에 이미 기록했다
        data.transactions = [
            linked(TestFactory.expense(55_000, on: TestDates.date(2026, 12, 3), title: "통신비"), to: rule, month: december),
        ]
        let plans = NotificationPlanner.plan(data: data, now: now, calendar: TestDates.calendar)

        XCTAssertTrue(recurringPlans(plans, rule: rule, month: december).isEmpty)

        // 다음 달은 그대로 알린다
        let januaryPlan = try XCTUnwrap(recurringPlans(plans, rule: rule, month: january).first)
        XCTAssertEqual(januaryPlan.fireDate, TestDates.date(2027, 1, 19, 20))
        XCTAssertEqual(januaryPlan.title, "내일 결제 예정이에요")
        XCTAssertEqual(januaryPlan.body, "내일 통신비 \(NotificationPlanner.wonText(55_000))이 나가요")
        XCTAssertEqual(recurringPlans(plans, rule: rule, month: february).count, 1)
    }

    // MARK: - 할부 중도 상환 + 예산 알림

    func testPayOffInCurrentMonthRecords80MarkAndKeepsUndo() throws {
        let store = makeStore()
        XCTAssertEqual(store.currentMonth, december)
        store.setDefaultBudget(450_000)

        // 600,000원 6개월 할부 (10월부터 매달 100,000원)
        let purchase = TestFactory.expense(600_000, on: TestDates.date(2026, 10, 10, 9), title: "노트북", installment: Installment(months: 6))
        store.save(purchase)
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 100_000)
        XCTAssertNil(store.settings.budgetAlertMarks[december.description])

        // 이번 달에 남은 400,000원을 갚으면 예산(450,000원)의 80%를 넘는다
        store.payOffInstallment(purchase.id, in: december)
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 400_000)
        XCTAssertEqual(store.settings.budgetAlertMarks[december.description], 80)

        let toast = try XCTUnwrap(store.toast)
        XCTAssertTrue(toast.hasUndo)
        XCTAssertTrue(toast.message.contains("예산"))
        XCTAssertEqual(toast.message, "남은 할부를 갚았어요. 이번 달 예산의 80%를 썼어요")

        // 되돌리기는 그대로 동작한다
        store.performUndo(of: toast)
        XCTAssertNil(store.transaction(purchase.id)?.installment?.paidOffMonth)
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 100_000)
        // 이번에 기록한 알림 단계도 되돌려, 나중에 실제로 넘으면 다시 알린다
        XCTAssertNil(store.settings.budgetAlertMarks[december.description])
    }

    func testPayOffInCurrentMonthOverBudgetRecords100MarkAndKeepsUndo() throws {
        let store = makeStore()
        store.setDefaultBudget(350_000)

        let purchase = TestFactory.expense(600_000, on: TestDates.date(2026, 10, 10, 9), title: "노트북", installment: Installment(months: 6))
        store.save(purchase)
        XCTAssertNil(store.settings.budgetAlertMarks[december.description])

        store.payOffInstallment(purchase.id, in: december)
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 400_000)
        XCTAssertEqual(store.settings.budgetAlertMarks[december.description], 100)

        let toast = try XCTUnwrap(store.toast)
        XCTAssertTrue(toast.hasUndo)
        XCTAssertTrue(toast.message.contains("예산"))
        XCTAssertEqual(toast.message, "남은 할부를 갚았어요. 이번 달 예산을 넘었어요")

        store.performUndo(of: toast)
        XCTAssertNil(store.settings.budgetAlertMarks[december.description])
    }

    func testPayOffInOtherMonthKeepsPlainUndoToast() throws {
        let store = makeStore()
        // 예산을 나중에 정해서, 이번 달 지출이 예산을 넘었어도 아직 알림 단계는 없다
        store.save(TestFactory.expense(200_000, on: TestDates.date(2026, 12, 3), title: "월세"))
        let purchase = TestFactory.expense(600_000, on: TestDates.date(2026, 10, 10, 9), title: "노트북", installment: Installment(months: 6))
        store.save(purchase)
        store.setDefaultBudget(250_000)
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 300_000)
        XCTAssertNil(store.settings.budgetAlertMarks[december.description])

        // 다음 달에 갚는 것으로 하면 이번 달 예산 알림은 건드리지 않는다
        store.payOffInstallment(purchase.id, in: january)
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 300_000)
        XCTAssertNil(store.settings.budgetAlertMarks[december.description])

        let toast = try XCTUnwrap(store.toast)
        XCTAssertTrue(toast.hasUndo)
        XCTAssertEqual(toast.message, "남은 할부를 한 번에 갚았어요")
    }

    // MARK: - 밤 11시 이후 만든 일정

    func testLateNightEventAfterNowKeepsItsAlertAndSpansMidnight() throws {
        // 밤 11시 52분: 새 일정 기본 시작은 이미 지난 23:00 이 아니라 5분 단위로 올린 23:55
        let now = TestDates.date(2026, 12, 10, 23, 52)
        let today = TestDates.day(2026, 12, 10)
        let start = CalendarMath.date(on: today, hour: 23, minute: 55, calendar: TestDates.calendar)
        var lateEvent = TestFactory.event("야식", start: start, end: start.addingTimeInterval(60 * 60))
        lateEvent.alert = .atTime
        // 예전 기본값(23:00 시작)이었다면 알림 시각이 이미 지나 예약되지 않는다
        var pastStartEvent = TestFactory.event("지난 시각", start: TestDates.date(2026, 12, 10, 23), end: TestDates.date(2026, 12, 11, 0))
        pastStartEvent.alert = .atTime

        var data = TestFactory.baseData()
        data.events = [lateEvent, pastStartEvent]
        let plans = NotificationPlanner.plan(data: data, now: now, calendar: TestDates.calendar)
        let eventPlans = plans.filter { $0.threadIdentifier == "\(NotificationPlanner.identifierPrefix)events" }

        XCTAssertEqual(eventPlans.count, 1)
        let plan = try XCTUnwrap(eventPlans.first)
        XCTAssertEqual(plan.title, "야식")
        XCTAssertEqual(plan.fireDate, start)
        XCTAssertEqual(plan.body, "오늘 오후 11:55")
        XCTAssertEqual(plan.url, HandalDeepLink.day(today).urlString)

        // 한 시간짜리라 자정을 넘겨 내일 00:55 에 끝난다: 오늘과 내일 모두에 보인다
        let tomorrow = today.adding(days: 1, calendar: TestDates.calendar)
        XCTAssertEqual(DayKey(date: lateEvent.end, calendar: TestDates.calendar), tomorrow)
        let todayIDs = EventExpander.occurrences(events: [lateEvent], on: today, calendar: TestDates.calendar).map { $0.eventID }
        let tomorrowIDs = EventExpander.occurrences(events: [lateEvent], on: tomorrow, calendar: TestDates.calendar).map { $0.eventID }
        XCTAssertEqual(todayIDs, [lateEvent.id])
        XCTAssertEqual(tomorrowIDs, [lateEvent.id])
    }
}
