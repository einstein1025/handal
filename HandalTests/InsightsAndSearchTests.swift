import XCTest
@testable import Handal

final class InsightsAndSearchTests: XCTestCase {
    private var december: MonthKey { TestDates.month(2026, 12) }

    // MARK: - 인사이트

    func testCurrentMonthInsights() {
        let food = UUID()
        let cafe = UUID()
        var data = TestFactory.baseData()
        data.transactions = [
            TestFactory.expense(10_000, on: TestDates.date(2026, 12, 1), category: food),
            TestFactory.expense(30_000, on: TestDates.date(2026, 12, 3), category: cafe),
            TestFactory.expense(5_000, on: TestDates.date(2026, 12, 3, 18), category: food),
            TestFactory.expense(50_000, on: TestDates.date(2026, 12, 20), category: food),
            TestFactory.expense(20_000, on: TestDates.date(2026, 11, 1)),
            TestFactory.expense(10_000, on: TestDates.date(2026, 11, 4)),
            TestFactory.expense(100_000, on: TestDates.date(2026, 11, 10)),
        ]
        let insights = InsightsCalculator.insights(for: december, data: data, today: TestDates.date(2026, 12, 5, 12))

        XCTAssertEqual(insights.phase, .current)
        XCTAssertEqual(insights.elapsedDays, 5)
        XCTAssertEqual(insights.noSpendDays, 3)
        XCTAssertEqual(insights.biggestDay, TestDates.day(2026, 12, 3))
        XCTAssertEqual(insights.biggestDayAmount, 35_000)
        XCTAssertEqual(insights.averagePerDay, 9_000)
        XCTAssertEqual(insights.topCategoryID, cafe)
        XCTAssertEqual(insights.topCategoryAmount, 30_000)
        XCTAssertEqual(insights.topCategoryShare, 30_000.0 / 45_000.0, accuracy: 0.0001)
        XCTAssertEqual(insights.comparisonDay, 5)
        XCTAssertEqual(insights.thisMonthAmount, 45_000)
        XCTAssertEqual(insights.lastMonthAmount, 30_000)
        XCTAssertEqual(insights.differenceVsLastMonth, 15_000)
        XCTAssertEqual(insights.lastMonthTotal, 130_000)
        XCTAssertTrue(insights.hasSpending)
        XCTAssertTrue(insights.hasTopCategory)
        XCTAssertTrue(insights.hasComparison)
    }

    func testFutureMonthInsightsAreEmpty() {
        var data = TestFactory.baseData()
        data.transactions = [TestFactory.expense(10_000, on: TestDates.date(2027, 1, 3))]
        let insights = InsightsCalculator.insights(for: TestDates.month(2027, 1), data: data, today: TestDates.date(2026, 12, 5))
        XCTAssertEqual(insights.phase, .future)
        XCTAssertEqual(insights.elapsedDays, 0)
        XCTAssertEqual(insights.averagePerDay, 0)
        XCTAssertFalse(insights.hasSpending)
        XCTAssertNil(insights.biggestDay)
    }

    func testTrend() {
        var data = TestFactory.baseData()
        data.transactions = [
            TestFactory.expense(10_000, on: TestDates.date(2026, 10, 3)),
            TestFactory.expense(20_000, on: TestDates.date(2026, 11, 3)),
            TestFactory.income(500_000, on: TestDates.date(2026, 11, 25)),
            TestFactory.expense(30_000, on: TestDates.date(2026, 12, 3)),
            TestFactory.expense(40_000, on: TestDates.date(2026, 12, 28)),
        ]
        let trend = InsightsCalculator.trend(endingAt: december, count: 3, data: data, today: TestDates.date(2026, 12, 10))
        XCTAssertEqual(trend.map { $0.month }, [TestDates.month(2026, 10), TestDates.month(2026, 11), december])
        XCTAssertEqual(trend.map { $0.expense }, [10_000, 20_000, 30_000])
        XCTAssertEqual(trend.last?.pendingExpense, 40_000)
        XCTAssertEqual(trend.last?.expenseIncludingPending, 70_000)
        XCTAssertEqual(trend[1].net, 480_000)
        XCTAssertTrue(InsightsCalculator.trend(endingAt: december, count: 0, data: data, today: TestDates.date(2026, 12, 10)).isEmpty)
    }

    // MARK: - 카드 실적

    func testCardPerformanceCountsFullInstallmentInPurchaseMonth() {
        let card = PaymentMethod(name: "국민카드", kind: .credit, monthlyTarget: 300_000, createdAt: TestDates.fixedCreatedAt)
        var data = TestFactory.baseData()
        data.paymentMethods.append(card)
        data.transactions = [
            TestFactory.expense(50_000, on: TestDates.date(2026, 12, 3), payment: card.id),
            TestFactory.expense(359_000, on: TestDates.date(2026, 12, 2), payment: card.id, installment: Installment(months: 3)),
            TestFactory.expense(600_000, on: TestDates.date(2026, 10, 2), payment: card.id, installment: Installment(months: 6)),
            TestFactory.expense(20_000, on: TestDates.date(2026, 12, 20), payment: card.id),
            TestFactory.expense(99_000, on: TestDates.date(2026, 12, 3), payment: PaymentMethod.cashID),
        ]
        let today = TestDates.date(2026, 12, 10)
        let performance = CardPerformanceCalculator.performance(for: card, in: december, data: data, today: today)

        XCTAssertEqual(performance.amount, 409_000)
        XCTAssertEqual(performance.pendingAmount, 20_000)
        XCTAssertEqual(performance.target, 300_000)
        XCTAssertTrue(performance.hasTarget)
        XCTAssertTrue(performance.isAchieved)
        XCTAssertEqual(performance.remainingToTarget, 0)
        XCTAssertEqual(performance.progress, 409_000.0 / 300_000.0, accuracy: 0.0001)

        // 10월: 할부 구매 전체 금액이 실적
        let october = CardPerformanceCalculator.performance(for: card, in: TestDates.month(2026, 10), data: data, today: today)
        XCTAssertEqual(october.amount, 600_000)
    }

    func testCardPerformanceWithoutTarget() {
        let card = PaymentMethod(name: "신한카드", kind: .debit, createdAt: TestDates.fixedCreatedAt)
        var data = TestFactory.baseData()
        data.paymentMethods.append(card)
        data.transactions = [TestFactory.expense(30_000, on: TestDates.date(2026, 12, 3), payment: card.id)]
        let performance = CardPerformanceCalculator.performance(for: card, in: december, data: data, today: TestDates.date(2026, 12, 10))
        XCTAssertEqual(performance.amount, 30_000)
        XCTAssertFalse(performance.hasTarget)
        XCTAssertFalse(performance.isAchieved)
        XCTAssertEqual(performance.progress, 0)
        XCTAssertEqual(performance.remainingToTarget, 0)
    }

    // MARK: - 검색

    private func searchData() -> (data: AppData, card: PaymentMethod) {
        let card = PaymentMethod(name: "국민카드", kind: .credit, createdAt: TestDates.fixedCreatedAt)
        var data = TestFactory.baseData()
        data.paymentMethods.append(card)
        let cafeID = DefaultData.categoryID(named: "카페", kind: .expense, in: data)
        let foodID = DefaultData.categoryID(named: "식비", kind: .expense, in: data)

        var latte = TestFactory.expense(4_500, on: TestDates.date(2026, 12, 3, 9), title: "스타벅스 라떼", category: cafeID, payment: card.id)
        latte.note = "아이스"
        data.transactions = [
            latte,
            TestFactory.expense(8_000, on: TestDates.date(2026, 12, 4, 12), title: "김밥천국", category: foodID, payment: PaymentMethod.cashID),
            TestFactory.expense(17_000, on: TestDates.date(2026, 12, 5, 9), title: "넷플릭스"),
            TestFactory.expense(23_000, on: TestDates.date(2026, 12, 1, 9), title: "Coupang"),
            TestFactory.income(3_000_000, on: TestDates.date(2026, 11, 25, 9), title: "월급"),
        ]
        data.events = [
            TestFactory.event("치과 정기검진", start: TestDates.date(2026, 12, 12, 10), end: TestDates.date(2026, 12, 12, 11), location: "강남역"),
            TestFactory.event("스터디", start: TestDates.date(2026, 12, 1, 20), end: TestDates.date(2026, 12, 1, 22), repeatRule: .weekly),
        ]
        return (data, card)
    }

    private func titles(_ results: SearchResults) -> [String] {
        results.transactions.map { $0.title }
    }

    func testSearchByTitleCategoryPaymentAndNote() {
        let fixture = searchData()
        let today = TestDates.date(2026, 12, 10, 12)
        XCTAssertEqual(titles(SearchEngine.search("스타벅스", in: fixture.data, today: today)), ["스타벅스 라떼"])
        XCTAssertEqual(titles(SearchEngine.search("카페", in: fixture.data, today: today)), ["스타벅스 라떼"])
        XCTAssertEqual(titles(SearchEngine.search("국민카드", in: fixture.data, today: today)), ["스타벅스 라떼"])
        XCTAssertEqual(titles(SearchEngine.search("아이스", in: fixture.data, today: today)), ["스타벅스 라떼"])
        XCTAssertEqual(titles(SearchEngine.search("현금", in: fixture.data, today: today)), ["김밥천국"])
        XCTAssertEqual(titles(SearchEngine.search("coupang", in: fixture.data, today: today)), ["Coupang"])
    }

    func testSearchRequiresAllTokens() {
        let fixture = searchData()
        let today = TestDates.date(2026, 12, 10, 12)
        XCTAssertEqual(titles(SearchEngine.search("스타 라떼", in: fixture.data, today: today)), ["스타벅스 라떼"])
        XCTAssertTrue(SearchEngine.search("스타 김밥", in: fixture.data, today: today).isEmpty)
        XCTAssertTrue(SearchEngine.search("", in: fixture.data, today: today).isEmpty)
        XCTAssertTrue(SearchEngine.search("   ", in: fixture.data, today: today).isEmpty)
    }

    func testSearchByChoseongAndAmount() {
        let fixture = searchData()
        let today = TestDates.date(2026, 12, 10, 12)
        XCTAssertEqual(titles(SearchEngine.search("ㅅㅌㅂㅅ", in: fixture.data, today: today)), ["스타벅스 라떼"])
        XCTAssertEqual(titles(SearchEngine.search("ㄱㅂㅊㄱ", in: fixture.data, today: today)), ["김밥천국"])
        XCTAssertEqual(titles(SearchEngine.search("17,000원", in: fixture.data, today: today)), ["넷플릭스"])
        XCTAssertEqual(titles(SearchEngine.search("17000", in: fixture.data, today: today)), ["넷플릭스"])
        XCTAssertEqual(titles(SearchEngine.search("3,000,000", in: fixture.data, today: today)), ["월급"])
    }

    func testSearchResultsAreNewestFirst() {
        let fixture = searchData()
        let results = SearchEngine.search("000", in: fixture.data, today: TestDates.date(2026, 12, 10, 12))
        let dates = results.transactions.map { $0.date }
        XCTAssertEqual(dates, dates.sorted(by: >))
        XCTAssertEqual(results.totalCount, results.transactions.count + results.events.count)
    }

    func testSearchEventsUseUpcomingOccurrence() throws {
        let fixture = searchData()
        let today = TestDates.date(2026, 12, 10, 12)

        let dentist = SearchEngine.search("강남", in: fixture.data, today: today)
        XCTAssertTrue(dentist.transactions.isEmpty)
        XCTAssertEqual(dentist.events.map { $0.title }, ["치과 정기검진"])

        let study = SearchEngine.search("스터디", in: fixture.data, today: today)
        let occurrence = try XCTUnwrap(study.events.first)
        XCTAssertEqual(occurrence.start, TestDates.date(2026, 12, 15, 20))
        XCTAssertTrue(occurrence.isRepeating)
    }

    func testChoseongHelpers() {
        XCTAssertEqual(SearchEngine.choseong(of: "스타벅스"), "ㅅㅌㅂㅅ")
        XCTAssertEqual(SearchEngine.choseong(of: "한달 abc"), "ㅎㄷ abc")
        XCTAssertTrue(SearchEngine.isChoseongOnly("ㅎㄷ"))
        XCTAssertFalse(SearchEngine.isChoseongOnly("한달"))
        XCTAssertFalse(SearchEngine.isChoseongOnly(""))
        XCTAssertTrue(SearchEngine.matches("스타벅스", query: "ㅂㅅ"))
        XCTAssertFalse(SearchEngine.matches("스타벅스", query: "ㄱㄴ"))
        XCTAssertTrue(SearchEngine.matches("Starbucks Coffee", query: "coffee star"))
        XCTAssertEqual(SearchEngine.tokenize("  스타  라떼 "), ["스타", "라떼"])
    }

    // MARK: - 추천

    func testSuggestionsGroupAndRank() {
        var recurring = TestFactory.expense(17_000, on: TestDates.date(2026, 12, 5), title: "넷플릭스")
        recurring.recurringRuleID = UUID()
        recurring.recurringMonth = december
        let transactions = [
            TestFactory.expense(4_500, on: TestDates.date(2026, 12, 1), title: "스타벅스"),
            TestFactory.expense(4_500, on: TestDates.date(2026, 12, 3), title: "스타벅스"),
            TestFactory.expense(4_500, on: TestDates.date(2026, 12, 5), title: "스타벅스"),
            TestFactory.expense(6_000, on: TestDates.date(2026, 12, 2), title: "스타벅스"),
            TestFactory.expense(8_000, on: TestDates.date(2026, 12, 4), title: "김밥천국"),
            TestFactory.expense(1_290_000, on: TestDates.date(2026, 12, 4), title: "노트북", installment: Installment(months: 6)),
            TestFactory.expense(3_000, on: TestDates.date(2026, 12, 4), title: "   "),
            recurring,
            TestFactory.income(3_000_000, on: TestDates.date(2026, 11, 25), title: "월급"),
        ]
        let now = TestDates.date(2026, 12, 5, 23)

        let expense = SuggestionEngine.suggestions(kind: .expense, transactions: transactions, now: now)
        XCTAssertEqual(expense.map { $0.title }, ["스타벅스", "김밥천국"], "금액이 달라도 이름이 같으면 하나")
        XCTAssertEqual(expense.first?.useCount, 4)
        XCTAssertEqual(expense.first?.lastUsed, TestDates.date(2026, 12, 5))

        let filtered = SuggestionEngine.suggestions(kind: .expense, matching: "김밥", transactions: transactions, now: now)
        XCTAssertEqual(filtered.map { $0.title }, ["김밥천국"])

        let byChoseong = SuggestionEngine.suggestions(kind: .expense, matching: "ㅅㅌ", transactions: transactions, now: now)
        XCTAssertEqual(byChoseong.count, 1)

        let income = SuggestionEngine.suggestions(kind: .income, transactions: transactions, now: now)
        XCTAssertEqual(income.map { $0.title }, ["월급"])
        XCTAssertNil(income.first?.paymentMethodID)

        XCTAssertEqual(SuggestionEngine.suggestions(kind: .expense, transactions: transactions, limit: 1, now: now).count, 1)
        XCTAssertTrue(SuggestionEngine.suggestions(kind: .expense, transactions: transactions, limit: 0, now: now).isEmpty)
    }

    func testSuggestionsFollowTheLatestCategoryAndPayment() {
        let snack = UUID(), food = UUID(), card = UUID()
        let transactions = [
            TestFactory.expense(2_000, on: TestDates.date(2026, 12, 1), title: "편의점", category: snack, payment: card),
            TestFactory.expense(9_900, on: TestDates.date(2026, 12, 4), title: " 편의점 ", category: food),
        ]
        let items = SuggestionEngine.suggestions(kind: .expense, transactions: transactions, now: TestDates.date(2026, 12, 5))
        XCTAssertEqual(items.map { $0.title }, ["편의점"])
        XCTAssertEqual(items.first?.categoryID, food)
        XCTAssertEqual(items.first?.paymentMethodID, card, "가장 최근 기록에 결제수단이 없으면 그 전 것을 쓴다")
    }
}
