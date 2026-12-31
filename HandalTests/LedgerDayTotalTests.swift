import XCTest
@testable import Handal

/// 내역 목록의 날짜 옆 합계와 날짜 글자
final class LedgerDayTotalTests: XCTestCase {
    private func entry(_ amount: Won, kind: TransactionKind = .expense, isPending: Bool = false) -> LedgerEntry {
        LedgerEntry(
            id: UUID().uuidString,
            origin: .manual,
            kind: kind,
            amount: amount,
            title: "",
            date: TestDates.date(2026, 12, 28),
            day: TestDates.day(2026, 12, 28),
            categoryID: nil,
            paymentMethodID: nil,
            note: "",
            transactionID: nil,
            recurringRuleID: nil,
            installmentRound: nil,
            installmentTotal: nil,
            isPending: isPending,
            isVirtual: false
        )
    }

    // MARK: Total

    func testTwoExpensesAreSummed() {
        // 사용자가 만든 그림의 12월 29일: 양꼬치 30,000원 + 양꼬치 96,000원
        let total = LedgerDayTotal(of: [entry(30_000), entry(96_000)])
        XCTAssertEqual(total?.parts, [LedgerDayTotal.Part(kind: .expense, count: 2, amount: 126_000)])
        XCTAssertEqual(total?.countText, "지출 2건")
        XCTAssertEqual(total?.spokenText, "지출 2건 합계 126,000원")
    }

    func testOneRecordHasNoTotal() {
        XCTAssertNil(LedgerDayTotal(of: []))
        XCTAssertNil(LedgerDayTotal(of: [entry(6_000)]))
        XCTAssertNil(LedgerDayTotal(of: [entry(500_000, kind: .income)]))
    }

    /// 수입과 지출이 다 있는 날에는 섞지 않고 따로 적는다 (사용자 요청 2026-12-31)
    func testIncomeAndExpensesAreToldApart() {
        let entries = [entry(7_900), entry(500_000, kind: .income), entry(6_000)]
        let total = LedgerDayTotal(of: entries)
        XCTAssertEqual(total?.parts, [
            LedgerDayTotal.Part(kind: .income, count: 1, amount: 500_000),
            LedgerDayTotal.Part(kind: .expense, count: 2, amount: 13_900),
        ])
        XCTAssertEqual(total?.countText, "수입 1건 · 지출 2건")
        XCTAssertEqual(total?.spokenText, "수입 1건 합계 500,000원, 지출 2건 합계 13,900원")
    }

    func testOneOfEachHasNoTotal() {
        // 저마다 한 건뿐이면 바로 아래 줄에 같은 금액이 있다
        XCTAssertNil(LedgerDayTotal(of: [entry(7_900), entry(500_000, kind: .income)]))
    }

    func testOnlyIncomesAreSummedAsIncome() {
        let total = LedgerDayTotal(of: [entry(500_000, kind: .income), entry(30_000, kind: .income)])
        XCTAssertEqual(total?.parts, [LedgerDayTotal.Part(kind: .income, count: 2, amount: 530_000)])
        XCTAssertEqual(total?.spokenText, "수입 2건 합계 530,000원")
    }

    func testTotalFollowsWhatIsListed() {
        let entries = [entry(7_900), entry(6_000), entry(500_000, kind: .income), entry(30_000, kind: .income)]
        let incomes = entries.filter { $0.kind == .income }
        XCTAssertEqual(LedgerDayTotal(of: incomes)?.countText, "수입 2건")
        // 결제수단으로 골라 한 줄만 남으면 합계도 사라진다
        XCTAssertNil(LedgerDayTotal(of: Array(entries.prefix(1))))
    }

    func testPendingRecordsAreNotCounted() {
        XCTAssertNil(LedgerDayTotal(of: [entry(7_900), entry(6_000, isPending: true)]))
        // 달력 아래 하루 내용에서는 예정도 줄로 보이므로 함께 센다. 한 건뿐이면 그래도 적지 않는다
        let withPending = LedgerDayTotal(of: [entry(7_900), entry(6_000, isPending: true)], includesPending: true)
        XCTAssertEqual(withPending?.parts.first?.amount, 13_900)
        XCTAssertNil(LedgerDayTotal(of: [entry(17_000, isPending: true)], includesPending: true))
        let total = LedgerDayTotal(of: [entry(7_900), entry(6_000), entry(50_000, isPending: true)])
        XCTAssertEqual(total?.parts.first?.count, 2)
        XCTAssertEqual(total?.parts.first?.amount, 13_900)
    }

    // MARK: Title

    func testTodayAndYesterdayAreFollowedByTheDate() {
        let today = TestDates.day(2026, 12, 28)
        let todayTitle = DaySummaryTitle(day: today, today: today)
        XCTAssertEqual(todayTitle.name, "오늘")
        XCTAssertEqual(todayTitle.detail, "12월 28일")
        XCTAssertEqual(todayTitle.spokenText, "오늘, 12월 28일 월요일")

        let yesterdayTitle = DaySummaryTitle(day: TestDates.day(2026, 12, 27), today: today)
        XCTAssertEqual(yesterdayTitle.name, "어제")
        XCTAssertEqual(yesterdayTitle.detail, "12월 27일")
        XCTAssertEqual(yesterdayTitle.spokenText, "어제, 12월 27일 일요일")
    }

    func testOtherDaysAreFollowedByTheWeekday() {
        let title = DaySummaryTitle(day: TestDates.day(2026, 12, 24), today: TestDates.day(2026, 12, 28))
        XCTAssertEqual(title.name, "12월 24일")
        XCTAssertEqual(title.detail, "목요일")
        XCTAssertEqual(title.spokenText, "12월 24일 목요일")
    }

    func testYesterdayAcrossTheYear() {
        let title = DaySummaryTitle(day: TestDates.day(2026, 12, 31), today: TestDates.day(2027, 1, 1))
        XCTAssertEqual(title.name, "어제")
        XCTAssertEqual(title.detail, "12월 31일")
    }
}
