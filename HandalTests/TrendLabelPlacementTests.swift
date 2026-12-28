import XCTest
@testable import Handal

/// 월별 지출 차트: 점 옆 금액 글자가 선과 겹치지 않는 자리 고르기
final class TrendLabelPlacementTests: XCTestCase {
    func testSampleShapeAvoidsTheLine() {
        // 9월 21.5만 → 10월 59.7만 → 11월 64.2만 → 12월(오늘까지) 20.4만
        let amounts = [215_000, 597_000, 642_000, 204_000]
        let placements = LedgerTrendLabelPlacement.placements(for: amounts, yMax: 834_600)
        // 첫 점은 오른쪽으로 올라가니 아래, 10월은 11월까지 완만해서 점 위, 봉우리는 위, 마지막 내리막 끝은 아래
        XCTAssertEqual(placements, [.below, .above, .above, .below])
    }

    func testGentleClimbKeepsLabelsOverTheirPoints() {
        // 9월 21.5만 → 10월 59.7만 → 11월 64.2만 → 12월 78.4만: 옆으로 비키면 어느 달 금액인지 헷갈린다
        XCTAssertEqual(
            LedgerTrendLabelPlacement.placements(for: [215_000, 597_000, 642_000, 784_000], yMax: 1_019_200),
            [.below, .above, .above, .above]
        )
        // 가파른 오르막 한가운데는 그대로 왼쪽 위
        XCTAssertEqual(
            LedgerTrendLabelPlacement.placements(for: [200_000, 500_000, 800_000], yMax: 1_040_000),
            [.below, .aboveLeading, .above]
        )
    }

    func testFallingMiddleUsesTopTrailing() {
        let amounts = [800_000, 500_000, 200_000]
        let placements = LedgerTrendLabelPlacement.placements(for: amounts, yMax: 1_040_000)
        XCTAssertEqual(placements, [.above, .aboveTrailing, .below])
    }

    func testFlatLineKeepsLabelsAbove() {
        let amounts = [300_000, 305_000, 298_000]
        let placements = LedgerTrendLabelPlacement.placements(for: amounts, yMax: 400_000)
        XCTAssertEqual(placements, [.above, .above, .above])
    }

    func testLowValleyWithoutRoomBelow() {
        // 바닥에 붙은 점은 아래에 자리가 없다: 양옆이 다 높으면 위, 한쪽만 높으면 선이 없는 쪽 위
        XCTAssertEqual(
            LedgerTrendLabelPlacement.placements(for: [500_000, 10_000, 500_000], yMax: 650_000),
            [.above, .above, .above]
        )
        XCTAssertEqual(
            LedgerTrendLabelPlacement.placements(for: [10_000, 500_000], yMax: 650_000),
            [.aboveLeading, .above]
        )
        XCTAssertEqual(
            LedgerTrendLabelPlacement.placements(for: [500_000, 10_000], yMax: 650_000),
            [.above, .aboveTrailing]
        )
    }

    func testSinglePointAndEmpty() {
        XCTAssertEqual(LedgerTrendLabelPlacement.placements(for: [120_000], yMax: 156_000), [.above])
        XCTAssertEqual(LedgerTrendLabelPlacement.placements(for: [], yMax: 10_000), [])
    }
}
