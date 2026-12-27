import XCTest
@testable import Handal

/// 관리 > 알림 스위치 테스트
/// - 알림 받기(전체)를 끄면 아무 알림도 예약하지 않고 예산 알림도 띄우지 않는다
/// - 일정 알림만 끄면 일정 알림만 빠지고 반복 결제 알림은 그대로
/// - 예전 파일(새 스위치 값이 없는 설정)은 켜진 상태로 읽는다
@MainActor
final class NotificationSettingsTests: XCTestCase {
    private var december: MonthKey { TestDates.month(2026, 12) }
    private var now: Date { TestDates.date(2026, 12, 10, 12) }

    private var eventThread: String { "\(NotificationPlanner.identifierPrefix)events" }
    private var recurringThread: String { "\(NotificationPlanner.identifierPrefix)recurring" }

    /// 12일 오후 3시 회의(10분 전 알림) + 매달 20일 넷플릭스(전날 알림)
    private func makeAlertData() -> AppData {
        var data = TestFactory.baseData()
        var meeting = TestFactory.event("회의", start: TestDates.date(2026, 12, 12, 15), end: TestDates.date(2026, 12, 12, 16))
        meeting.alert = .minutes10
        var rule = TestFactory.rule(day: 20, start: december)
        rule.remindDayBefore = true
        data.events = [meeting]
        data.recurringRules = [rule]
        data.settings.recurringRemindersEnabled = true
        return data
    }

    private func plans(_ data: AppData, thread: String) -> [PlannedNotification] {
        NotificationPlanner.plan(data: data, now: now, calendar: TestDates.calendar)
            .filter { $0.threadIdentifier == thread }
    }

    // MARK: - 예약

    func testEverythingOnPlansEventAndRecurringAlerts() {
        let data = makeAlertData()
        XCTAssertTrue(data.settings.notificationsEnabled)
        XCTAssertTrue(data.settings.eventAlertsEnabled)
        XCTAssertEqual(plans(data, thread: eventThread).count, 1)
        XCTAssertFalse(plans(data, thread: recurringThread).isEmpty)
    }

    /// 이미 걸려 있는 알림은 그대로 두고, 바뀐 것만 지우거나 새로 건다
    func testOnlyChangedNotificationsAreScheduledAgain() {
        var data = makeAlertData()
        let before = NotificationPlanner.plan(data: data, now: now, calendar: TestDates.calendar)
        XCTAssertGreaterThan(before.count, 1)

        let same = NotificationPlanner.changes(pending: before, plans: before)
        XCTAssertTrue(same.removed.isEmpty)
        XCTAssertTrue(same.added.isEmpty)

        // 이름을 바꾸면 그 일정의 알림만 새로 건다 (같은 이름표라 지우지 않아도 바뀐다)
        data.events[0].title = "점심 회의"
        let renamed = NotificationPlanner.plan(data: data, now: now, calendar: TestDates.calendar)
        let change = NotificationPlanner.changes(pending: before, plans: renamed)
        XCTAssertTrue(change.removed.isEmpty)
        XCTAssertEqual(change.added.map(\.title), ["점심 회의"])

        // 일정을 지우면 그 알림만 지운다
        data.events = []
        let removed = NotificationPlanner.plan(data: data, now: now, calendar: TestDates.calendar)
        let removal = NotificationPlanner.changes(pending: before, plans: removed)
        XCTAssertEqual(removal.removed, before.filter { $0.threadIdentifier == eventThread }.map(\.identifier))
        XCTAssertTrue(removal.added.isEmpty)

        XCTAssertEqual(NotificationPlanner.changes(pending: [], plans: before).added, before)
        XCTAssertEqual(NotificationPlanner.changes(pending: before, plans: []).removed, before.map(\.identifier))
    }

    func testMasterSwitchOffPlansNothing() {
        var data = makeAlertData()
        data.settings.notificationsEnabled = false
        XCTAssertTrue(NotificationPlanner.plan(data: data, now: now, calendar: TestDates.calendar).isEmpty)
        // 각 알림 설정은 그대로 남아 있어 다시 켜면 돌아온다
        XCTAssertTrue(data.settings.eventAlertsEnabled)
        XCTAssertTrue(data.settings.recurringRemindersEnabled)
        XCTAssertEqual(data.events.first?.alert, .minutes10)

        data.settings.notificationsEnabled = true
        XCTAssertEqual(plans(data, thread: eventThread).count, 1)
        XCTAssertFalse(plans(data, thread: recurringThread).isEmpty)
    }

    func testEventAlertsOffKeepsRecurringReminders() {
        var data = makeAlertData()
        data.settings.eventAlertsEnabled = false
        XCTAssertTrue(plans(data, thread: eventThread).isEmpty)
        XCTAssertFalse(plans(data, thread: recurringThread).isEmpty)
    }

    func testRecurringRemindersOffKeepsEventAlerts() {
        var data = makeAlertData()
        data.settings.recurringRemindersEnabled = false
        XCTAssertEqual(plans(data, thread: eventThread).count, 1)
        XCTAssertTrue(plans(data, thread: recurringThread).isEmpty)
    }

    // MARK: - 예산 알림

    func testBudgetAlertIsSilentWhileMasterSwitchIsOff() throws {
        let directory = TestFactory.makeTemporaryDirectory()
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directory)
        }
        let store = AppStore(fileStore: DataFileStore(directory: directory), now: now, sideEffectsEnabled: false)
        store.setDefaultBudget(100_000)
        store.updateSettings { $0.notificationsEnabled = false }

        // 예산의 90%를 써도 알림 단계를 기록하지 않는다
        store.save(TestFactory.expense(90_000, on: TestDates.date(2026, 12, 3), title: "장보기"))
        XCTAssertNil(store.settings.budgetAlertMarks[december.description])
        XCTAssertNotEqual(store.toast?.message, "이번 달 예산의 80%를 썼어요")

        // 다시 켜면 다음 저장 때 알려 준다
        store.updateSettings { $0.notificationsEnabled = true }
        store.save(TestFactory.expense(1_000, on: TestDates.date(2026, 12, 4), title: "커피"))
        XCTAssertEqual(store.settings.budgetAlertMarks[december.description], 80)
        XCTAssertEqual(store.toast?.message, "이번 달 예산의 80%를 썼어요")
    }

    // MARK: - 저장 형식

    func testOldSettingsWithoutSwitchesDecodeAsOn() throws {
        let json = """
        { "settings": { "budgetAlertsEnabled": false } }
        """
        let decoded = try DataFileStore.decode(Data(json.utf8))
        XCTAssertTrue(decoded.settings.notificationsEnabled)
        XCTAssertTrue(decoded.settings.eventAlertsEnabled)
        XCTAssertFalse(decoded.settings.budgetAlertsEnabled)
    }

    func testSwitchesRoundTrip() throws {
        var data = TestFactory.baseData()
        data.settings.notificationsEnabled = false
        data.settings.eventAlertsEnabled = false
        let decoded = try DataFileStore.decode(try DataFileStore.encode(data))
        XCTAssertFalse(decoded.settings.notificationsEnabled)
        XCTAssertFalse(decoded.settings.eventAlertsEnabled)
        XCTAssertEqual(decoded.settings, data.settings)
    }
}
