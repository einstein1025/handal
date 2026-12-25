import XCTest
@testable import Handal

final class LedgerSpendingTests: XCTestCase {
    private func share(_ name: String, _ amount: Won, ratio: Double = 0) -> LedgerCardShare {
        LedgerCardShare(id: name, role: .noMethod, name: name, amount: amount, share: ratio)
    }

    func testFewCardsAreAllShown() {
        let shares = [share("가", 5), share("나", 3)]
        XCTAssertEqual(LedgerCardShare.fitting(shares, limit: 5, showsAll: false).map(\.name), ["가", "나"])
    }

    func testManyCardsAreFoldedIntoOne() {
        let shares = (1...6).map { share("카드\($0)", Won($0 * 1_000), ratio: 0.1) }
        let folded = LedgerCardShare.fitting(shares, limit: 5, showsAll: false)
        XCTAssertEqual(folded.map(\.name), ["카드1", "카드2", "카드3", "카드4", "그 외 2곳"])
        XCTAssertEqual(folded.last?.amount, 11_000)
        XCTAssertEqual(folded.last?.share ?? 0, 0.2, accuracy: 0.0001)
        let opened = LedgerCardShare.fitting(shares, limit: 5, showsAll: true)
        XCTAssertEqual(opened.count, 7)
        XCTAssertEqual(opened.last?.name, "접기")
        // 펼치고 접어도 같은 자리의 줄이 바뀌는 것이라 이름표(id)가 같다
        XCTAssertEqual(opened.last?.id, folded.last?.id)
    }

    func testAmountsInOneRowShareOneSize() {
        XCTAssertEqual(LedgerCardShare.amountSize(largest: 385_300, columns: 4), 15)
        XCTAssertEqual(LedgerCardShare.amountSize(largest: 1_385_300, columns: 4), 13.5)
        XCTAssertEqual(LedgerCardShare.amountSize(largest: 385_300, columns: 2), 17)
    }

    func testBudgetNoteDoesNotRepeatTheAmountAbove() {
        XCTAssertNil(LedgerBudgetNote.line(for: status(budget: 0, spent: 5_000)))
        // 넘은 달: 넘은 금액은 바로 위에 있으니 조언만
        XCTAssertEqual(LedgerBudgetNote.line(for: status(budget: 100_000, spent: 150_000))?.fullText, "남은 10일은 꼭 필요한 곳에만 써 봐요")
        XCTAssertEqual(LedgerBudgetNote.line(for: status(budget: 100_000, spent: 50_000, phase: .past))?.fullText.contains("50,000"), false)
    }

    private func status(budget: Won, spent: Won, phase: MonthPhase = .current) -> BudgetStatus {
        BudgetStatus(
            month: TestDates.month(2026, 12),
            phase: phase,
            budget: budget,
            spent: spent,
            pendingExpense: 0,
            remaining: budget - spent,
            remainingAfterPending: budget - spent,
            progress: budget > 0 ? Double(spent) / Double(budget) : 0,
            progressIncludingPending: budget > 0 ? Double(spent) / Double(budget) : 0,
            daysInMonth: 31,
            daysElapsed: 22,
            daysLeft: phase == .past ? 0 : 10,
            dailyAllowance: max(0, budget - spent) / 10,
            expectedPace: 0.7,
            projectedTotal: spent,
            paceState: spent > budget ? .over : .onTrack
        )
    }
}
