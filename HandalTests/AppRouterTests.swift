import XCTest
@testable import Handal

@MainActor
final class AppRouterTests: XCTestCase {
    /// 기준 시각: 2026-12-04 (금) 15:30
    private var now: Date { TestDates.date(2026, 12, 4, 15, 30) }

    private func makeRouter() -> AppRouter {
        AppRouter(now: now)
    }

    private func url(_ string: String) throws -> URL {
        try XCTUnwrap(URL(string: string))
    }

    // MARK: - 시작 상태

    func testInitialState() {
        let router = makeRouter()
        XCTAssertEqual(router.tab, .calendar)
        XCTAssertEqual(router.month, TestDates.month(2026, 12))
        XCTAssertEqual(router.selectedDay, TestDates.day(2026, 12, 4))
        XCTAssertEqual(router.ledgerPage, .summary)
        XCTAssertNil(router.sheet)
        XCTAssertTrue(router.isShowingCurrentMonth(now: now))
    }

    // MARK: - + 버튼 날짜 규칙

    func testQuickAddOnTodayUsesNow() {
        let router = makeRouter()
        router.quickAdd(.expense, now: now)
        XCTAssertEqual(router.sheet, .transaction(.create(kind: .expense, date: now)))
    }

    func testQuickAddOnSelectedDayKeepsCurrentTime() {
        let router = makeRouter()
        router.selectedDay = TestDates.day(2026, 12, 10)
        router.quickAdd(.income, now: now)
        XCTAssertEqual(router.sheet, .transaction(.create(kind: .income, date: TestDates.date(2026, 12, 10, 15, 30))))

        router.quickAdd(.quick, now: now)
        XCTAssertEqual(router.sheet, .quickEntry(date: TestDates.date(2026, 12, 10, 15, 30)))

        router.quickAdd(.event, now: now)
        XCTAssertEqual(router.sheet, .event(.create(date: TestDates.date(2026, 12, 10, 15, 30))))
    }

    func testQuickAddDayRules() {
        let router = makeRouter()

        // 캘린더: 보고 있는 달에 선택한 날이 없으면 그 달 1일
        router.month = TestDates.month(2027, 1)
        XCTAssertEqual(router.quickAddDay(now: now), TestDates.day(2027, 1, 1))

        // 캘린더: 이번 달을 보고 있지만 선택한 날이 다른 달이면 오늘
        router.month = TestDates.month(2026, 12)
        router.selectedDay = TestDates.day(2026, 11, 20)
        XCTAssertEqual(router.quickAddDay(now: now), TestDates.day(2026, 12, 4))

        // 가계부: 이번 달이면 오늘, 다른 달이면 1일
        router.tab = .ledger
        router.selectedDay = TestDates.day(2026, 12, 20)
        XCTAssertEqual(router.quickAddDay(now: now), TestDates.day(2026, 12, 4))
        router.month = TestDates.month(2026, 11)
        XCTAssertEqual(router.quickAddDay(now: now), TestDates.day(2026, 11, 1))

        // 관리: 항상 오늘
        router.tab = .manage
        XCTAssertEqual(router.quickAddDay(now: now), TestDates.day(2026, 12, 4))
    }

    // MARK: - 이동

    func testShowDayFromManageTab() {
        let router = makeRouter()
        router.tab = .manage
        router.showDay(TestDates.day(2027, 1, 15))
        XCTAssertEqual(router.tab, .calendar)
        XCTAssertEqual(router.month, TestDates.month(2027, 1))
        XCTAssertEqual(router.selectedDay, TestDates.day(2027, 1, 15))
        XCTAssertEqual(router.sheet, .day(TestDates.day(2027, 1, 15)))

        router.dismissSheet()
        XCTAssertNil(router.sheet)
    }

    func testGoToMonthAdjustsSelectedDay() {
        let router = makeRouter()
        router.goTo(month: TestDates.month(2027, 2), now: now)
        XCTAssertEqual(router.month, TestDates.month(2027, 2))
        XCTAssertEqual(router.selectedDay, TestDates.day(2027, 2, 1))
        XCTAssertFalse(router.isShowingCurrentMonth(now: now))

        router.goTo(month: TestDates.month(2026, 12), now: now)
        XCTAssertEqual(router.selectedDay, TestDates.day(2026, 12, 4))

        // 선택한 날이 이미 그 달이면 그대로
        router.selectedDay = TestDates.day(2026, 12, 20)
        router.goTo(month: TestDates.month(2026, 12), now: now)
        XCTAssertEqual(router.selectedDay, TestDates.day(2026, 12, 20))

        router.goTo(month: TestDates.month(2026, 6), now: now)
        router.goToToday(now: now)
        XCTAssertEqual(router.month, TestDates.month(2026, 12))
        XCTAssertEqual(router.selectedDay, TestDates.day(2026, 12, 4))
    }

    /// 요약·내역·분석을 오가도 달은 그대로이고, 달을 바꿔도 보던 화면이 남는다
    func testLedgerPagesAndMonthsChangeSeparately() {
        XCTAssertEqual(LedgerPage.allCases.map(\.title), ["요약", "내역", "분석"])
        // 밑줄의 자리와 넘기는 순서가 번호를 따른다
        XCTAssertEqual(LedgerPage.allCases.map(\.rawValue), [0, 1, 2])
        let router = makeRouter()
        router.showLedgerPage(.analysis)
        XCTAssertEqual(router.ledgerPage, .analysis)
        router.showLedgerPage(.history)
        XCTAssertEqual(router.ledgerPage, .history)
        XCTAssertEqual(router.month, TestDates.month(2026, 12))

        router.goTo(month: TestDates.month(2026, 11), now: now)
        XCTAssertEqual(router.ledgerPage, .history)
    }

    /// 화면마다 내려 본 자리를 따로 기억하고, 달이 바뀌면 모두 맨 위부터 시작한다
    func testLedgerScrollMemoryStartsOverWithTheMonth() {
        let december = TestDates.month(2026, 12)
        let november = TestDates.month(2026, 11)
        let memory = LedgerScrollMemory(month: december)
        memory.keep(0.4, of: .history, in: december)
        XCTAssertEqual(memory.share(of: .history, in: december), 0.4)
        XCTAssertEqual(memory.share(of: .analysis, in: december), 0)

        memory.startOver(in: november)
        // 사라지고 있는 12월 화면이 늦게 보낸 자리는 받지 않는다
        memory.keep(0.7, of: .history, in: december)
        XCTAssertEqual(memory.share(of: .history, in: november), 0)
        memory.startOver(in: december)
        XCTAssertEqual(memory.share(of: .history, in: december), 0)
    }

    // MARK: - 편집 시트

    func testEditorSheetForLedgerEntries() throws {
        let record = TestFactory.expense(8_000, on: TestDates.date(2026, 12, 3), title: "점심")
        let rule = TestFactory.rule(title: "넷플릭스", amount: 17_000, day: 20, start: TestDates.month(2026, 12))
        let ledger = LedgerCalculator.ledger(
            for: TestDates.month(2026, 12),
            transactions: [record],
            rules: [rule],
            today: now
        )

        let manual = try XCTUnwrap(ledger.entries.first(where: { $0.transactionID == record.id }))
        XCTAssertEqual(AppRouter.editorSheet(for: manual), .transaction(.edit(id: record.id)))

        let virtual = try XCTUnwrap(ledger.entries.first(where: { $0.isVirtual }))
        XCTAssertEqual(AppRouter.editorSheet(for: virtual), .recurring(.edit(id: rule.id)))

        let router = makeRouter()
        router.present(entry: virtual)
        XCTAssertEqual(router.sheet, .recurring(.edit(id: rule.id)))
    }

    func testEditorSheetForOccurrences() {
        let single = TestFactory.event("치과", start: TestDates.date(2026, 12, 12, 10), end: TestDates.date(2026, 12, 12, 11))
        let singleOccurrence = EventExpander.baseOccurrence(of: single)
        XCTAssertEqual(AppRouter.editorSheet(for: singleOccurrence), .event(.edit(id: single.id, occurrenceStart: nil)))

        let weekly = TestFactory.event("스터디", start: TestDates.date(2026, 12, 1, 20), end: TestDates.date(2026, 12, 1, 22), repeatRule: .weekly)
        let start = TestDates.date(2026, 12, 15, 20)
        let occurrence = EventExpander.occurrence(of: weekly, startingAt: start)
        XCTAssertNotNil(occurrence)
        if let occurrence {
            XCTAssertEqual(AppRouter.editorSheet(for: occurrence), .event(.edit(id: weekly.id, occurrenceStart: start)))
        }
    }

    /// 일정을 누르면 먼저 일정 창이 열린다. 반복 일정은 누른 회차의 시작 시각을 넘긴다
    func testDetailSheetForOccurrences() throws {
        let weekly = TestFactory.event("스터디", start: TestDates.date(2026, 12, 1, 20), end: TestDates.date(2026, 12, 1, 22), repeatRule: .weekly)
        let start = TestDates.date(2026, 12, 15, 20)
        let occurrence = try XCTUnwrap(EventExpander.occurrence(of: weekly, startingAt: start))
        XCTAssertEqual(AppRouter.detailSheet(for: occurrence), .eventDetail(id: weekly.id, start: start))

        let router = makeRouter()
        router.present(occurrence: occurrence)
        XCTAssertEqual(router.sheet, .eventDetail(id: weekly.id, start: start))
    }

    /// 창마다 이름이 달라야 창에서 창으로 바로 바뀐다
    func testNewSheetsHaveTheirOwnNames() {
        let id = UUID()
        let start = TestDates.date(2026, 12, 15, 20)
        let sheets: [AppSheet] = [
            .eventDetail(id: id, start: start),
            .eventDetail(id: id, start: start.addingTimeInterval(7 * 86_400)),
            .linkExpenses(eventID: id, start: start),
            .linkEvent(transactionID: id),
            .event(.edit(id: id, occurrenceStart: start)),
            .transaction(.edit(id: id)),
        ]
        XCTAssertEqual(Set(sheets.map(\.id)).count, sheets.count)
    }

    // MARK: - 딥링크

    /// 위젯에서 가계부를 열면 늘 요약부터 보인다
    func testLedgerLinkStartsFromSummary() throws {
        let router = makeRouter()
        router.showLedgerPage(.analysis)
        XCTAssertTrue(router.handle(url: try url("handal://calendar"), now: now))
        XCTAssertEqual(router.ledgerPage, .analysis)
        XCTAssertTrue(router.handle(url: try url("handal://ledger"), now: now))
        XCTAssertEqual(router.ledgerPage, .summary)
        router.showLedgerPage(.history)
        XCTAssertTrue(router.handle(url: try url("handal://ledger/2026-10"), now: now))
        XCTAssertEqual(router.ledgerPage, .summary)
    }

    func testHandleAddLinks() throws {
        let router = makeRouter()
        XCTAssertTrue(router.handle(url: try url("handal://add/expense"), now: now))
        XCTAssertEqual(router.sheet, .transaction(.create(kind: .expense, date: now)))

        XCTAssertTrue(router.handle(url: try url("handal://add/income"), now: now))
        XCTAssertEqual(router.sheet, .transaction(.create(kind: .income, date: now)))

        XCTAssertTrue(router.handle(url: try url("handal://add/event"), now: now))
        XCTAssertEqual(router.sheet, .event(.create(date: now)))

        XCTAssertFalse(router.isShowingQuickEntry)
        XCTAssertTrue(router.handle(url: try url("handal://add/quick"), now: now))
        XCTAssertEqual(router.sheet, .quickEntry(date: now))
        XCTAssertTrue(router.isShowingQuickEntry)
    }

    /// 잠금 화면에서 다시 눌러도 오늘 열어 둔 빠른 입력 창은 그대로, 다른 날 것이면 오늘로 바꾼다
    func testQuickEntryLinkKeepsTodaysSheet() {
        let router = makeRouter()
        let earlier = now.addingTimeInterval(-60)
        router.present(.quickEntry(date: earlier))
        router.handle(.quickEntry, now: now)
        XCTAssertEqual(router.sheet, .quickEntry(date: earlier))

        let yesterday = now.addingTimeInterval(-86_400)
        router.present(.quickEntry(date: yesterday))
        router.handle(.quickEntry, now: now)
        XCTAssertEqual(router.sheet, .quickEntry(date: now))
    }

    /// 버튼이 남긴 쪽지는 한 번 꺼내면 비고, 다시 누르면 또 남는다
    func testOpenRequestIsTakenOnce() {
        let request = OpenRequest()
        XCTAssertNil(request.take())
        request.open(.quickEntry)
        XCTAssertEqual(request.take(), .quickEntry)
        XCTAssertNil(request.link)
        request.open(.quickEntry)
        XCTAssertEqual(request.take(), .quickEntry)
    }

    func testHandleDayLink() throws {
        let router = makeRouter()
        router.tab = .ledger
        XCTAssertTrue(router.handle(url: try url("handal://day/2027-01-15"), now: now))
        XCTAssertEqual(router.tab, .calendar)
        XCTAssertEqual(router.month, TestDates.month(2027, 1))
        XCTAssertEqual(router.selectedDay, TestDates.day(2027, 1, 15))
        XCTAssertEqual(router.sheet, .day(TestDates.day(2027, 1, 15)))
    }

    func testHandleLedgerAndCalendarLinks() throws {
        let router = makeRouter()
        router.present(.search)

        XCTAssertTrue(router.handle(url: try url("handal://ledger/2026-10"), now: now))
        XCTAssertEqual(router.tab, .ledger)
        XCTAssertEqual(router.month, TestDates.month(2026, 10))
        XCTAssertEqual(router.selectedDay, TestDates.day(2026, 10, 1))
        XCTAssertNil(router.sheet)

        XCTAssertTrue(router.handle(url: try url("handal://ledger"), now: now))
        XCTAssertEqual(router.month, TestDates.month(2026, 12))
        XCTAssertEqual(router.selectedDay, TestDates.day(2026, 12, 4))

        XCTAssertTrue(router.handle(url: try url("handal://calendar"), now: now))
        XCTAssertEqual(router.tab, .calendar)

        XCTAssertTrue(router.handle(url: try url("handal://search"), now: now))
        XCTAssertEqual(router.sheet, .search)
    }

    func testUnknownLinksAreIgnored() throws {
        let router = makeRouter()
        let invalid = [
            "https://example.com/add/expense",
            "handal://unknown",
            "handal://add/coffee",
            "handal://add",
            "handal://day/2026-13-01",
            "handal://day/2026-02-31",
            "handal://day/2026-02-29",
            "handal://day",
            "handal://ledger/abc",
        ]
        for string in invalid {
            XCTAssertFalse(router.handle(url: try url(string), now: now), string)
        }
        XCTAssertNil(router.sheet)
        XCTAssertEqual(router.tab, .calendar)
    }

    func testDeepLinkRoundTrip() throws {
        let links: [HandalDeepLink] = [
            .addExpense,
            .addIncome,
            .addEvent,
            .quickEntry,
            .day(TestDates.day(2026, 12, 4)),
            .calendar,
            .ledger(nil),
            .ledger(TestDates.month(2027, 1)),
            .search,
        ]
        for link in links {
            XCTAssertEqual(HandalDeepLink(url: link.url), link, link.urlString)
        }
        XCTAssertEqual(HandalDeepLink.day(TestDates.day(2026, 12, 4)).urlString, "handal://day/2026-12-04")
        XCTAssertEqual(HandalDeepLink.ledger(TestDates.month(2027, 1)).urlString, "handal://ledger/2027-01")
        XCTAssertEqual(HandalDeepLink.addExpense.url.scheme, HandalDeepLink.scheme)
        // 윤년의 2월 29일은 올바른 날짜
        XCTAssertEqual(HandalDeepLink(url: try url("handal://day/2028-02-29")), .day(TestDates.day(2028, 2, 29)))
    }

    func testDeepLinkIsCaseInsensitive() throws {
        XCTAssertEqual(HandalDeepLink(url: try url("HANDAL://Add/Expense")), .addExpense)
    }
}
