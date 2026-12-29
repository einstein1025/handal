import XCTest
@testable import Handal

/// 화면 아래 탭 막대: 아이콘 세 개가 모두 읽히고, 화면이 비우는 자리가 막대와 맞는다
@MainActor
final class ShellTabBarTests: XCTestCase {
    func testEveryTabHasADrawingInsideItsBox() throws {
        let box = CGRect(x: 0, y: 0, width: LineIconArt.side, height: LineIconArt.side)
        for tab in AppTab.allCases {
            let text = try XCTUnwrap(ShellTabIconArt.drawings[tab], tab.title)
            let path = try XCTUnwrap(LineIconArt.parse(text), tab.title)
            // 고른 탭의 선 굵기(21pt 에 2pt)까지 더해도 칸을 거의 벗어나지 않는다
            let half: CGFloat = 1.15
            let drawn = path.boundingRect.insetBy(dx: -half, dy: -half)
            XCTAssertTrue(box.insetBy(dx: -0.5, dy: -0.5).contains(drawn), tab.title)
        }
    }

    func testScreensLeaveRoomForTheWholeBar() {
        // 홈 표시선이 있는 아이폰: 막대는 화면 아래에서 25, 높이 58. 안전 영역 34 위로 49만큼 올라온다
        XCTAssertEqual(ShellTabBarLayout.bottomGap(safeArea: 34), 25)
        XCTAssertEqual(ShellTabBarLayout.clearance(safeArea: 34), 49)
        // 홈 버튼이 있는 아이폰
        XCTAssertEqual(ShellTabBarLayout.bottomGap(safeArea: 0), 10)
        XCTAssertEqual(ShellTabBarLayout.clearance(safeArea: 0), 68)
    }

    /// 열려 있는 가계부·설정을 또 누르면 안쪽 화면을 닫으라고 알린다. 다른 탭으로 갈 때는 알리지 않는다
    func testTappingTheOpenTabAgainReturnsToItsFirstScreen() {
        let store = AppStore.preview
        let router = AppRouter()
        ShellTabSelection.select(.ledger, store: store, router: router)
        XCTAssertEqual(router.tab, .ledger)
        XCTAssertEqual(router.firstScreenRequests, 0)
        ShellTabSelection.select(.ledger, store: store, router: router)
        XCTAssertEqual(router.tab, .ledger)
        XCTAssertEqual(router.firstScreenRequests, 1)
        // 창이 떠 있는 동안에는 그대로 둔다
        router.present(.search)
        ShellTabSelection.select(.ledger, store: store, router: router)
        XCTAssertEqual(router.firstScreenRequests, 1)
    }
}
