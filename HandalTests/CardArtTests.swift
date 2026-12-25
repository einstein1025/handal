import SwiftUI
import UIKit
import XCTest
@testable import Handal

final class CardArtTests: XCTestCase {
    private func card(_ name: String, _ color: PaletteColor, art: CardArt? = nil, order: Int = 0) -> PaymentMethod {
        PaymentMethod(name: name, kind: .credit, color: color, art: art, sortOrder: order)
    }

    func testOldCardWithoutPictureUsesTheMatchingOne() throws {
        let json = """
        {"id": "11111111-1111-1111-1111-111111111111", "name": "국민카드", "kind": "credit", "color": "orange"}
        """
        let method = try JSONDecoder().decode(PaymentMethod.self, from: Data(json.utf8))
        XCTAssertNil(method.art)
        XCTAssertEqual(method.shownArt, .tiles)
    }

    func testUnknownPictureDoesNotLoseTheCard() throws {
        let json = """
        {"id": "11111111-1111-1111-1111-111111111111", "name": "신한카드", "kind": "debit", "color": "blue", "art": "sunset"}
        """
        let method = try JSONDecoder().decode(PaymentMethod.self, from: Data(json.utf8))
        XCTAssertEqual(method.name, "신한카드")
        XCTAssertNil(method.art)
        XCTAssertEqual(method.shownArt, .arcs)
    }

    func testPictureSurvivesSaving() throws {
        let data = try JSONEncoder().encode(card("카드", .blue, art: .check))
        XCTAssertEqual(try JSONDecoder().decode(PaymentMethod.self, from: data).art, .check)
    }

    func testCashAlwaysShowsBills() {
        let cash = PaymentMethod(name: "현금", kind: .cash, color: .green, art: .letter)
        XCTAssertEqual(cash.shownArt, .cash)
        // 카드가 지폐 무늬를 갖고 있으면 색에 맞춘 무늬로 바꿔 보여 준다
        XCTAssertEqual(card("카드", .pink, art: .cash).shownArt, .flower)
    }

    func testSuggestedPictureAvoidsUsedOnes() {
        XCTAssertEqual(CardArt.suggested(for: .blue, used: []), .arcs)
        XCTAssertEqual(CardArt.suggested(for: .blue, used: [.arcs]), .tiles)
        XCTAssertEqual(CardArt.suggested(for: .blue, used: Set(CardArt.automatic)), .arcs)
    }

    func testFillMissingGivesDifferentPicturesAndKeepsChosenOnes() {
        var methods = [
            PaymentMethod(name: "현금", kind: .cash, color: .green),
            card("나중 카드", .blue, order: 3),
            card("먼저 카드", .blue, order: 1),
            card("고른 카드", .red, art: .plain, order: 2),
        ]
        XCTAssertTrue(CardArt.fillMissing(in: &methods))
        XCTAssertNil(methods[0].art)
        XCTAssertEqual(methods[2].art, .arcs)
        XCTAssertEqual(methods[3].art, .plain)
        XCTAssertEqual(methods[1].art, .tiles)
        // 다시 불러도 바뀌지 않는다
        XCTAssertFalse(CardArt.fillMissing(in: &methods))
    }

    func testEveryPatternHasShapesInsideTheCard() {
        let card = CGRect(origin: .zero, size: CardPrint.size)
        for art in CardArt.allCases where art != .plain && art != .letter {
            let layers = CardPrint.layers(for: art)
            XCTAssertFalse(layers.isEmpty, art.rawValue)
            for layer in layers {
                XCTAssertTrue(layer.path.boundingRect.intersects(card), art.rawValue)
            }
        }
    }

    func testDuckPicturesExistAndMatchInSize() {
        let standing = UIImage(named: "DuckStand")
        let smile = UIImage(named: "DuckStandSmile")
        XCTAssertNotNil(standing)
        XCTAssertEqual(standing?.size, smile?.size)
    }
}
