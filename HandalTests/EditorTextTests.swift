import XCTest
@testable import Handal

/// 제목 입력칸(여러 줄로 보이는 TextField)에 줄바꿈이 들어왔을 때 한 줄로 고치는 규칙
final class EditorTextTests: XCTestCase {
    private let today = DayKey(year: 2026, month: 12, day: 23)

    func testAmountQuestionNamesTheDayUnlessToday() {
        let past = DayKey(year: 2026, month: 12, day: 20)
        let nextYear = DayKey(year: 2027, month: 1, day: 3)
        XCTAssertEqual(EditorDefaults.amountQuestion(kind: .expense, day: today, today: today), "얼마를 썼나요?")
        XCTAssertEqual(EditorDefaults.amountQuestion(kind: .income, day: today, today: today), "얼마가 들어왔나요?")
        XCTAssertEqual(EditorDefaults.amountQuestion(kind: .expense, day: past, today: today), "12월 20일에 얼마를 썼나요?")
        XCTAssertEqual(
            EditorDefaults.amountQuestion(kind: .income, day: nextYear, today: today),
            "2027년 1월 3일에 얼마가 들어오나요?"
        )
    }

    func testSavedMessagesNameTheDayUnlessToday() {
        let other = DayKey(year: 2026, month: 12, day: 30)
        XCTAssertEqual(EditorDefaults.savedMessage(kind: .expense, day: today, today: today), "지출을 저장했어요")
        XCTAssertEqual(EditorDefaults.savedMessage(kind: .income, day: other, today: today), "12월 30일 수입을 저장했어요")
        XCTAssertEqual(EditorDefaults.addedEventMessage(day: today, today: today), "일정을 추가했어요")
        XCTAssertEqual(EditorDefaults.addedEventMessage(day: other, today: today), "12월 30일에 일정을 추가했어요")
    }

    func testNameOnlySuggestionsKeepTheFirstOfEachTitle() {
        func template(_ title: String, _ amount: Won) -> TransactionTemplate {
            TransactionTemplate(
                kind: .expense, title: title, amount: amount, categoryID: nil, paymentMethodID: nil,
                useCount: 1, lastUsed: Date(timeIntervalSince1970: 0)
            )
        }
        let items = [template("스타벅스", 4_500), template("김밥천국", 8_000), template("스타벅스", 6_100)]
        XCTAssertEqual(EditorDefaults.uniqueTitles(items).map(\.amount), [4_500, 8_000])
        XCTAssertTrue(EditorDefaults.uniqueTitles([]).isEmpty)
    }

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
