import XCTest
@testable import Handal

/// 화면 캡처 모드 (Debug 빌드 전용) 테스트
/// - 캡처용 저장소는 예시 데이터를 쓰고 디스크에 쓰지 않는다
/// - 장면마다 보여 줄 탭·시트가 정해져 있다
@MainActor
final class ScreenshotModeTests: XCTestCase {
    private var now: Date { TestDates.date(2026, 12, 4, 15, 30) }

    func testScreenshotStoreUsesSampleDataWithoutTouchingDisk() {
        let store = AppStore.screenshot(now: now, showsOnboarding: false)
        XCTAssertTrue(store.isPreview)
        XCTAssertFalse(store.isLocked)
        XCTAssertFalse(store.settings.appLockEnabled)
        XCTAssertTrue(store.settings.hasCompletedOnboarding)
        XCTAssertFalse(store.data.transactions.isEmpty)
        XCTAssertFalse(store.sharesDataWithWidgets)
        // 밝은·어두운 사진을 둘 다 찍으려면 시뮬레이터 설정을 따라야 한다. 긴 제목 사진은 앱 설정(밝게)이 먼저다
        XCTAssertEqual(store.settings.appearance, .system)
        XCTAssertEqual(AppStore.screenshot(now: now, showsOnboarding: false, longTitles: true).settings.appearance, .light)
    }

    func testOnboardingSceneShowsFirstRunGuide() {
        let store = AppStore.screenshot(now: now, showsOnboarding: true)
        XCTAssertFalse(store.settings.hasCompletedOnboarding)
    }

    func testScenesPickTabsAndSheets() {
        let store = AppStore.screenshot(now: now, showsOnboarding: false)
        XCTAssertEqual(ScreenshotMode.Scene.ledger.tab, .ledger)
        XCTAssertEqual(ScreenshotMode.Scene.budget.tab, .manage)
        XCTAssertEqual(ScreenshotMode.Scene.lockGuide.tab, .manage)
        XCTAssertEqual(ScreenshotMode.Scene.calendar.tab, .calendar)
        XCTAssertEqual(ScreenshotMode.Scene.day.sheet(store: store), .day(TestDates.day(2026, 12, 4)))
        XCTAssertEqual(ScreenshotMode.Scene.search.sheet(store: store), .search)
        XCTAssertNil(ScreenshotMode.Scene.manage.sheet(store: store))
        XCTAssertNotNil(ScreenshotMode.Scene.expenseEdit.sheet(store: store))
        XCTAssertNotNil(ScreenshotMode.Scene.card.sheet(store: store))
        XCTAssertNotNil(ScreenshotMode.Scene.emptyDay.sheet(store: store))
        XCTAssertEqual(ScreenshotMode.Scene.subscriptions.sheet(store: store), .subscriptions(month: TestDates.month(2026, 12)))
        // 새 창들은 월초(12/4)에도 지출을 이어 둔 일정을 찾아 연다
        let trip = ScreenshotMode.linkedEvent(in: store)
        XCTAssertNotNil(trip)
        if let trip {
            XCTAssertEqual(ScreenshotMode.Scene.eventDetail.sheet(store: store), .eventDetail(id: trip.id, start: trip.start))
            XCTAssertEqual(ScreenshotMode.Scene.linkExpenses.sheet(store: store), .linkExpenses(eventID: trip.id, start: trip.start))
            XCTAssertNotNil(store.occurrence(eventID: trip.id, start: trip.start))
        }
        XCTAssertNotNil(ScreenshotMode.Scene.linkEvent.sheet(store: store))
        XCTAssertNil(ScreenshotMode.Scene.calendarDay.sheet(store: store))
        // 한 건만 적은 날에는 합계를 적지 않는다
        let single = ScreenshotMode.singleEntryDay(in: store)
        XCTAssertNotNil(single)
        if let single {
            XCTAssertNil(LedgerDayTotal(of: store.entries(on: single), includesPending: true))
        }
        XCTAssertEqual(ScreenshotMode.Scene.eventDetail.tab, .calendar)
        XCTAssertEqual(ScreenshotMode.Scene.linkEvent.tab, .ledger)
        // 가계부의 세 화면과 달력의 세 보기 방식을 하나씩 찍는다
        XCTAssertEqual(ScreenshotMode.Scene.ledger.ledgerPage, .summary)
        XCTAssertEqual(ScreenshotMode.Scene.ledgerHistory.ledgerPage, .history)
        XCTAssertEqual(ScreenshotMode.Scene.ledgerAnalysis.ledgerPage, .analysis)
        XCTAssertEqual(ScreenshotMode.Scene.calendar.calendarStyle, .detail)
        XCTAssertEqual(ScreenshotMode.Scene.calendarStack.calendarStyle, .stack)
        XCTAssertEqual(ScreenshotMode.Scene.calendarList.calendarStyle, .list)
        // 캡처 작업(screenshots.yml)이 쓰는 이름
        let names = ["onboarding", "calendar", "day", "ledger", "manage", "budget", "payments",
                     "recurring", "categories", "lockGuide", "search", "expense", "event", "expenseEdit", "leave", "recurringAdd",
                     "expenseNext", "card", "saved", "cardStyle", "emptyDay", "quick", "quickTyping", "subscriptions", "overBudget",
                     "ledgerHistory", "ledgerAnalysis", "ledgerPast", "calendarStack", "calendarList",
                     "calendarNames", "calendarWeek", "calendarMixed", "calendarDay", "calendarSingle",
                     "calendarOneLinked", "dayOneLinked", "eventDetail", "eventDetailSingle",
                     "linkExpenses", "linkEvent"]
        XCTAssertEqual(ScreenshotMode.Scene.allCases.map(\.rawValue), names)
        // 캡처 작업이 찍기 전에 기다리는 신호 파일 이름
        XCTAssertEqual(ScreenshotMode.readyFileName, "handal-screenshot-ready")
    }

    func testOneLinkedScenesKeepOneExpenseThatIsListedThatDay() throws {
        let store = AppStore.screenshot(now: now, showsOnboarding: false)
        ScreenshotMode.keepOneLinkedExpense(in: store)
        let trip = try XCTUnwrap(ScreenshotMode.linkedEvent(in: store))
        let occurrence = try XCTUnwrap(store.occurrence(eventID: trip.id, start: trip.start))
        let spending = store.spending(for: occurrence)
        XCTAssertEqual(spending.count, 1)
        XCTAssertTrue(spending.repeatsOnlyAmount(in: store.entries(on: trip.firstDay)))
        XCTAssertNil(store.toast)
        XCTAssertEqual(ScreenshotMode.Scene.dayOneLinked.sheet(store: store), .day(trip.firstDay))
        XCTAssertEqual(ScreenshotMode.Scene.eventDetailSingle.sheet(store: store), .eventDetail(id: trip.id, start: trip.start))
        XCTAssertNil(ScreenshotMode.Scene.calendarOneLinked.sheet(store: store))
    }

    func testLongTitlesVariantAddsLongTextsWithoutFutureRecords() {
        let store = AppStore.screenshot(now: now, showsOnboarding: false, longTitles: true)
        let today = TestDates.day(2026, 12, 4)
        let todayTitles = store.data.events.filter { $0.firstDay == today }.map(\.title)
        XCTAssertTrue(todayTitles.contains { $0.count >= 20 })
        XCTAssertTrue(store.data.transactions.contains { $0.title.count >= 20 })
        XCTAssertFalse(store.data.transactions.contains { $0.date > now })
        let netflix = store.data.recurringRules.first { $0.title.hasPrefix("넷플릭스") }
        XCTAssertEqual(netflix?.title, "넷플릭스 프리미엄 (가족 넷이 나눠 내는 요금)")
        if let ruleID = netflix?.id {
            XCTAssertTrue(store.data.transactions.filter { $0.recurringRuleID == ruleID }.allSatisfy { $0.title == netflix?.title })
        }
        XCTAssertTrue(store.data.paymentMethods.contains { $0.name.hasPrefix("KB국민") })
    }

    func testTestRunIsNotInScreenshotMode() {
        // 테스트는 실행 인자 없이 돌기 때문에 캡처 모드가 꺼져 있어야 한다
        XCTAssertNil(ScreenshotMode.scene)
        XCTAssertEqual(ScreenshotMode.page, 0)
        XCTAssertFalse(ScreenshotMode.longTitles)
    }
}
