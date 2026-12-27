import XCTest
@testable import Handal

/// 카테고리 원형 그래프: 조각의 자리와 누른 곳 찾기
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
}
