import XCTest
@testable import Handal

/// 테스트용 날짜 도우미. 항상 Calendar.app 으로 만들어 기기 시간대와 상관없이 같은 결과가 나온다.
enum TestDates {
    static var calendar: Calendar { Calendar.app }

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
        return calendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
    }

    static func day(_ year: Int, _ month: Int, _ day: Int) -> DayKey {
        DayKey(year: year, month: month, day: day)
    }

    static func month(_ year: Int, _ month: Int) -> MonthKey {
        MonthKey(year: year, month: month)
    }

    /// 소수점 없는 고정 시각 (Codable 왕복 비교용)
    static let fixedCreatedAt = Date(timeIntervalSince1970: 1_780_000_000)
}

/// 테스트 데이터 만들기
enum TestFactory {
    static func expense(
        _ amount: Won,
        on date: Date,
        title: String = "",
        category: UUID? = nil,
        payment: UUID? = nil,
        installment: Installment? = nil
    ) -> TransactionRecord {
        TransactionRecord(
            kind: .expense,
            amount: amount,
            title: title,
            date: date,
            categoryID: category,
            paymentMethodID: payment,
            installment: installment,
            createdAt: TestDates.fixedCreatedAt,
            updatedAt: TestDates.fixedCreatedAt
        )
    }

    static func income(_ amount: Won, on date: Date, title: String = "", category: UUID? = nil) -> TransactionRecord {
        TransactionRecord(
            kind: .income,
            amount: amount,
            title: title,
            date: date,
            categoryID: category,
            createdAt: TestDates.fixedCreatedAt,
            updatedAt: TestDates.fixedCreatedAt
        )
    }

    static func rule(
        kind: TransactionKind = .expense,
        title: String = "넷플릭스",
        amount: Won = 17_000,
        day: Int,
        start: MonthKey,
        end: MonthKey? = nil,
        isActive: Bool = true,
        skipped: Set<MonthKey> = [],
        payment: UUID? = nil
    ) -> RecurringRule {
        RecurringRule(
            kind: kind,
            title: title,
            amount: amount,
            paymentMethodID: payment,
            dayOfMonth: day,
            startMonth: start,
            endMonth: end,
            isActive: isActive,
            skippedMonths: skipped,
            createdAt: TestDates.fixedCreatedAt
        )
    }

    static func event(
        _ title: String,
        start: Date,
        end: Date,
        allDay: Bool = false,
        repeatRule: EventRepeat = .none,
        repeatEnd: Date? = nil,
        excluded: Set<DayKey> = [],
        location: String = ""
    ) -> CalendarEvent {
        CalendarEvent(
            title: title,
            start: start,
            end: end,
            isAllDay: allDay,
            location: location,
            repeatRule: repeatRule,
            repeatEnd: repeatEnd,
            excludedDays: excluded,
            createdAt: TestDates.fixedCreatedAt
        )
    }

    /// 기본 카테고리 + 현금만 있는 데이터 (현금의 생성 시각도 고정)
    static func baseData() -> AppData {
        var data = AppData()
        var cash = DefaultData.cashMethod
        cash.createdAt = TestDates.fixedCreatedAt
        data.paymentMethods = [cash]
        data.categories = DefaultData.makeCategories()
        return data
    }

    /// 테스트마다 새 임시 폴더
    static func makeTemporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("HandalTests-\(UUID().uuidString)", isDirectory: true)
    }
}
