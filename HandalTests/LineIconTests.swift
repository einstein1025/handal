import UIKit
import XCTest
@testable import Handal

/// 카테고리 선 아이콘: 직접 그린 그림이 모두 읽히고, 고를 수 있는 심볼은 모두 그림이 있다
@MainActor
final class LineIconTests: XCTestCase {
    func testEveryDrawingIsReadAndStaysInsideItsBox() throws {
        XCTAssertFalse(LineIconArt.drawings.isEmpty)
        let half = LineIconArt.lineWidth / 2
        let box = CGRect(x: 0, y: 0, width: LineIconArt.side, height: LineIconArt.side)
        for (name, text) in LineIconArt.drawings {
            let path = try XCTUnwrap(LineIconArt.parse(text), name)
            let drawn = path.boundingRect.insetBy(dx: -half, dy: -half)
            // 선 굵기까지 더해도 칸을 거의 벗어나지 않는다
            XCTAssertTrue(box.insetBy(dx: -0.5, dy: -0.5).contains(drawn), name)
            XCTAssertNotNil(LineIconArt.path(for: name), name)
        }
    }

    func testBrokenDrawingsAreRejected() {
        XCTAssertNil(LineIconArt.parse(""))
        XCTAssertNil(LineIconArt.parse("M1 2|L3"))
        XCTAssertNil(LineIconArt.parse("M1 2|Q3 4 5 6"))
        XCTAssertNil(LineIconArt.parse("M1 2|L3 가"))
        XCTAssertNotNil(LineIconArt.parse("M1 2|L3 4|C1 2 3 4 5 6|Z"))
    }

    func testFilledSymbolsUseTheirOutline() {
        XCTAssertEqual(LineIconArt.outline(of: "tram.fill"), "tram")
        XCTAssertEqual(LineIconArt.outline(of: "ellipsis.circle.fill"), "ellipsis.circle")
        XCTAssertEqual(LineIconArt.outline(of: "wifi"), "wifi")
        XCTAssertNotNil(LineIconArt.path(for: "ellipsis.circle.fill"))
        XCTAssertNil(LineIconArt.path(for: "tram.fill"))
    }

    /// 처음부터 들어 있는 카테고리는 모두 직접 그린 그림을 쓴다
    func testDefaultCategoriesHaveDrawings() {
        for category in DefaultData.makeCategories() {
            XCTAssertNotNil(LineIconArt.path(for: category.symbol), category.name)
        }
    }

    /// 그림이 없는 심볼은 아이폰에 정말 있는 테두리 모양이어야 빈칸으로 보이지 않는다
    func testEverySymbolInThePickerShowsSomething() {
        for symbol in SymbolPicker.defaultSymbols where LineIconArt.path(for: symbol) == nil {
            XCTAssertNotNil(UIImage(systemName: LineIconArt.outline(of: symbol)), symbol)
        }
    }

    /// 검색 화면의 추천 칩은 직접 그린 그림 대신 아이폰의 테두리 모양을 쓴다
    func testEveryCategorySymbolHasAnOutlineForChips() {
        let symbols = Set(SymbolPicker.defaultSymbols + DefaultData.makeCategories().map(\.symbol))
        for symbol in symbols {
            XCTAssertNotNil(UIImage(systemName: LineIconArt.outline(of: symbol)), symbol)
        }
    }
}
