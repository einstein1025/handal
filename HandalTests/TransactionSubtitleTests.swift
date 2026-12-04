import XCTest
@testable import Handal

/// 가계부 한 줄의 설명 글자: 조각 안에서는 줄을 바꾸지 않고 " · " 뒤에서만 바꾼다
final class TransactionSubtitleTests: XCTestCase {
    private let nbsp = "\u{00A0}"

    func testPiecesStayTogether() {
        let text = TransactionRow.subtitle(detail: "12.20 · 쇼핑 · 국민카드", badge: "할부 4/6")
        XCTAssertEqual(text, "12.20" + nbsp + "· 쇼핑" + nbsp + "· 국민카드" + nbsp + "· 할부" + nbsp + "4/6")
    }

    func testOnlyOnePart() {
        XCTAssertEqual(TransactionRow.subtitle(detail: "카페 · 신한 체크", badge: ""), "카페" + nbsp + "· 신한" + nbsp + "체크")
        XCTAssertEqual(TransactionRow.subtitle(detail: "", badge: "고정"), "고정")
        XCTAssertEqual(TransactionRow.subtitle(detail: "", badge: ""), "")
    }
}
