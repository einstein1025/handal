import XCTest
@testable import Handal

final class LedgerWalletTests: XCTestCase {
    private func strip(_ name: String, _ amount: Won, share: Double = 0) -> LedgerWalletStrip {
        LedgerWalletStrip(id: name, role: .noMethod, name: name, amount: amount, share: share)
    }

    func testFewCardsAreAllShown() {
        let strips = [strip("가", 5), strip("나", 3)]
        XCTAssertEqual(LedgerWalletStrip.fitting(strips, limit: 5, showsAll: false).map(\.name), ["가", "나"])
    }

    func testManyCardsAreFoldedIntoOneStrip() {
        let strips = (1...6).map { strip("카드\($0)", Won($0 * 1_000), share: 0.1) }
        let folded = LedgerWalletStrip.fitting(strips, limit: 5, showsAll: false)
        XCTAssertEqual(folded.map(\.name), ["카드1", "카드2", "카드3", "카드4", "그 외 2곳"])
        XCTAssertEqual(folded.last?.amount, 11_000)
        XCTAssertEqual(folded.last?.share ?? 0, 0.2, accuracy: 0.0001)
        let opened = LedgerWalletStrip.fitting(strips, limit: 5, showsAll: true)
        XCTAssertEqual(opened.count, 7)
        XCTAssertEqual(opened.last?.name, "접기")
        // 펼치고 접어도 같은 자리의 줄이 바뀌는 것이라 이름표(id)가 같다
        XCTAssertEqual(opened.last?.id, folded.last?.id)
    }

    func testStitchesShowWhatIsLeft() {
        let half = LedgerWalletStitches(total: 22, progress: 0.5, progressIncludingPending: 0.5)
        XCTAssertEqual([half.left, half.pending, half.used], [11, 0, 11])
        let pending = LedgerWalletStitches(total: 20, progress: 0.4, progressIncludingPending: 0.6)
        XCTAssertEqual([pending.left, pending.pending, pending.used], [8, 4, 8])
    }

    func testStitchesAlwaysAddUp() {
        for spent in stride(from: 0.0, through: 1.3, by: 0.013) {
            for extra in [0, 0.01, 0.3, 2] {
                let s = LedgerWalletStitches(total: 22, progress: spent, progressIncludingPending: spent + extra)
                XCTAssertEqual(s.left + s.pending + s.used, 22)
                XCTAssertTrue(s.left >= 0 && s.pending >= 0 && s.used >= 0)
                if spent > 0 { XCTAssertGreaterThanOrEqual(s.used, 1) }
            }
        }
        let over = LedgerWalletStitches(total: 22, progress: 1.4, progressIncludingPending: 1.4)
        XCTAssertEqual([over.left, over.used], [0, 22])
        let empty = LedgerWalletStitches(total: 22, progress: 0, progressIncludingPending: 0)
        XCTAssertEqual([empty.left, empty.used], [22, 0])
    }

    func testBudgetNoteDoesNotRepeatThePocketAmount() {
        XCTAssertNil(LedgerBudgetNote.line(for: status(budget: 0, spent: 5_000)))
        // 넘은 달: 넘은 금액은 앞주머니에 있으니 조언만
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
