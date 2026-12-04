import XCTest
@testable import Handal

/// WonFormat / DateText 표기 테스트.
/// 날짜는 앱과 같은 `Calendar.app`으로 만들어서 기기 시간대와 상관없이 같은 결과가 나온다.
final class FormattingTests: XCTestCase {

    // MARK: - WonFormat.number / full / signed

    func testNumberGroupsThousands() {
        XCTAssertEqual(WonFormat.number(0), "0")
        XCTAssertEqual(WonFormat.number(999), "999")
        XCTAssertEqual(WonFormat.number(1_000), "1,000")
        XCTAssertEqual(WonFormat.number(12_000), "12,000")
        XCTAssertEqual(WonFormat.number(1_234_567), "1,234,567")
        XCTAssertEqual(WonFormat.number(999_999_999), "999,999,999")
        XCTAssertEqual(WonFormat.number(-12_000), "-12,000")
    }

    func testFullAppendsWon() {
        XCTAssertEqual(WonFormat.full(0), "0원")
        XCTAssertEqual(WonFormat.full(12_000), "12,000원")
        XCTAssertEqual(WonFormat.full(652_300), "652,300원")
        XCTAssertEqual(WonFormat.full(-5_000), "-5,000원")
    }

    func testSignedUsesKindSign() {
        XCTAssertEqual(WonFormat.signed(12_000, kind: .expense), "-12,000원")
        XCTAssertEqual(WonFormat.signed(500_000, kind: .income), "+500,000원")
        // 부호는 kind 로만 정한다 (음수가 들어와도 부호가 겹치지 않는다)
        XCTAssertEqual(WonFormat.signed(-12_000, kind: .expense), "-12,000원")
        XCTAssertEqual(WonFormat.signed(0, kind: .expense), "0원")
        XCTAssertEqual(WonFormat.signed(0, kind: .income), "0원")
    }

    // MARK: - WonFormat.compact

    func testCompactBelowTenThousandIsPlainNumber() {
        XCTAssertEqual(WonFormat.compact(0), "0")
        XCTAssertEqual(WonFormat.compact(500), "500")
        XCTAssertEqual(WonFormat.compact(8_000), "8,000")
        XCTAssertEqual(WonFormat.compact(9_999), "9,999")
    }

    func testCompactManWithOneDecimal() {
        XCTAssertEqual(WonFormat.compact(10_000), "1만")
        XCTAssertEqual(WonFormat.compact(12_000), "1.2만")
        XCTAssertEqual(WonFormat.compact(12_340), "1.2만")
        // 0.1만 단위 사사오입
        XCTAssertEqual(WonFormat.compact(15_500), "1.6만")
        XCTAssertEqual(WonFormat.compact(15_499), "1.5만")
        XCTAssertEqual(WonFormat.compact(99_999), "10만")
        XCTAssertEqual(WonFormat.compact(123_456), "12.3만")
        XCTAssertEqual(WonFormat.compact(500_000), "50만")
        XCTAssertEqual(WonFormat.compact(994_999), "99.5만")
        XCTAssertEqual(WonFormat.compact(999_999), "100만")
    }

    func testCompactManWithoutDecimal() {
        XCTAssertEqual(WonFormat.compact(1_000_000), "100만")
        XCTAssertEqual(WonFormat.compact(1_250_000), "125만")
        XCTAssertEqual(WonFormat.compact(1_254_999), "125만")
        XCTAssertEqual(WonFormat.compact(1_255_000), "126만")
        XCTAssertEqual(WonFormat.compact(12_500_000), "1,250만")
        XCTAssertEqual(WonFormat.compact(99_990_000), "9,999만")
        // 반올림해서 1억이 되면 억 표기
        XCTAssertEqual(WonFormat.compact(99_999_999), "1억")
    }

    func testCompactEok() {
        XCTAssertEqual(WonFormat.compact(100_000_000), "1억")
        XCTAssertEqual(WonFormat.compact(123_456_789), "1.2억")
        XCTAssertEqual(WonFormat.compact(150_000_000), "1.5억")
        XCTAssertEqual(WonFormat.compact(1_234_567_890), "12.3억")
        XCTAssertEqual(WonFormat.compact(1_000_000_000), "10억")
        XCTAssertEqual(WonFormat.compact(123_456_789_000), "1,234.6억")
    }

    func testCompactKeepsNegativeSign() {
        XCTAssertEqual(WonFormat.compact(-8_000), "-8,000")
        XCTAssertEqual(WonFormat.compact(-15_500), "-1.6만")
        XCTAssertEqual(WonFormat.compact(-12_500_000), "-1,250만")
        XCTAssertEqual(WonFormat.compact(-123_456_789), "-1.2억")
    }

    func testCompactSigned() {
        XCTAssertEqual(WonFormat.compactSigned(500_000, kind: .income), "+50만")
        XCTAssertEqual(WonFormat.compactSigned(12_000, kind: .expense), "-1.2만")
        XCTAssertEqual(WonFormat.compactSigned(0, kind: .income), "0")
    }

    func testCompactDoesNotCrashOnExtremes() {
        XCTAssertFalse(WonFormat.compact(Int.max).isEmpty)
        XCTAssertTrue(WonFormat.compact(Int.min).hasPrefix("-"))
    }

    // MARK: - WonFormat.koreanUnits / percent

    func testKoreanUnits() {
        XCTAssertEqual(WonFormat.koreanUnits(0), "0원")
        XCTAssertEqual(WonFormat.koreanUnits(999), "999원")
        XCTAssertEqual(WonFormat.koreanUnits(10_000), "1만원")
        XCTAssertEqual(WonFormat.koreanUnits(50_000), "5만원")
        XCTAssertEqual(WonFormat.koreanUnits(1_234_567), "123만 4,567원")
        XCTAssertEqual(WonFormat.koreanUnits(100_000_000), "1억원")
        XCTAssertEqual(WonFormat.koreanUnits(150_000_000), "1억 5,000만원")
        XCTAssertEqual(WonFormat.koreanUnits(123_456_789), "1억 2,345만 6,789원")
        XCTAssertEqual(WonFormat.koreanUnits(-30_000), "-3만원")
    }

    func testPercent() {
        XCTAssertEqual(WonFormat.percent(0), "0%")
        XCTAssertEqual(WonFormat.percent(0.654), "65%")
        XCTAssertEqual(WonFormat.percent(0.655), "66%")
        XCTAssertEqual(WonFormat.percent(1.2), "120%")
        XCTAssertEqual(WonFormat.percent(Double.nan), "0%")
        XCTAssertEqual(WonFormat.percent(Double.infinity), "0%")
    }

    // MARK: - DateText

    func testMonthTitles() {
        let month = MonthKey(year: 2026, month: 12)
        XCTAssertEqual(DateText.monthTitle(month), "2026년 12월")
        XCTAssertEqual(DateText.monthShort(month), "12월")
        XCTAssertEqual(DateText.monthTitle(month, hidingYear: 2026), "12월")
        XCTAssertEqual(DateText.monthTitle(MonthKey(year: 2027, month: 1), hidingYear: 2026), "2027년 1월")
        XCTAssertEqual(DateText.yearTitle(2026), "2026년")
    }

    func testDayTitles() {
        // 2026-12-04 는 금요일
        let day = DayKey(year: 2026, month: 12, day: 4)
        XCTAssertEqual(DateText.dayTitle(day), "12월 4일 금요일")
        XCTAssertEqual(DateText.dayShort(day), "4일 (금)")
        XCTAssertEqual(DateText.dayWithWeekday(day), "4일 금요일")
        XCTAssertEqual(DateText.monthDay(day), "12.4")
        XCTAssertEqual(DateText.monthDayLong(day), "12월 4일")
        XCTAssertEqual(DateText.fullDate(day), "2026년 12월 4일")
    }

    func testDayRange() {
        let start = DayKey(year: 2026, month: 12, day: 10)
        let end = DayKey(year: 2026, month: 12, day: 12)
        XCTAssertEqual(DateText.dayRange(from: start, to: end), "12.10 – 12.12")
        XCTAssertEqual(DateText.dayRange(from: start, to: start), "12.10")
    }

    func testWeekdaySymbols() {
        XCTAssertEqual(DateText.weekdaySymbol(1), "일")
        XCTAssertEqual(DateText.weekdaySymbol(2), "월")
        XCTAssertEqual(DateText.weekdaySymbol(6), "금")
        XCTAssertEqual(DateText.weekdaySymbol(7), "토")
        XCTAssertEqual(DateText.weekdaySymbol(0), "")
        XCTAssertEqual(DateText.weekdaySymbol(8), "")
        XCTAssertEqual((1...7).map { DateText.weekdaySymbol($0) }, ["일", "월", "화", "수", "목", "금", "토"])
        XCTAssertEqual(DateText.weekdayName(1), "일요일")
        XCTAssertEqual(DateText.weekdayName(7), "토요일")
        XCTAssertEqual(DateText.weekdayName(9), "")
    }

    func testTime() throws {
        XCTAssertEqual(DateText.time(try date(2026, 12, 4, 14, 0)), "오후 2:00")
        XCTAssertEqual(DateText.time(try date(2026, 12, 4, 9, 5)), "오전 9:05")
        XCTAssertEqual(DateText.time(try date(2026, 12, 4, 0, 0)), "오전 12:00")
        XCTAssertEqual(DateText.time(try date(2026, 12, 4, 12, 30)), "오후 12:30")
        XCTAssertEqual(DateText.time(try date(2026, 12, 4, 23, 59)), "오후 11:59")
    }

    func testTimeRange() throws {
        // 같은 오후 → 두 번째 "오후" 생략
        XCTAssertEqual(
            DateText.timeRange(start: try date(2026, 12, 4, 14, 0), end: try date(2026, 12, 4, 15, 0)),
            "오후 2:00 – 3:00"
        )
        // 오전 → 오후
        XCTAssertEqual(
            DateText.timeRange(start: try date(2026, 12, 4, 11, 0), end: try date(2026, 12, 4, 13, 0)),
            "오전 11:00 – 오후 1:00"
        )
        // 끝이 시작과 같으면 시작만
        XCTAssertEqual(
            DateText.timeRange(start: try date(2026, 12, 4, 14, 0), end: try date(2026, 12, 4, 14, 0)),
            "오후 2:00"
        )
    }

    func testRelativeDay() {
        let today = DayKey(year: 2026, month: 12, day: 4)
        XCTAssertEqual(DateText.relativeDay(today, today: today), "오늘")
        XCTAssertEqual(DateText.relativeDay(DayKey(year: 2026, month: 12, day: 5), today: today), "내일")
        XCTAssertEqual(DateText.relativeDay(DayKey(year: 2026, month: 12, day: 3), today: today), "어제")
        // 2026-12-08 은 화요일
        XCTAssertEqual(DateText.relativeDay(DayKey(year: 2026, month: 12, day: 8), today: today), "12.8 (화)")
        // 해가 바뀌어도 "내일"
        XCTAssertEqual(
            DateText.relativeDay(DayKey(year: 2027, month: 1, day: 1), today: DayKey(year: 2026, month: 12, day: 31)),
            "내일"
        )
    }

    func testRelativeStart() throws {
        let today = DayKey(year: 2026, month: 12, day: 4)
        XCTAssertEqual(
            DateText.relativeStart(try date(2026, 12, 4, 14, 0), isAllDay: false, today: today),
            "오늘 오후 2:00"
        )
        XCTAssertEqual(
            DateText.relativeStart(try date(2026, 12, 5, 0, 0), isAllDay: true, today: today),
            "내일"
        )
        XCTAssertEqual(
            DateText.relativeStart(try date(2026, 12, 8, 9, 30), isAllDay: false, today: today),
            "12.8 (화) 오전 9:30"
        )
    }

    // MARK: - Helpers

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) throws -> Date {
        let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
        return try XCTUnwrap(Calendar.app.date(from: components))
    }
}
