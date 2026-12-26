import SwiftUI
import UIKit
import XCTest
@testable import Handal

final class CardArtTests: XCTestCase {
    private func card(_ name: String, _ color: PaletteColor, art: CardArt? = nil, order: Int = 0) -> PaymentMethod {
        PaymentMethod(name: name, kind: .credit, color: color, art: art, sortOrder: order)
    }

    func testCardWithoutPictureIsOneColor() throws {
        let json = """
        {"id": "11111111-1111-1111-1111-111111111111", "name": "국민카드", "kind": "credit", "color": "orange"}
        """
        let method = try JSONDecoder().decode(PaymentMethod.self, from: Data(json.utf8))
        XCTAssertNil(method.art)
        XCTAssertEqual(method.shownArt, .plain)
    }

    func testUnknownPictureDoesNotLoseTheCard() throws {
        let json = """
        {"id": "11111111-1111-1111-1111-111111111111", "name": "신한카드", "kind": "debit", "color": "blue", "art": "sunset"}
        """
        let method = try JSONDecoder().decode(PaymentMethod.self, from: Data(json.utf8))
        XCTAssertEqual(method.name, "신한카드")
        XCTAssertNil(method.art)
        XCTAssertEqual(method.shownArt, .plain)
    }

    func testPictureSurvivesSaving() throws {
        let data = try JSONEncoder().encode(card("카드", .blue, art: .check))
        XCTAssertEqual(try JSONDecoder().decode(PaymentMethod.self, from: data).art, .check)
    }

    func testCashAlwaysShowsBills() {
        let cash = PaymentMethod(name: "현금", kind: .cash, color: .green, art: .letter)
        XCTAssertEqual(cash.shownArt, .cash)
        // 카드가 지폐 무늬를 갖고 있으면 단색으로 보여 준다
        XCTAssertEqual(card("카드", .pink, art: .cash).shownArt, .plain)
    }

    func testMakePlainRemovesOldAutomaticPatternsOnly() {
        var methods = [
            PaymentMethod(name: "현금", kind: .cash, color: .green),
            card("무늬 카드", .blue, art: .arcs, order: 1),
            card("글자 카드", .red, art: .letter, order: 2),
            card("단색 카드", .pink, art: .plain, order: 3),
            card("새 카드", .teal, order: 4),
        ]
        let previous = CardArt.makePlain(in: &methods)
        XCTAssertEqual(previous, [methods[1].id: .arcs])
        XCTAssertEqual(methods.map(\.shownArt), [.cash, .plain, .letter, .plain, .plain])
        XCTAssertTrue(CardArt.makePlain(in: &methods).isEmpty)
    }

    @MainActor
    func testOldCardsTurnPlainOnlyOnceAndCanBeUndone() throws {
        let directory = TestFactory.makeTemporaryDirectory()
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        let now = TestDates.date(2026, 12, 27, 12)
        func launch() -> AppStore {
            AppStore(fileStore: DataFileStore(directory: directory), now: now, sideEffectsEnabled: false)
        }
        var old = launch().data
        let mine = card("내카드", .blue, art: .arcs, order: 1)
        old.paymentMethods.append(mine)
        old.settings.hasPlainCards = false
        try DataFileStore(directory: directory).save(old)

        let first = launch()
        XCTAssertEqual(first.paymentMethod(mine.id)?.shownArt, .plain)
        first.toast?.undo?()
        XCTAssertEqual(first.paymentMethod(mine.id)?.shownArt, .arcs)
        // 되돌린 뒤에는 다시 켜도 바꾸지 않는다
        XCTAssertEqual(launch().paymentMethod(mine.id)?.shownArt, .arcs)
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
}
