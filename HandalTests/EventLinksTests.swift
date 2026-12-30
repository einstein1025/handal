import XCTest
@testable import Handal

/// 일정에 쓴 돈: 지출과 일정 잇기, 일정을 고치거나 지울 때 따라가기 (사용자가 준 시안 v4.3, 2026-12-29)
@MainActor
final class EventLinksTests: XCTestCase {
    private var december: MonthKey { TestDates.month(2026, 12) }
    /// 기준 시각: 2026-12-28 12:00
    private var now: Date { TestDates.date(2026, 12, 28, 12) }

    private func makeDirectory() -> URL {
        let directory = TestFactory.makeTemporaryDirectory()
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directory)
        }
        return directory
    }

    private func makeStore(in directory: URL? = nil) -> AppStore {
        AppStore(fileStore: DataFileStore(directory: directory ?? makeDirectory()), now: now, sideEffectsEnabled: false)
    }

    /// 매주 화요일 20시 (12/1 부터)
    private func weeklyStudy() -> CalendarEvent {
        TestFactory.event(
            "스터디",
            start: TestDates.date(2026, 12, 1, 20),
            end: TestDates.date(2026, 12, 1, 22),
            repeatRule: .weekly
        )
    }

    private func trip() -> CalendarEvent {
        TestFactory.event("강릉 여행", start: TestDates.date(2026, 12, 26, 0), end: TestDates.date(2026, 12, 27, 0), allDay: true)
    }

    /// 12월 day 일에 시작하는 회차
    private func occurrence(on day: Int, in store: AppStore) throws -> EventOccurrence {
        try XCTUnwrap(store.occurrences(on: TestDates.day(2026, 12, day)).first)
    }

    @discardableResult
    private func addExpense(_ amount: Won, on day: Int, linkedTo occurrence: EventOccurrence? = nil, in store: AppStore) -> UUID {
        var record = TestFactory.expense(amount, on: TestDates.date(2026, 12, day, 13), title: "지출 \(amount)")
        if let occurrence {
            record.eventLink = EventLinks.link(to: occurrence)
        }
        store.save(record)
        return record.id
    }

    private func linkDay(_ id: UUID, in store: AppStore) -> DayKey? {
        store.transaction(id)?.eventLink?.day
    }

    // MARK: - 잇기와 풀기

    /// 시안의 검수 기준: 네 건 161,000원에서 18,400원을 빼면 세 건 142,600원, 이번 달 지출은 그대로, 앱을 다시 켜도 그대로
    func testLinkedTotalsKeepTheMonthTotalAndSurviveReopening() {
        let directory = makeDirectory()
        let store = makeStore(in: directory)
        let event = trip()
        store.save(event)
        let amounts: [Won] = [27_600, 18_400, 54_000, 61_000]
        let ids: [UUID] = amounts.map { addExpense($0, on: 26, in: store) }
        addExpense(7_900, on: 27, in: store)
        let target = EventExpander.baseOccurrence(of: event)
        XCTAssertTrue(store.spending(for: target).isEmpty)

        store.setLinkedTransactions(Set(ids), for: target)
        XCTAssertEqual(store.spending(for: target).count, 4)
        XCTAssertEqual(store.spending(for: target).total, 161_000)
        XCTAssertEqual(store.toast?.message, "지출 4건을 연결했어요")
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 168_900)

        let kept: Set<UUID> = Set(ids).subtracting([ids[1]])
        store.setLinkedTransactions(kept, for: target)
        XCTAssertEqual(store.toast?.message, "지출 1건의 연결을 풀었어요")
        XCTAssertEqual(store.spending(for: target).count, 3)
        XCTAssertEqual(store.spending(for: target).total, 142_600)
        XCTAssertEqual(store.transaction(ids[1])?.amount, 18_400)
        XCTAssertNil(store.linkedOccurrence(for: ids[1]))
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 168_900)

        // 같은 것을 다시 이어도 바뀌지 않는다
        let version = store.version
        store.setLinkedTransactions(kept, for: target)
        XCTAssertEqual(store.version, version)

        let reopened = makeStore(in: directory)
        XCTAssertEqual(reopened.spending(for: target).total, 142_600)
        XCTAssertEqual(reopened.spending(for: target).count, 3)
        XCTAssertEqual(reopened.linkedOccurrence(for: ids[0])?.title, "강릉 여행")
        XCTAssertEqual(reopened.ledger(for: december).expenseTotal, 168_900)
    }

    /// 안내에는 이번에 바꾼 건수만 적는다
    func testLinkToastCountsOnlyWhatChanged() {
        let store = makeStore()
        let event = trip()
        store.save(event)
        let target = EventExpander.baseOccurrence(of: event)
        let first = addExpense(1_000, on: 26, in: store)
        let second = addExpense(2_000, on: 26, in: store)
        let third = addExpense(3_000, on: 27, in: store)

        store.setLinkedTransactions([first, second], for: target)
        XCTAssertEqual(store.toast?.message, "지출 2건을 연결했어요")
        store.setLinkedTransactions([first, second, third], for: target)
        XCTAssertEqual(store.toast?.message, "지출 1건을 연결했어요")
        store.setLinkedTransactions([third], for: target)
        XCTAssertEqual(store.toast?.message, "지출 2건의 연결을 풀었어요")
        store.setLinkedTransactions([first], for: target)
        XCTAssertEqual(store.toast?.message, "연결한 지출을 바꿨어요")
        store.setLinkedTransactions([], for: target)
        XCTAssertEqual(store.toast?.message, "지출 1건의 연결을 풀었어요")
        XCTAssertTrue(store.spending(for: target).isEmpty)
    }

    /// 한 지출은 한 일정에만 이어진다. 되돌리면 앞에 이어 둔 일정까지 그대로 돌아온다
    func testMovingToAnotherEventAndUndo() throws {
        let store = makeStore()
        let first = trip()
        let second = TestFactory.event("동기 모임", start: TestDates.date(2026, 12, 20, 19), end: TestDates.date(2026, 12, 20, 22))
        store.save(first)
        store.save(second)
        let firstTarget = EventExpander.baseOccurrence(of: first)
        let secondTarget = EventExpander.baseOccurrence(of: second)
        let linked = addExpense(30_000, on: 20, linkedTo: firstTarget, in: store)
        let plain = addExpense(12_000, on: 20, in: store)

        store.setLinkedTransactions([linked, plain], for: secondTarget)
        XCTAssertTrue(store.spending(for: firstTarget).isEmpty)
        XCTAssertEqual(store.spending(for: secondTarget).total, 42_000)

        store.performUndo(of: try XCTUnwrap(store.toast))
        XCTAssertEqual(store.spending(for: firstTarget).total, 30_000)
        XCTAssertTrue(store.spending(for: secondTarget).isEmpty)
        XCTAssertNil(store.transaction(plain)?.eventLink)
    }

    func testLinkingOneExpense() throws {
        let store = makeStore()
        let event = trip()
        store.save(event)
        let target = EventExpander.baseOccurrence(of: event)
        let id = addExpense(9_000, on: 27, in: store)

        store.link(id, to: target)
        XCTAssertEqual(store.linkedOccurrence(for: id), target)
        XCTAssertEqual(store.toast?.message, "일정에 연결했어요")
        store.link(id, to: nil)
        XCTAssertNil(store.linkedOccurrence(for: id))
        XCTAssertNotNil(store.transaction(id))
        store.performUndo(of: try XCTUnwrap(store.toast))
        XCTAssertEqual(store.linkedOccurrence(for: id), target)
    }

    /// 일정에 쓴 돈은 산 값 전체, 달 합계는 그 달 몫만
    func testInstallmentCountsItsFullPrice() {
        let store = makeStore()
        let event = trip()
        store.save(event)
        let target = EventExpander.baseOccurrence(of: event)
        var record = TestFactory.expense(300_000, on: TestDates.date(2026, 12, 26, 15), installment: Installment(months: 3))
        record.eventLink = EventLinks.link(to: target)
        store.save(record)
        XCTAssertEqual(store.spending(for: target).total, 300_000)
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 100_000)
    }

    func testIncomeIsNeverLinked() throws {
        let store = makeStore()
        let event = trip()
        store.save(event)
        let target = EventExpander.baseOccurrence(of: event)
        let id = addExpense(20_000, on: 26, linkedTo: target, in: store)
        XCTAssertEqual(store.spending(for: target).count, 1)

        // 지출을 수입으로 고치면 연결도 풀린다
        var changed = try XCTUnwrap(store.transaction(id))
        changed.kind = .income
        store.save(changed)
        XCTAssertNil(store.transaction(id)?.eventLink)
        XCTAssertTrue(store.spending(for: target).isEmpty)
        store.link(id, to: target)
        XCTAssertNil(store.transaction(id)?.eventLink)
    }

    func testCandidatesAreExpensesNewestFirst() {
        let old = TestFactory.expense(1_000, on: TestDates.date(2026, 12, 1), title: "옛날")
        let new = TestFactory.expense(2_000, on: TestDates.date(2026, 12, 20), title: "요즘")
        let empty = TestFactory.expense(0, on: TestDates.date(2026, 12, 21))
        let income = TestFactory.income(5_000, on: TestDates.date(2026, 12, 22))
        XCTAssertEqual(EventLinks.candidates(in: [old, income, new, empty]).map(\.title), ["요즘", "옛날"])
    }

    func testSlicesAreLargestFirstAndFillTheTotal() {
        let food = UUID()
        let ride = UUID()
        let spending = EventSpending(records: [
            TestFactory.expense(10_000, on: TestDates.date(2026, 12, 26, 9), category: ride),
            TestFactory.expense(20_000, on: TestDates.date(2026, 12, 26, 12), category: food),
            TestFactory.expense(40_000, on: TestDates.date(2026, 12, 26, 18), category: food),
            TestFactory.expense(10_000, on: TestDates.date(2026, 12, 27, 9)),
        ])
        XCTAssertEqual(spending.records.map(\.amount), [10_000, 40_000, 20_000, 10_000])
        XCTAssertEqual(spending.slices.first?.categoryID, food)
        XCTAssertEqual(spending.slices.first?.amount, 60_000)
        XCTAssertEqual(spending.slices.first?.share ?? 0, 0.75, accuracy: 0.0001)
        XCTAssertEqual(spending.slices.map(\.share).reduce(0, +), 1, accuracy: 0.0001)
        XCTAssertEqual(EventSpending.empty.total, 0)
    }

    /// 한 건뿐이고 그 금액이 같은 날 목록에 보일 때만 일정 쪽 금액을 뺀다
    func testSingleExpenseListedThatDayIsNotWrittenTwice() {
        let store = makeStore()
        let event = trip()
        store.save(event)
        let target = EventExpander.baseOccurrence(of: event)
        let day = TestDates.day(2026, 12, 26)
        XCTAssertFalse(store.spending(for: target).repeatsOnlyAmount(in: store.entries(on: day)))

        addExpense(7_900, on: 26, linkedTo: target, in: store)
        XCTAssertTrue(store.spending(for: target).repeatsOnlyAmount(in: store.entries(on: day)))
        // 다른 날의 목록에는 없는 금액이라 적어 둔다
        XCTAssertFalse(store.spending(for: target).repeatsOnlyAmount(in: store.entries(on: TestDates.day(2026, 12, 27))))

        addExpense(6_000, on: 26, linkedTo: target, in: store)
        XCTAssertFalse(store.spending(for: target).repeatsOnlyAmount(in: store.entries(on: day)))
    }

    // MARK: - 반복 일정

    func testRepeatingOccurrencesAreCountedSeparately() throws {
        let store = makeStore()
        store.save(weeklyStudy())
        let second = try occurrence(on: 8, in: store)
        let id = addExpense(6_000, on: 8, linkedTo: second, in: store)

        XCTAssertEqual(linkDay(id, in: store), TestDates.day(2026, 12, 8))
        XCTAssertEqual(store.spending(for: second).total, 6_000)
        XCTAssertTrue(store.spending(for: try occurrence(on: 15, in: store)).isEmpty)
        XCTAssertEqual(store.linkedOccurrence(for: id), second)

        // 다른 회차에서 비워도 이 회차의 연결은 그대로
        store.setLinkedTransactions([], for: try occurrence(on: 15, in: store))
        XCTAssertEqual(store.spending(for: second).count, 1)
    }

    func testMovingTheWholeSeriesMovesTheLinks() throws {
        let store = makeStore()
        let event = weeklyStudy()
        store.save(event)
        let id = addExpense(6_000, on: 8, linkedTo: try occurrence(on: 8, in: store), in: store)

        // 12/8 회차를 수요일로 옮기며 "모든 일정"
        var edited = event
        edited.start = TestDates.date(2026, 12, 9, 20)
        edited.end = TestDates.date(2026, 12, 9, 22)
        store.save(edited, scope: .all, occurrenceStart: TestDates.date(2026, 12, 8, 20))
        XCTAssertEqual(linkDay(id, in: store), TestDates.day(2026, 12, 9))
        XCTAssertEqual(store.spending(for: try occurrence(on: 9, in: store)).total, 6_000)
    }

    func testBecomingRepeatingAndBack() throws {
        let store = makeStore()
        var event = TestFactory.event("저녁 모임", start: TestDates.date(2026, 12, 5, 19), end: TestDates.date(2026, 12, 5, 21))
        store.save(event)
        let id = addExpense(25_000, on: 5, linkedTo: EventExpander.baseOccurrence(of: event), in: store)
        XCTAssertNil(linkDay(id, in: store))

        event.repeatRule = .weekly
        store.save(event)
        XCTAssertEqual(linkDay(id, in: store), TestDates.day(2026, 12, 5))
        XCTAssertEqual(store.spending(for: try occurrence(on: 5, in: store)).total, 25_000)
        XCTAssertTrue(store.spending(for: try occurrence(on: 12, in: store)).isEmpty)

        event.repeatRule = .none
        event.start = TestDates.date(2026, 12, 6, 19)
        event.end = TestDates.date(2026, 12, 6, 21)
        store.save(event)
        XCTAssertNil(linkDay(id, in: store))
        XCTAssertEqual(store.spending(for: try occurrence(on: 6, in: store)).total, 25_000)
    }

    func testDetachedOccurrenceTakesItsOwnLink() throws {
        let store = makeStore()
        let event = weeklyStudy()
        store.save(event)
        let stays = addExpense(6_000, on: 8, linkedTo: try occurrence(on: 8, in: store), in: store)
        let moves = addExpense(7_000, on: 15, linkedTo: try occurrence(on: 15, in: store), in: store)

        var edited = event
        edited.title = "특강"
        edited.start = TestDates.date(2026, 12, 16, 19)
        edited.end = TestDates.date(2026, 12, 16, 21)
        store.save(edited, scope: .thisOccurrence, occurrenceStart: TestDates.date(2026, 12, 15, 20))

        XCTAssertEqual(store.linkedOccurrence(for: moves)?.title, "특강")
        XCTAssertEqual(store.spending(for: try occurrence(on: 16, in: store)).total, 7_000)
        XCTAssertEqual(store.linkedOccurrence(for: stays)?.eventID, event.id)
        XCTAssertEqual(store.spending(for: try occurrence(on: 8, in: store)).total, 6_000)
    }

    func testThisAndFollowingSplitsTheLinks() throws {
        let store = makeStore()
        let event = weeklyStudy()
        store.save(event)
        let before = addExpense(1_000, on: 8, linkedTo: try occurrence(on: 8, in: store), in: store)
        let first = addExpense(2_000, on: 15, linkedTo: try occurrence(on: 15, in: store), in: store)
        let later = addExpense(3_000, on: 22, linkedTo: try occurrence(on: 22, in: store), in: store)

        var edited = event
        edited.title = "심화 스터디"
        edited.start = TestDates.date(2026, 12, 16, 20)
        edited.end = TestDates.date(2026, 12, 16, 22)
        store.save(edited, scope: .thisAndFollowing, occurrenceStart: TestDates.date(2026, 12, 15, 20))

        XCTAssertEqual(store.linkedOccurrence(for: before)?.title, "스터디")
        XCTAssertEqual(linkDay(before, in: store), TestDates.day(2026, 12, 8))
        XCTAssertEqual(store.linkedOccurrence(for: first)?.title, "심화 스터디")
        XCTAssertEqual(linkDay(first, in: store), TestDates.day(2026, 12, 16))
        XCTAssertEqual(linkDay(later, in: store), TestDates.day(2026, 12, 23))
    }

    /// 앞쪽 회차를 모두 지운 뒤 "이후 모든 일정"을 고치면 시리즈 전체가 바뀐다. 회차는 옮기지 않았으니 연결도 그 자리다
    func testFollowingAfterEarlierOccurrencesWereRemovedKeepsTheDay() throws {
        let store = makeStore()
        let event = weeklyStudy()
        store.save(event)
        store.deleteEvent(event.id, scope: .thisOccurrence, occurrenceDay: TestDates.day(2026, 12, 1))
        let id = addExpense(4_000, on: 8, linkedTo: try occurrence(on: 8, in: store), in: store)

        var edited = try XCTUnwrap(store.event(event.id))
        edited.title = "심화 스터디"
        edited.start = TestDates.date(2026, 12, 8, 20)
        edited.end = TestDates.date(2026, 12, 8, 22)
        store.save(edited, scope: .thisAndFollowing, occurrenceStart: TestDates.date(2026, 12, 8, 20))

        XCTAssertEqual(store.data.events.count, 1)
        XCTAssertEqual(linkDay(id, in: store), TestDates.day(2026, 12, 8))
        XCTAssertEqual(store.linkedOccurrence(for: id)?.title, "심화 스터디")
    }

    /// 회차가 없어지면 바로 앞 회차로 옮겨, 일정이 있는 한 연결을 잃지 않는다
    func testShortenedSeriesKeepsTheLinkOnItsLastOccurrence() {
        let original = weeklyStudy()
        var updated = original
        updated.repeatEnd = TestDates.date(2026, 12, 16, 0)
        var record = TestFactory.expense(3_000, on: TestDates.date(2026, 12, 22))
        record.eventLink = EventLink(eventID: original.id, day: TestDates.day(2026, 12, 22))
        var other = TestFactory.expense(3_000, on: TestDates.date(2026, 12, 22))
        other.eventLink = EventLink(eventID: UUID())
        var records = [record, other]
        EventLinks.follow(from: original, to: updated, in: &records)
        XCTAssertEqual(records[0].eventLink?.day, TestDates.day(2026, 12, 15))
        XCTAssertEqual(records[1], other)
    }

    // MARK: - 지우기와 되돌리기

    func testDeletingAnEventKeepsTheExpensesAndUndoRestoresTheLinks() throws {
        let store = makeStore()
        let event = trip()
        store.save(event)
        let target = EventExpander.baseOccurrence(of: event)
        let id = addExpense(54_000, on: 26, linkedTo: target, in: store)

        store.deleteEvent(event.id)
        XCTAssertNil(store.event(event.id))
        XCTAssertEqual(store.transaction(id)?.amount, 54_000)
        XCTAssertNil(store.transaction(id)?.eventLink)
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 54_000)

        store.performUndo(of: try XCTUnwrap(store.toast))
        XCTAssertEqual(store.linkedOccurrence(for: id), target)
        XCTAssertEqual(store.spending(for: target).total, 54_000)
    }

    func testDeletingOccurrencesOnlyUnlinksThoseDays() throws {
        let store = makeStore()
        let event = weeklyStudy()
        store.save(event)
        let first = addExpense(1_000, on: 8, linkedTo: try occurrence(on: 8, in: store), in: store)
        let second = addExpense(2_000, on: 15, linkedTo: try occurrence(on: 15, in: store), in: store)
        let third = addExpense(3_000, on: 22, linkedTo: try occurrence(on: 22, in: store), in: store)

        store.deleteEvent(event.id, scope: .thisOccurrence, occurrenceDay: TestDates.day(2026, 12, 8))
        XCTAssertNil(store.transaction(first)?.eventLink)
        XCTAssertNotNil(store.linkedOccurrence(for: second))

        store.deleteEvent(event.id, scope: .thisAndFollowing, occurrenceDay: TestDates.day(2026, 12, 22))
        XCTAssertNil(store.transaction(third)?.eventLink)
        XCTAssertNotNil(store.linkedOccurrence(for: second))

        store.performUndo(of: try XCTUnwrap(store.toast))
        XCTAssertEqual(linkDay(third, in: store), TestDates.day(2026, 12, 22))
        // 앞서 지운 회차까지 되살아나지는 않는다
        XCTAssertNil(store.transaction(first)?.eventLink)

        store.deleteEvent(event.id, scope: .all, occurrenceDay: TestDates.day(2026, 12, 15))
        XCTAssertTrue(store.data.transactions.allSatisfy { $0.eventLink == nil })
        XCTAssertEqual(store.data.transactions.count, 3)
        store.performUndo(of: try XCTUnwrap(store.toast))
        XCTAssertNotNil(store.linkedOccurrence(for: second))
        XCTAssertNotNil(store.linkedOccurrence(for: third))
    }

    /// 일정이 파일에서 사라졌어도 지출은 멀쩡하고, 연결만 없는 것처럼 보인다
    func testLinkToMissingEventIsIgnored() {
        let store = makeStore()
        var record = TestFactory.expense(5_000, on: TestDates.date(2026, 12, 20))
        record.eventLink = EventLink(eventID: UUID())
        store.save(record)
        XCTAssertNil(store.linkedOccurrence(for: record.id))
        XCTAssertEqual(store.ledger(for: december).expenseTotal, 5_000)
    }

    /// 되돌린 지출은 이어 둔 일정까지 함께 돌아온다
    func testDeletedExpenseComesBackWithItsLink() throws {
        let store = makeStore()
        let event = trip()
        store.save(event)
        let target = EventExpander.baseOccurrence(of: event)
        let id = addExpense(18_400, on: 26, linkedTo: target, in: store)
        store.deleteTransaction(id)
        XCTAssertTrue(store.spending(for: target).isEmpty)
        store.performUndo(of: try XCTUnwrap(store.toast))
        XCTAssertEqual(store.spending(for: target).total, 18_400)
    }
}
