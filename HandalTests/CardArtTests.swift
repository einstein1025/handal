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
        XCTAssertEqual(method.shownArt, .sunset)
    }

    func testUnknownPictureDoesNotLoseTheCard() throws {
        let json = """
        {"id": "11111111-1111-1111-1111-111111111111", "name": "신한카드", "kind": "debit", "color": "blue", "art": "galaxy"}
        """
        let method = try JSONDecoder().decode(PaymentMethod.self, from: Data(json.utf8))
        XCTAssertEqual(method.name, "신한카드")
        XCTAssertNil(method.art)
        XCTAssertEqual(method.shownArt, .snow)
    }

    func testPictureSurvivesSaving() throws {
        let data = try JSONEncoder().encode(card("카드", .blue, art: .aurora))
        XCTAssertEqual(try JSONDecoder().decode(PaymentMethod.self, from: data).art, .aurora)
    }

    func testCashAlwaysShowsBills() {
        let cash = PaymentMethod(name: "현금", kind: .cash, color: .green, art: .moon)
        XCTAssertEqual(cash.shownArt, .cash)
        // 카드가 지폐 그림을 갖고 있으면 색에 맞춘 그림으로 바꿔 보여 준다
        XCTAssertEqual(card("카드", .pink, art: .cash).shownArt, .blossom)
    }

    func testSuggestedPictureAvoidsUsedOnes() {
        XCTAssertEqual(CardArt.suggested(for: .blue, used: []), .snow)
        XCTAssertEqual(CardArt.suggested(for: .blue, used: [.snow]), .sunset)
        XCTAssertEqual(CardArt.suggested(for: .blue, used: Set(CardArt.pictures)), .snow)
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
        XCTAssertEqual(methods[2].art, .snow)
        XCTAssertEqual(methods[3].art, .plain)
        XCTAssertEqual(methods[1].art, .sunset)
        // 다시 불러도 바뀌지 않는다
        XCTAssertFalse(CardArt.fillMissing(in: &methods))
    }

    func testEveryPictureHasAnImageFile() {
        for art in CardArt.allCases where art != .plain {
            let name = art.assetName ?? ""
            XCTAssertNotNil(UIImage(named: name), "그림이 없어요: \(art.rawValue)")
        }
        for name in CategoryIcon.pictures.values {
            XCTAssertNotNil(UIImage(named: name), "그림이 없어요: \(name)")
        }
        XCTAssertNotNil(UIImage(named: "DuckHead"))
        XCTAssertNotNil(UIImage(named: "DuckStand"))
    }

    func testCategoryPicturesAreNotShared() {
        let names = Array(CategoryIcon.pictures.values)
        XCTAssertEqual(names.count, Set(names).count)
    }
}
