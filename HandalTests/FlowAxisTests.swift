import XCTest
@testable import Handal

/// 누적 지출 그래프의 축: 보기 좋은 금액 간격, 예산 글자 자리 비우기, 날짜 고르기
final class FlowAxisTests: XCTestCase {
    func testNiceStepsWithoutBudget() {
        XCTAssertEqual(LedgerFlowAxis.ticks(yMax: 1_120_000, budget: 0), [0, 500_000, 1_000_000])
        XCTAssertEqual(LedgerFlowAxis.ticks(yMax: 730_000, budget: 0), [0, 200_000, 400_000, 600_000])
        XCTAssertEqual(LedgerFlowAxis.ticks(yMax: 10_000, budget: 0), [0, 5_000, 10_000])
    }

    func testTickNearBudgetIsDropped() {
        // 예산 100만: 100만 눈금 자리에 "예산 100만"을 적으므로 같은 높이의 눈금은 뺀다
        XCTAssertEqual(LedgerFlowAxis.ticks(yMax: 1_120_000, budget: 1_000_000), [0, 500_000])
        // 예산 70만: 60만 눈금은 축의 13%(약 9만 5천)보다 멀어서 남는다
        XCTAssertEqual(LedgerFlowAxis.ticks(yMax: 730_000, budget: 700_000), [0, 200_000, 400_000, 600_000])
        // 예산 62만: 60만 눈금과 너무 가까워 뺀다
        XCTAssertEqual(LedgerFlowAxis.ticks(yMax: 730_000, budget: 620_000), [0, 200_000, 400_000])
    }

    /// 선이 끝나는 날은 꼭 적고, 그 옆의 날은 글자가 겹치지 않게 뺀다
    func testDayTicksKeepTheLastDay() {
        XCTAssertEqual(LedgerFlowAxis.dayTicks(daysInMonth: 31, highlighted: 28), [1, 8, 15, 22, 28])
        XCTAssertEqual(LedgerFlowAxis.dayTicks(daysInMonth: 31, highlighted: 31), [1, 8, 15, 22, 31])
        XCTAssertEqual(LedgerFlowAxis.dayTicks(daysInMonth: 31, highlighted: 2), [2, 8, 15, 22, 31])
        XCTAssertEqual(LedgerFlowAxis.dayTicks(daysInMonth: 28, highlighted: 28), [1, 8, 15, 22, 28])
        // 27일과 31일은 나란히 적으면 글자가 붙는다
        XCTAssertEqual(LedgerFlowAxis.dayTicks(daysInMonth: 31, highlighted: 27), [1, 8, 15, 22, 27])
        XCTAssertEqual(LedgerFlowAxis.dayTicks(daysInMonth: 31, highlighted: 26), [1, 8, 15, 22, 26, 31])
    }

    func testZeroOrNegativeMax() {
        XCTAssertEqual(LedgerFlowAxis.ticks(yMax: 0, budget: 0), [0])
    }
}
