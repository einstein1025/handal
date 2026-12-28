import XCTest
@testable import Handal

/// 예시 데이터: now 기준으로 만들어지며, 직접 기록한 내역에 미래 날짜가 없어야 한다.
final class SampleDataTests: XCTestCase {
    func testShapeAndNoFutureManualTransactions() {
        let now = TestDates.date(2026, 12, 15, 14)
        let data = SampleData.make(now: now)

        XCTAssertEqual(data.settings.defaultMonthlyBudget, 1_000_000)
        XCTAssertTrue(data.settings.hasCompletedOnboarding)
        XCTAssertEqual(Set(data.paymentMethods.map { $0.name }), Set(["현금", "국민카드", "신한카드", "아빠카드"]))
        XCTAssertEqual(data.recurringRules.count, 6)
        XCTAssertFalse(data.events.isEmpty)

        // 직접 기록한 내역(반복 자동 기록 제외)은 모두 지금 이전
        let manual = data.transactions.filter { $0.recurringRuleID == nil }
        XCTAssertTrue(manual.allSatisfy { $0.date <= now })

        // 날짜가 지난 반복 내역은 이미 기록되어 있다 (다시 만들 것이 없다)
        XCTAssertTrue(RecurringEngine.missingTransactions(rules: data.recurringRules, existing: data.transactions, today: now).isEmpty)

        // 할부: 이번 달 에어팟 3개월, 3달 전 노트북 6개월
        let installments = data.transactions.filter { $0.isInstallment }
        XCTAssertEqual(installments.count, 2)
        let december = TestDates.month(2026, 12)
        let airpods = installments.first { $0.title == "에어팟" }
        XCTAssertEqual(airpods.map { MonthKey(date: $0.date) }, december)
        let laptop = installments.first { $0.title == "노트북" }
        XCTAssertEqual(laptop.map { MonthKey(date: $0.date) }, TestDates.month(2026, 9))
    }

    func testJustAfterMidnightOnFirstDayStaysInThisMonth() {
        // 1일 0시 1분: 아직 오지 않은 시각의 내역을 앞당겨도 지난달로 넘어가면 안 된다
        let now = TestDates.date(2026, 12, 1, 0, 1)
        let data = SampleData.make(now: now)
        let december = TestDates.month(2026, 12)

        let manual = data.transactions.filter { $0.recurringRuleID == nil && !$0.isInstallment }
        XCTAssertTrue(manual.allSatisfy { $0.date <= now })
        XCTAssertGreaterThanOrEqual(manual.filter { december.contains($0.date) }.count, 3)

        let airpods = data.transactions.first { $0.title == "에어팟" }
        XCTAssertEqual(airpods.map { MonthKey(date: $0.date) }, december)
        XCTAssertLessThanOrEqual(airpods?.date ?? .distantFuture, now)
    }

    /// 이미 다녀온 여행에 그때 쓴 돈 네 건이 이어져 있다. 월초에도 이번 달 안, 지금 이전이다
    func testPastTripHasLinkedExpenses() throws {
        let moments = [
            TestDates.date(2026, 12, 1, 0, 1), TestDates.date(2026, 12, 2, 9), TestDates.date(2026, 12, 4, 15, 30),
            TestDates.date(2026, 12, 29, 15), TestDates.date(2026, 12, 31, 23, 30), TestDates.date(2027, 3, 1, 12),
        ]
        for now in moments {
            let data = SampleData.make(now: now)
            let linked = data.transactions.filter { $0.eventLink != nil }
            XCTAssertEqual(linked.count, 4, "\(now)")
            XCTAssertEqual(Set(linked.compactMap { $0.eventLink?.eventID }).count, 1, "\(now)")
            XCTAssertTrue(linked.allSatisfy { $0.kind == .expense && $0.categoryID != nil && $0.date <= now }, "\(now)")
            let trip = try XCTUnwrap(data.events.first { $0.id == linked.first?.eventLink?.eventID })
            XCTAssertFalse(trip.isRepeating)
            let month = MonthKey(date: now)
            let today = DayKey(date: now)
            XCTAssertTrue(month.contains(trip.firstDay) && trip.lastDay <= today, "\(now)")
            for record in linked {
                let day = DayKey(date: record.date)
                XCTAssertTrue(day >= trip.firstDay && day <= trip.lastDay, "\(now)")
            }
        }
    }

    /// 예시 화면의 오리가 늘 기절해 있지 않도록, 월말에도 예산 안에서 쓴다
    func testMonthEndStaysWithinTheBudget() {
        let now = TestDates.date(2026, 12, 29, 15)
        let status = BudgetCalculator.status(for: TestDates.month(2026, 12), data: SampleData.make(now: now), today: now)
        XCTAssertGreaterThan(status.progress, 0.5)
        XCTAssertLessThan(status.progress, 1)
    }
}
