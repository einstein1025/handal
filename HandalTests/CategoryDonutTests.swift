import SwiftUI
import XCTest
@testable import Handal

/// 카테고리 원형 그래프: 조각의 자리와 모양, 누른 곳 찾기, 상위 넷과 "그 외"로 묶기
final class CategoryDonutTests: XCTestCase {
    func testArcsFillOneTurnInOrder() {
        let arcs = LedgerDonutLayout.arcs(for: [0.5, 0.3, 0.2])
        XCTAssertEqual(arcs.count, 3)
        XCTAssertEqual(arcs[0].start, 0, accuracy: 0.0001)
        XCTAssertEqual(arcs[1].start, 0.5, accuracy: 0.0001)
        XCTAssertEqual(arcs[2].start, 0.8, accuracy: 0.0001)
        XCTAssertEqual(arcs[2].end, 1, accuracy: 0.0001)
        XCTAssertTrue(LedgerDonutLayout.arcs(for: []).isEmpty)
    }

    /// 아주 적은 조각도 보이고, 모두 더하면 그대로 한 바퀴다
    func testTinySharesStayVisible() {
        let arcs = LedgerDonutLayout.arcs(for: [0.99, 0.008, 0.002])
        XCTAssertGreaterThan(arcs[2].length, 0.02)
        XCTAssertEqual(arcs[2].end, 1, accuracy: 0.0001)
    }

    func testFindsTappedSlice() {
        let arcs = LedgerDonutLayout.arcs(for: [0.5, 0.25, 0.25])
        // 12시 바로 오른쪽, 3시, 6시 바로 왼쪽, 12시 바로 왼쪽
        XCTAssertEqual(LedgerDonutLayout.index(atX: 1, y: -80, arcs: arcs), 0)
        XCTAssertEqual(LedgerDonutLayout.index(atX: 80, y: 0, arcs: arcs), 0)
        XCTAssertEqual(LedgerDonutLayout.index(atX: -1, y: 80, arcs: arcs), 1)
        XCTAssertEqual(LedgerDonutLayout.index(atX: -1, y: -80, arcs: arcs), 2)
        XCTAssertNil(LedgerDonutLayout.index(atX: 0, y: 0, arcs: arcs))
        XCTAssertNil(LedgerDonutLayout.index(atX: 10, y: 10, arcs: []))
    }

    // MARK: Slice shape

    private func slice(from start: Double, to end: Double) -> LedgerDonutSliceShape {
        LedgerDonutSliceShape(start: start, end: end, thickness: 28, gap: 3, cornerRadius: 5)
    }

    /// 지름 200 그래프에서 12시부터 turn 만큼 돌고 가운데에서 radius 만큼 떨어진 자리
    private func spot(_ turn: Double, _ radius: Double) -> CGPoint {
        let angle = turn * 2 * Double.pi
        return CGPoint(x: 100 + sin(angle) * radius, y: 100 - cos(angle) * radius)
    }

    func testSliceCoversOnlyItsPartOfTheRing() {
        let path = slice(from: 0, to: 0.25).path(in: CGRect(x: 0, y: 0, width: 200, height: 200))
        XCTAssertTrue(path.contains(spot(0.125, 86), eoFill: true))
        XCTAssertFalse(path.contains(spot(0.125, 60), eoFill: true), "안쪽 구멍")
        XCTAssertFalse(path.contains(spot(0.375, 86), eoFill: true), "옆 조각")
        XCTAssertFalse(path.contains(spot(0.875, 86), eoFill: true), "옆 조각")
        // 큰 조각은 반 바퀴를 넘어도 구멍을 메우지 않는다
        let large = slice(from: 0, to: 0.8).path(in: CGRect(x: 0, y: 0, width: 200, height: 200))
        XCTAssertTrue(large.contains(spot(0.6, 86), eoFill: true))
        XCTAssertFalse(large.contains(CGPoint(x: 100, y: 100), eoFill: true))
        XCTAssertFalse(large.contains(spot(0.9, 86), eoFill: true))
    }

    func testSliceStaysInsideItsFrame() {
        let frame = CGRect(x: 0, y: 0, width: 200, height: 200)
        for (start, end) in [(0.0, 0.61), (0.61, 0.76), (0.975, 1.0), (0.0, 1.0)] {
            let bounds = slice(from: start, to: end).path(in: frame).boundingRect
            XCTAssertFalse(bounds.isEmpty)
            XCTAssertTrue(frame.insetBy(dx: -0.5, dy: -0.5).contains(bounds), "\(start)...\(end)")
        }
    }

    /// 다 찬 고리는 가운데가 뚫려 있고, 아직 차오르기 전에는 아무것도 없다
    func testFullRingAndEmptySlice() {
        let frame = CGRect(x: 0, y: 0, width: 200, height: 200)
        let ring = slice(from: 0, to: 1).path(in: frame)
        XCTAssertTrue(ring.contains(spot(0, 86), eoFill: true))
        XCTAssertFalse(ring.contains(CGPoint(x: 100, y: 100), eoFill: true))
        XCTAssertTrue(slice(from: 0, to: 0).path(in: frame).isEmpty)
    }

    // MARK: Breakdown

    private let food = UUID()
    private let subscription = UUID()
    private let extras: [UUID] = [UUID(), UUID(), UUID(), UUID()]

    private func ledger(_ month: Int, _ amounts: [(UUID, Won)]) -> MonthLedger {
        LedgerCalculator.ledger(
            for: TestDates.month(2026, month),
            transactions: amounts.map { TestFactory.expense($0.1, on: TestDates.date(2026, month, 10), category: $0.0) },
            rules: [],
            today: TestDates.date(2026, 12, 28)
        )
    }

    private func breakdown(_ current: MonthLedger, _ previous: MonthLedger) -> LedgerCategoryBreakdown {
        LedgerCategoryBreakdown(
            current: current,
            previous: previous,
            comparisons: CategoryComparisonCalculator.rows(current: current, previous: previous),
            category: { _ in nil }
        )
    }

    func testGroupsAllButTheTopFour() {
        let current = ledger(12, [
            (food, 571_350), (subscription, 144_200), (extras[0], 91_640), (extras[1], 56_500), (extras[2], 40_000), (extras[3], 29_700),
        ])
        let previous = ledger(11, [(food, 529_050), (subscription, 156_100), (extras[2], 10_000), (extras[3], 5_000)])
        let result = breakdown(current, previous)
        XCTAssertTrue(result.hasBasis)
        XCTAssertEqual(result.slices.map(\.amount), [571_350, 144_200, 91_640, 56_500, 69_700])
        XCTAssertEqual(result.slices.map(\.isRest), [false, false, false, false, true])
        // 식비 42,300원 더, 구독 11,900원 덜, 그 외는 나머지끼리
        XCTAssertEqual(result.slices[0].difference, 42_300)
        XCTAssertEqual(result.slices[1].difference, -11_900)
        XCTAssertEqual(result.slices[4].previousAmount, 15_000)
        XCTAssertEqual(result.slices.reduce(0.0) { $0 + $1.share }, 1, accuracy: 0.0001)
    }

    /// 하나만 숨기느라 "그 외"를 만들지 않고, 지난달 기록이 없으면 견주지 않는다
    func testFiveCategoriesAreAllShown() {
        let current = ledger(12, [(food, 50_000), (subscription, 40_000), (extras[0], 30_000), (extras[1], 20_000), (extras[2], 10_000)])
        let result = breakdown(current, ledger(11, []))
        XCTAssertEqual(result.slices.count, 5)
        XCTAssertFalse(result.hasRest)
        XCTAssertFalse(result.hasBasis)
        XCTAssertTrue(breakdown(ledger(12, []), current).slices.isEmpty)
    }

    func testPercentTextKeepsOneDecimal() {
        XCTAssertEqual(LedgerCategorySlice.percentNumber(0.6121), "61.2")
        XCTAssertEqual(LedgerCategorySlice.percentNumber(0.06), "6.0")
        XCTAssertEqual(LedgerCategorySlice.percentNumber(1), "100")
        XCTAssertEqual(LedgerCategorySlice.percentNumber(0.0001), "<0.1")
        XCTAssertEqual(LedgerCategorySlice.percentNumber(0), "0")
    }
}
