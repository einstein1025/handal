import XCTest
@testable import Handal

final class KoreanHolidaysTests: XCTestCase {
    private func days(named name: String, in year: Int) -> [DayKey] {
        KoreanHolidays.holidays(in: year)
            .filter { $0.name == name }
            .map { $0.day }
            .sorted()
    }

    private func substitutes(in year: Int) -> Set<DayKey> {
        Set(KoreanHolidays.holidays(in: year).filter { $0.isSubstitute }.map { $0.day })
    }

    // MARK: - 2025

    func test2025Seollal() {
        XCTAssertEqual(days(named: "설날", in: 2025), [
            TestDates.day(2025, 1, 28),
            TestDates.day(2025, 1, 29),
            TestDates.day(2025, 1, 30),
        ])
    }

    func test2025Substitutes() {
        XCTAssertEqual(substitutes(in: 2025), [
            TestDates.day(2025, 3, 3),
            TestDates.day(2025, 5, 6),
            TestDates.day(2025, 10, 8),
        ])
    }

    func test2025ChildrensDayAndBuddhasBirthdayOverlap() {
        let names = Set(KoreanHolidays.holidays(on: TestDates.day(2025, 5, 5)).map { $0.name })
        XCTAssertEqual(names, ["어린이날", "부처님오신날"])
    }

    func test2025Chuseok() {
        XCTAssertEqual(days(named: "추석", in: 2025), [
            TestDates.day(2025, 10, 5),
            TestDates.day(2025, 10, 6),
            TestDates.day(2025, 10, 7),
        ])
    }

    // MARK: - 2026

    func test2026Seollal() {
        XCTAssertEqual(days(named: "설날", in: 2026), [
            TestDates.day(2026, 2, 16),
            TestDates.day(2026, 2, 17),
            TestDates.day(2026, 2, 18),
        ])
    }

    func test2026Substitutes() {
        XCTAssertEqual(substitutes(in: 2026), [
            TestDates.day(2026, 3, 2),
            TestDates.day(2026, 5, 25),
            TestDates.day(2026, 8, 17),
            TestDates.day(2026, 10, 5),
        ])
    }

    func test2026BuddhasBirthday() {
        XCTAssertEqual(days(named: "부처님오신날", in: 2026), [TestDates.day(2026, 5, 24)])
    }

    func test2026Chuseok() {
        XCTAssertEqual(days(named: "추석", in: 2026), [
            TestDates.day(2026, 9, 24),
            TestDates.day(2026, 9, 25),
            TestDates.day(2026, 9, 26),
        ])
    }

    // MARK: - 2027

    func test2027Seollal() {
        XCTAssertEqual(days(named: "설날", in: 2027), [
            TestDates.day(2027, 2, 6),
            TestDates.day(2027, 2, 7),
            TestDates.day(2027, 2, 8),
        ])
    }

    func test2027Substitutes() {
        XCTAssertEqual(substitutes(in: 2027), [
            TestDates.day(2027, 2, 9),
            TestDates.day(2027, 8, 16),
            TestDates.day(2027, 10, 4),
            TestDates.day(2027, 10, 11),
            TestDates.day(2027, 12, 27),
        ])
    }

    func test2027BuddhasBirthday() {
        XCTAssertEqual(days(named: "부처님오신날", in: 2027), [TestDates.day(2027, 5, 13)])
    }

    func test2027Chuseok() {
        XCTAssertEqual(days(named: "추석", in: 2027), [
            TestDates.day(2027, 9, 14),
            TestDates.day(2027, 9, 15),
            TestDates.day(2027, 9, 16),
        ])
    }

    // MARK: - 고정 공휴일 / 조회

    func testFixedSolarHolidays() {
        let holidays = KoreanHolidays.holidays(in: 2026)
        let fixed: [(String, DayKey)] = [
            ("신정", TestDates.day(2026, 1, 1)),
            ("삼일절", TestDates.day(2026, 3, 1)),
            ("어린이날", TestDates.day(2026, 5, 5)),
            ("현충일", TestDates.day(2026, 6, 6)),
            ("광복절", TestDates.day(2026, 8, 15)),
            ("개천절", TestDates.day(2026, 10, 3)),
            ("한글날", TestDates.day(2026, 10, 9)),
            ("성탄절", TestDates.day(2026, 12, 25)),
        ]
        for (name, day) in fixed {
            XCTAssertTrue(holidays.contains { $0.name == name && $0.day == day }, "\(name) \(day)")
        }
        // 날짜순 정렬
        let sortedDays = holidays.map { $0.day }
        XCTAssertEqual(sortedDays, sortedDays.sorted())
    }

    func testSubstituteHolidayName() {
        let substitute = KoreanHolidays.holidays(on: TestDates.day(2026, 3, 2))
        XCTAssertEqual(substitute.count, 1)
        XCTAssertEqual(substitute.first?.name, "대체공휴일")
        XCTAssertEqual(substitute.first?.isSubstitute, true)
    }

    func testHolidaysByDayInMonth() {
        let december = KoreanHolidays.holidaysByDay(in: TestDates.month(2026, 12))
        XCTAssertEqual(Array(december.keys), [TestDates.day(2026, 12, 25)])
        XCTAssertEqual(december[TestDates.day(2026, 12, 25)]?.first?.name, "성탄절")

        let october = KoreanHolidays.holidaysByDay(in: TestDates.month(2026, 10))
        XCTAssertEqual(Set(october.keys), [
            TestDates.day(2026, 10, 3),
            TestDates.day(2026, 10, 5),
            TestDates.day(2026, 10, 9),
        ])

        XCTAssertTrue(KoreanHolidays.holidaysByDay(in: TestDates.month(2026, 11)).isEmpty)
    }

    func testIsHoliday() {
        XCTAssertTrue(KoreanHolidays.isHoliday(TestDates.day(2026, 12, 25)))
        XCTAssertTrue(KoreanHolidays.isHoliday(TestDates.day(2026, 9, 25)))
        XCTAssertFalse(KoreanHolidays.isHoliday(TestDates.day(2026, 12, 24)))
        XCTAssertFalse(KoreanHolidays.isHoliday(TestDates.day(2026, 12, 4)))
    }
}
