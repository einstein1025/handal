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

    func testBudgetNoteDoesNotRepeatTheAmountAbove() {
        XCTAssertNil(LedgerBudgetNote.text(for: status(budget: 0, spent: 5_000)))
        XCTAssertEqual(LedgerBudgetNote.text(for: status(budget: 100_000, spent: 50_000, phase: .past))?.contains("50,000"), false)
    }

    func testNoNoteOnceTheBudgetIsPassed() {
        // 예산을 넘으면 조언도 결과도 적지 않는다 (사용자 요청 2026-12-29)
        XCTAssertNil(LedgerBudgetNote.text(for: status(budget: 100_000, spent: 150_000)))
        XCTAssertNil(LedgerBudgetNote.text(for: status(budget: 100_000, spent: 100_001, phase: .past)))
        XCTAssertNil(LedgerBudgetNote.text(for: status(budget: 100_000, spent: 0, pending: 130_000, phase: .future)))
        // 딱 맞춰 쓴 것은 넘은 것이 아니다
        XCTAssertEqual(
            LedgerBudgetNote.text(for: status(budget: 100_000, spent: 100_000, phase: .past)),
            "예산을 딱 맞춰 다 썼어요"
        )
    }

    func testDuckGrowsSmoothlyWhileItFalls() {
        // 누운 그림은 더 크게 그리므로 넘어지는 동안 그 크기까지 커진다
        XCTAssertEqual(LedgerDuckSize.height(grown: LedgerDuckSize.grown(fall: 0)), LedgerDuckSize.standing)
        XCTAssertEqual(LedgerDuckSize.height(grown: LedgerDuckSize.grown(fall: 1)), LedgerDuckSize.lying)
        var last = LedgerDuckSize.standing
        for step in 1...20 {
            let height = LedgerDuckSize.height(grown: LedgerDuckSize.grown(fall: Double(step) / 20))
            XCTAssertGreaterThan(height, last)
            // 한 번에 훌쩍 커지지 않는다
            XCTAssertLessThan(height - last, 5)
            last = height
        }
    }

    @MainActor
    func testDuckSizeMatchesItsPictures() {
        XCTAssertEqual(StandingDuck.width(forHeight: LedgerDuckSize.standing), LedgerDuckSize.standingWidth, accuracy: 0.5)
        XCTAssertEqual(StandingDuck.lyingWidth(forHeight: LedgerDuckSize.lying), LedgerDuckSize.lyingSize.width, accuracy: 0.5)
    }

    func testNoteForAComingMonthSaysTheAmountIsAfterPlannedSpending() {
        XCTAssertNil(LedgerBudgetNote.text(for: status(budget: 100_000, spent: 0, phase: .future)))
        XCTAssertEqual(
            LedgerBudgetNote.text(for: status(budget: 100_000, spent: 0, pending: 30_000, phase: .future)),
            "미리 잡힌 지출을 뺀 금액이에요"
        )
    }

    func testBudgetMarkStaysAtTheEndUntilTheBudgetIsPassed() {
        let under = LedgerBudgetGauge(status: status(budget: 200_000, spent: 50_000, pending: 50_000))
        XCTAssertEqual(under.mark, 1)
        XCTAssertEqual(under.spent, 0.25, accuracy: 0.0001)
        XCTAssertEqual(under.planned, 0.5, accuracy: 0.0001)
        XCTAssertEqual(under.amount, 150_000)
        // 딱 맞춰 쓴 것은 넘은 것이 아니다
        let exact = LedgerBudgetGauge(status: status(budget: 200_000, spent: 200_000))
        XCTAssertFalse(exact.isOver)
        XCTAssertEqual(exact.mark, 1)
        XCTAssertEqual(exact.amount, 0)
    }

    func testBudgetMarkMovesBackWhenOverBudget() {
        // 시안 v4.3의 검수 값: 933,390원 쓰고 예산 800,000원 → 116.7%, 133,390원 초과
        let over = LedgerBudgetGauge(status: status(budget: 800_000, spent: 933_390))
        XCTAssertTrue(over.isOver)
        XCTAssertEqual(over.mark, 800_000.0 / 933_390.0, accuracy: 0.0001)
        XCTAssertEqual(over.spent, 1, accuracy: 0.0001)
        XCTAssertEqual(over.amount, 133_390)
        XCTAssertEqual(LedgerPercent.text(over.ratio), "116.7%")
        XCTAssertTrue(LedgerBudgetGauge(status: status(budget: 800_000, spent: 800_001)).isOver)
    }

    func testComingMonthIsMeasuredByPlannedSpending() {
        let coming = LedgerBudgetGauge(status: status(budget: 100_000, spent: 0, pending: 30_000, phase: .future))
        XCTAssertEqual(coming.spent, 0)
        XCTAssertEqual(coming.planned, 0.3, accuracy: 0.0001)
        XCTAssertEqual(coming.amount, 70_000)
        XCTAssertEqual(LedgerPercent.text(coming.ratio), "30%")
        XCTAssertTrue(LedgerBudgetGauge(status: status(budget: 100_000, spent: 0, pending: 130_000, phase: .future)).isOver)
    }

    func testNoBudgetDoesNotDivideByZero() {
        let none = LedgerBudgetGauge(status: status(budget: 0, spent: 5_000))
        XCTAssertFalse(none.isOver)
        XCTAssertEqual(none.ratio, 0)
    }

    func testPercentKeepsOneDecimal() {
        XCTAssertEqual(LedgerPercent.text(0.4853), "48.5%")
        XCTAssertEqual(LedgerPercent.text(0.5), "50%")
        XCTAssertEqual(LedgerPercent.text(0), "0%")
        XCTAssertEqual(LedgerPercent.text(12.3456), "1,234.6%")
        XCTAssertEqual(LedgerPercent.text(.infinity), "0%")
    }

    private func status(budget: Won, spent: Won, pending: Won = 0, phase: MonthPhase = .current) -> BudgetStatus {
        BudgetStatus(
            month: TestDates.month(2026, 12),
            phase: phase,
            budget: budget,
            spent: spent,
            pendingExpense: pending,
            remaining: budget - spent,
            remainingAfterPending: budget - spent - pending,
            progress: budget > 0 ? Double(spent) / Double(budget) : 0,
            progressIncludingPending: budget > 0 ? Double(spent + pending) / Double(budget) : 0,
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
