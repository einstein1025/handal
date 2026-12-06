import XCTest
@testable import Handal

/// 소비 흐름 차트 금액 축: 보기 좋은 간격, 예산 글자 자리 비우기
final class FlowAxisTests: XCTestCase {
    func testNiceStepsWithoutBudget() {
        XCTAssertEqual(LedgerFlowAxis.ticks(yMax: 1_120_000, budget: 0), [0, 500_000, 1_000_000])
        XCTAssertEqual(LedgerFlowAxis.ticks(yMax: 730_000, budget: 0), [0, 200_000, 400_000, 600_000])
        XCTAssertEqual(LedgerFlowAxis.ticks(yMax: 10_000, budget: 0), [0, 5_000, 10_000])
    }

    func testTickNearBudgetIsDropped() {
        // 예산 100만: 100만 눈금 자리에 "예산 100만"을 적으므로 같은 높이의 눈금은 뺀다
        XCTAssertEqual(LedgerFlowAxis.ticks(yMax: 1_120_000, budget: 1_000_000), [0, 500_000])
        // 예산 70만: 60만 눈금은 축의 9%(약 6.6만)보다 멀어서 남는다
        XCTAssertEqual(LedgerFlowAxis.ticks(yMax: 730_000, budget: 700_000), [0, 200_000, 400_000, 600_000])
        // 예산 62만: 60만 눈금과 너무 가까워 뺀다
        XCTAssertEqual(LedgerFlowAxis.ticks(yMax: 730_000, budget: 620_000), [0, 200_000, 400_000])
    }

    func testZeroOrNegativeMax() {
        XCTAssertEqual(LedgerFlowAxis.ticks(yMax: 0, budget: 0), [0])
    }
}
