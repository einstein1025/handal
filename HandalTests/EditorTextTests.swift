import XCTest
@testable import Handal

/// 제목 입력칸(여러 줄로 보이는 TextField)에 줄바꿈이 들어왔을 때 한 줄로 고치는 규칙
final class EditorTextTests: XCTestCase {
    func testNoNewlineNeedsNoFix() {
        XCTAssertNil(EditorDefaults.singleLine(old: "치과", new: "치과 예약"))
    }

    func testReturnKeyAtEndIsTreatedAsReturn() {
        let fixed = EditorDefaults.singleLine(old: "치과 예약", new: "치과 예약\n")
        XCTAssertEqual(fixed?.text, "치과 예약")
        XCTAssertEqual(fixed?.isReturn, true)
    }

    func testReturnKeyInMiddleKeepsOriginalText() {
        let fixed = EditorDefaults.singleLine(old: "치과 예약", new: "치과\n 예약")
        XCTAssertEqual(fixed?.text, "치과 예약")
        XCTAssertEqual(fixed?.isReturn, true)
    }

    func testReturnWithAutocorrectionKeepsCorrectedText() {
        // 리턴과 같은 순간에 자동 고침이 적용되면 고친 글과 줄바꿈이 함께 들어온다
        let fixed = EditorDefaults.singleLine(old: "Starbcks", new: "Starbucks\n")
        XCTAssertEqual(fixed?.text, "Starbucks")
        XCTAssertEqual(fixed?.isReturn, true)
    }

    func testPastedLinesAreJoinedWithSpaces() {
        let fixed = EditorDefaults.singleLine(old: "", new: "제주 여행\n  렌터카 픽업 \r\n\n우도")
        XCTAssertEqual(fixed?.text, "제주 여행 렌터카 픽업 우도")
        XCTAssertEqual(fixed?.isReturn, false)
    }
}
