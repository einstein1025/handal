import XCTest
@testable import Handal

final class CalendarKeysTests: XCTestCase {
    // MARK: - MonthKey

    func testMonthKeyNormalizesOutOfRangeMonths() {
        XCTAssertEqual(MonthKey(year: 2026, month: 13), TestDates.month(2027, 1))
        XCTAssertEqual(MonthKey(year: 2026, month: 0), TestDates.month(2025, 12))
        XCTAssertEqual(MonthKey(year: 2026, month: -11), TestDates.month(2025, 1))
        XCTAssertEqual(MonthKey(year: 2026, month: 25), TestDates.month(2028, 1))

        let normalized = MonthKey(year: 2026, month: 13)
        XCTAssertEqual(normalized.year, 2027)
        XCTAssertEqual(normalized.month, 1)
    }

    func testMonthKeyArithmetic() {
        let december = TestDates.month(2026, 12)
        XCTAssertEqual(december.next, TestDates.month(2027, 1))
        XCTAssertEqual(december.previous, TestDates.month(2026, 11))
        XCTAssertEqual(december.adding(months: -12), TestDates.month(2025, 12))
        XCTAssertEqual(december.adding(months: 14), TestDates.month(2028, 2))
        XCTAssertEqual(december.months(to: TestDates.month(2027, 3)), 3)
        XCTAssertEqual(TestDates.month(2027, 3).months(to: december), -3)
        XCTAssertEqual(MonthKey(index: december.index), december)
    }

    func testMonthKeyRange() {
        let range = MonthKey.range(from: TestDates.month(2026, 11), through: TestDates.month(2027, 2))
        XCTAssertEqual(range, [
            TestDates.month(2026, 11),
            TestDates.month(2026, 12),
            TestDates.month(2027, 1),
            TestDates.month(2027, 2),
        ])
        XCTAssertEqual(MonthKey.range(from: TestDates.month(2026, 12), through: TestDates.month(2026, 12)).count, 1)
        XCTAssertTrue(MonthKey.range(from: TestDates.month(2027, 1), through: TestDates.month(2026, 12)).isEmpty)
    }

    func testNumberOfDays() {
        XCTAssertEqual(TestDates.month(2026, 2).numberOfDays(), 28)
        XCTAssertEqual(TestDates.month(2028, 2).numberOfDays(), 29)
        XCTAssertEqual(TestDates.month(2026, 4).numberOfDays(), 30)
        XCTAssertEqual(TestDates.month(2026, 12).numberOfDays(), 31)
        XCTAssertEqual(TestDates.month(2026, 12).days().count, 31)
    }

    func testDayClamping() {
        let february = TestDates.month(2026, 2)
        XCTAssertEqual(february.day(31), TestDates.day(2026, 2, 28))
        XCTAssertEqual(february.day(0), TestDates.day(2026, 2, 1))
        XCTAssertEqual(february.date(day: 31), TestDates.date(2026, 2, 28, 0))
        XCTAssertEqual(TestDates.month(2028, 2).day(30), TestDates.day(2028, 2, 29))
    }

    func testMonthBoundaries() {
        let december = TestDates.month(2026, 12)
        XCTAssertEqual(december.firstDay(), TestDates.date(2026, 12, 1, 0))
        XCTAssertEqual(december.endDate(), TestDates.date(2027, 1, 1, 0))
        XCTAssertTrue(december.contains(TestDates.date(2026, 12, 31, 23, 59)))
        XCTAssertFalse(december.contains(TestDates.date(2027, 1, 1, 0)))
        XCTAssertTrue(december.contains(TestDates.day(2026, 12, 4)))
        XCTAssertFalse(december.contains(TestDates.day(2025, 12, 4)))
        XCTAssertEqual(MonthKey(date: TestDates.date(2026, 12, 4, 23, 59)), december)
    }

    func testMonthKeyStringParsing() {
        XCTAssertEqual(MonthKey(string: "2026-12"), TestDates.month(2026, 12))
        XCTAssertEqual(MonthKey(string: "2026-01"), TestDates.month(2026, 1))
        XCTAssertNil(MonthKey(string: "2026-13"))
        XCTAssertNil(MonthKey(string: "2026-00"))
        XCTAssertNil(MonthKey(string: "2026"))
        XCTAssertNil(MonthKey(string: "abcd-ef"))
        XCTAssertNil(MonthKey(string: ""))
    }

    func testMonthKeyDescription() {
        XCTAssertEqual(TestDates.month(2026, 3).description, "2026-03")
        XCTAssertEqual(TestDates.month(2026, 12).description, "2026-12")
        XCTAssertEqual(TestDates.month(2026, 12).id, "2026-12")
    }

    func testMonthKeyComparable() {
        XCTAssertLessThan(TestDates.month(2026, 12), TestDates.month(2027, 1))
        XCTAssertLessThan(TestDates.month(2026, 2), TestDates.month(2026, 11))
        let sorted = [TestDates.month(2027, 1), TestDates.month(2025, 5), TestDates.month(2026, 12)].sorted()
        XCTAssertEqual(sorted, [TestDates.month(2025, 5), TestDates.month(2026, 12), TestDates.month(2027, 1)])
    }

    // MARK: - DayKey

    func testDayKeyAddingAcrossBoundaries() {
        XCTAssertEqual(TestDates.day(2026, 12, 31).adding(days: 1), TestDates.day(2027, 1, 1))
        XCTAssertEqual(TestDates.day(2027, 1, 1).adding(days: -1), TestDates.day(2026, 12, 31))
        XCTAssertEqual(TestDates.day(2026, 2, 28).adding(days: 1), TestDates.day(2026, 3, 1))
        XCTAssertEqual(TestDates.day(2028, 2, 28).adding(days: 1), TestDates.day(2028, 2, 29))
        XCTAssertEqual(TestDates.day(2026, 12, 4).adding(days: 30), TestDates.day(2027, 1, 3))
        XCTAssertEqual(TestDates.day(2026, 12, 4).adding(days: 0), TestDates.day(2026, 12, 4))
    }

    func testDayKeyWeekday() {
        XCTAssertEqual(TestDates.day(2026, 12, 4).weekday(), 6)
        XCTAssertEqual(TestDates.day(2026, 3, 1).weekday(), 1)
        XCTAssertEqual(TestDates.day(2026, 12, 5).weekday(), 7)
    }

    func testDayKeyDistance() {
        XCTAssertEqual(TestDates.day(2026, 12, 1).days(to: TestDates.day(2026, 12, 25)), 24)
        XCTAssertEqual(TestDates.day(2026, 12, 25).days(to: TestDates.day(2027, 1, 1)), 7)
        XCTAssertEqual(TestDates.day(2027, 1, 1).days(to: TestDates.day(2026, 12, 25)), -7)
        XCTAssertEqual(TestDates.day(2028, 2, 1).days(to: TestDates.day(2028, 3, 1)), 29)
    }

    func testDayKeyComparableAndMonth() {
        XCTAssertLessThan(TestDates.day(2026, 12, 31), TestDates.day(2027, 1, 1))
        XCTAssertLessThan(TestDates.day(2026, 2, 28), TestDates.day(2026, 3, 1))
        XCTAssertLessThan(TestDates.day(2026, 12, 4), TestDates.day(2026, 12, 5))
        XCTAssertEqual(TestDates.day(2026, 12, 4).monthKey, TestDates.month(2026, 12))
    }

    func testDayKeyFromDate() {
        XCTAssertEqual(DayKey(date: TestDates.date(2026, 12, 4, 0, 0)), TestDates.day(2026, 12, 4))
        XCTAssertEqual(DayKey(date: TestDates.date(2026, 12, 4, 23, 59)), TestDates.day(2026, 12, 4))
        XCTAssertEqual(TestDates.day(2026, 12, 4).date(), TestDates.date(2026, 12, 4, 0))
    }

    func testDayKeyStringParsingAndDescription() {
        XCTAssertEqual(DayKey(string: "2026-12-04"), TestDates.day(2026, 12, 4))
        XCTAssertNil(DayKey(string: "2026-12"))
        XCTAssertNil(DayKey(string: "2026-13-01"))
        XCTAssertNil(DayKey(string: "2026-12-32"))
        XCTAssertNil(DayKey(string: "hello"))
        XCTAssertEqual(TestDates.day(2026, 3, 5).description, "2026-03-05")
    }

    // MARK: - Codable

    func testKeysEncodeAsStrings() throws {
        let encoder = JSONEncoder()
        let monthData = try encoder.encode([TestDates.month(2026, 12)])
        XCTAssertEqual(String(decoding: monthData, as: UTF8.self), "[\"2026-12\"]")

        let dayData = try encoder.encode([TestDates.day(2026, 12, 4)])
        XCTAssertEqual(String(decoding: dayData, as: UTF8.self), "[\"2026-12-04\"]")

        let decoder = JSONDecoder()
        XCTAssertEqual(try decoder.decode([MonthKey].self, from: monthData), [TestDates.month(2026, 12)])
        XCTAssertEqual(try decoder.decode([DayKey].self, from: dayData), [TestDates.day(2026, 12, 4)])
    }

    func testInvalidKeyStringsFailToDecode() {
        let decoder = JSONDecoder()
        XCTAssertThrowsError(try decoder.decode([MonthKey].self, from: Data("[\"2026-13\"]".utf8)))
        XCTAssertThrowsError(try decoder.decode([DayKey].self, from: Data("[\"12/04/2026\"]".utf8)))
    }

    // MARK: - CalendarMath

    func testWeeksGridSundayStart() {
        let weeks = CalendarMath.weeks(of: TestDates.month(2026, 12), weekStartsOnMonday: false)
        XCTAssertEqual(weeks.count, 5)
        XCTAssertTrue(weeks.allSatisfy { $0.count == 7 })
        XCTAssertNil(weeks[0][0])
        XCTAssertNil(weeks[0][1])
        XCTAssertEqual(weeks[0][2], TestDates.day(2026, 12, 1))
        XCTAssertEqual(weeks[4][4], TestDates.day(2026, 12, 31))
        XCTAssertNil(weeks[4][5])
        XCTAssertEqual(weeks.flatMap { $0 }.compactMap { $0 }.count, 31)
    }

    func testWeeksGridMondayStart() {
        let weeks = CalendarMath.weeks(of: TestDates.month(2026, 12), weekStartsOnMonday: true)
        XCTAssertEqual(weeks.count, 5)
        XCTAssertNil(weeks[0][0])
        XCTAssertEqual(weeks[0][1], TestDates.day(2026, 12, 1))
    }

    func testWeeksGridRowCounts() {
        let february = TestDates.month(2026, 2)
        let sundayWeeks = CalendarMath.weeks(of: february, weekStartsOnMonday: false)
        XCTAssertEqual(sundayWeeks.count, 4)
        let firstCell: DayKey? = sundayWeeks.isEmpty ? nil : sundayWeeks[0][0]
        XCTAssertEqual(firstCell, TestDates.day(2026, 2, 1))
        XCTAssertEqual(CalendarMath.weeks(of: february, weekStartsOnMonday: true).count, 5)
    }

    func testWeekdayColumns() {
        XCTAssertEqual(CalendarMath.column(ofWeekday: 1, weekStartsOnMonday: false), 0)
        XCTAssertEqual(CalendarMath.column(ofWeekday: 7, weekStartsOnMonday: false), 6)
        XCTAssertEqual(CalendarMath.column(ofWeekday: 1, weekStartsOnMonday: true), 6)
        XCTAssertEqual(CalendarMath.column(ofWeekday: 2, weekStartsOnMonday: true), 0)
        XCTAssertEqual(CalendarMath.weekdayOrder(weekStartsOnMonday: false), [1, 2, 3, 4, 5, 6, 7])
        XCTAssertEqual(CalendarMath.weekdayOrder(weekStartsOnMonday: true), [2, 3, 4, 5, 6, 7, 1])
    }

    func testCalendarMathHelpers() {
        let days = CalendarMath.days(from: TestDates.day(2026, 12, 30), through: TestDates.day(2027, 1, 2))
        XCTAssertEqual(days, [
            TestDates.day(2026, 12, 30),
            TestDates.day(2026, 12, 31),
            TestDates.day(2027, 1, 1),
            TestDates.day(2027, 1, 2),
        ])
        XCTAssertTrue(CalendarMath.days(from: TestDates.day(2027, 1, 2), through: TestDates.day(2026, 12, 30)).isEmpty)

        XCTAssertTrue(CalendarMath.isLeapYear(2028))
        XCTAssertTrue(CalendarMath.isLeapYear(2000))
        XCTAssertFalse(CalendarMath.isLeapYear(2100))
        XCTAssertFalse(CalendarMath.isLeapYear(2026))

        let combined = CalendarMath.combine(day: TestDates.day(2026, 12, 10), timeOf: TestDates.date(2026, 1, 1, 14, 35))
        XCTAssertEqual(combined, TestDates.date(2026, 12, 10, 14, 35))
        XCTAssertEqual(CalendarMath.date(on: TestDates.day(2026, 12, 10), hour: 9), TestDates.date(2026, 12, 10, 9))
    }

    func testMonthPhase() {
        let today = TestDates.day(2026, 12, 4)
        XCTAssertEqual(MonthPhase(month: TestDates.month(2026, 11), today: today), .past)
        XCTAssertEqual(MonthPhase(month: TestDates.month(2026, 12), today: today), .current)
        XCTAssertEqual(MonthPhase(month: TestDates.month(2027, 1), today: today), .future)
    }
}
