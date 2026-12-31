import XCTest
@testable import Handal

final class CodableTests: XCTestCase {
    /// 모든 필드를 기본값이 아닌 값으로 채운 데이터. 날짜는 모두 초 단위(ISO 8601 왕복에서 손실 없음).
    private func makeFullData() -> AppData {
        let fixed = TestDates.fixedCreatedAt
        let cardID = UUID()
        let foodID = UUID()
        let salaryID = UUID()
        let ruleID = UUID()

        var cash = DefaultData.cashMethod
        cash.createdAt = fixed

        let card = PaymentMethod(
            id: cardID,
            name: "국민카드",
            kind: .credit,
            color: .orange,
            lastDigits: "1234",
            monthlyTarget: 300_000,
            memo: "주유 할인",
            isArchived: true,
            sortOrder: 3,
            createdAt: fixed
        )

        let food = LedgerCategory(id: foodID, kind: .expense, name: "식비", symbol: "fork.knife", color: .orange, sortOrder: 2, isArchived: true)
        let salary = LedgerCategory(id: salaryID, kind: .income, name: "월급", symbol: "banknote.fill", color: .blue, sortOrder: 0, isArchived: false)

        var installment = Installment(months: 6)
        installment.isInterestFree = false
        installment.totalFee = 12_000
        installment.paidOffMonth = TestDates.month(2027, 2)

        let event = CalendarEvent(
            title: "스터디",
            start: TestDates.date(2026, 12, 1, 20),
            end: TestDates.date(2026, 12, 1, 22),
            isAllDay: false,
            color: .purple,
            location: "강남역",
            note: "3장까지",
            repeatRule: .weekly,
            repeatEnd: TestDates.date(2027, 3, 1, 0),
            excludedDays: [TestDates.day(2026, 12, 8), TestDates.day(2026, 12, 22)],
            alert: .minutes30,
            createdAt: fixed
        )
        let trip = CalendarEvent(
            title: "제주 여행",
            start: TestDates.date(2026, 12, 30, 0),
            end: TestDates.date(2027, 1, 1, 0),
            isAllDay: true,
            color: .teal,
            alert: .day1,
            createdAt: fixed
        )

        let plain = TransactionRecord(
            kind: .expense,
            amount: 12_500,
            title: "김밥천국",
            date: TestDates.date(2026, 12, 3, 12, 30),
            categoryID: foodID,
            paymentMethodID: cardID,
            note: "점심",
            eventLink: EventLink(eventID: event.id, day: TestDates.day(2026, 12, 1)),
            createdAt: fixed,
            updatedAt: fixed.addingTimeInterval(60)
        )
        let laptop = TransactionRecord(
            kind: .expense,
            amount: 1_290_000,
            title: "노트북",
            date: TestDates.date(2026, 11, 20, 15),
            categoryID: foodID,
            paymentMethodID: cardID,
            installment: installment,
            eventLink: EventLink(eventID: trip.id),
            createdAt: fixed,
            updatedAt: fixed
        )
        let recurringRecord = TransactionRecord(
            kind: .expense,
            amount: 17_000,
            title: "넷플릭스",
            date: TestDates.date(2026, 11, 5, 9),
            recurringRuleID: ruleID,
            recurringMonth: TestDates.month(2026, 11),
            createdAt: fixed,
            updatedAt: fixed
        )
        let income = TransactionRecord(
            kind: .income,
            amount: 3_000_000,
            title: "12월 월급",
            date: TestDates.date(2026, 12, 25, 9),
            categoryID: salaryID,
            createdAt: fixed,
            updatedAt: fixed
        )

        let rule = RecurringRule(
            id: ruleID,
            kind: .expense,
            title: "넷플릭스",
            amount: 17_000,
            categoryID: foodID,
            paymentMethodID: cardID,
            dayOfMonth: 5,
            startMonth: TestDates.month(2026, 9),
            endMonth: TestDates.month(2027, 8),
            isActive: false,
            skippedMonths: [TestDates.month(2026, 10)],
            remindDayBefore: false,
            note: "프리미엄",
            createdAt: fixed
        )

        var settings = AppSettings()
        settings.defaultMonthlyBudget = 1_000_000
        settings.budgetOverrides = ["2026-12": 1_500_000]
        settings.weekStartsOnMonday = true
        settings.appearance = .dark
        settings.calendarStyle = .stack
        settings.showAmountsInCalendar = false
        settings.showEventNamesInCalendar = true
        settings.showHolidays = false
        settings.appLockEnabled = true
        settings.hideAmountsInWidgets = true
        settings.budgetAlertsEnabled = false
        settings.recurringRemindersEnabled = false
        settings.defaultEventAlert = .hour1
        settings.hasCompletedOnboarding = true
        settings.budgetAlertMarks = ["2026-12": 80]

        var data = AppData()
        data.transactions = [plain, laptop, recurringRecord, income]
        data.events = [event, trip]
        data.paymentMethods = [cash, card]
        data.categories = [food, salary] + DefaultData.makeCategories()
        data.recurringRules = [rule]
        data.settings = settings
        return data
    }

    // MARK: - 왕복

    func testFullAppDataRoundTrip() throws {
        let original = makeFullData()
        let encoded = try DataFileStore.encode(original)
        let decoded = try DataFileStore.decode(encoded)

        XCTAssertEqual(decoded, original)
        XCTAssertEqual(decoded.transactions, original.transactions)
        XCTAssertEqual(decoded.events, original.events)
        XCTAssertEqual(decoded.paymentMethods, original.paymentMethods)
        XCTAssertEqual(decoded.categories, original.categories)
        XCTAssertEqual(decoded.recurringRules, original.recurringRules)
        XCTAssertEqual(decoded.settings, original.settings)

        // 예쁘게 출력한 백업 형식도 같은 값으로 돌아온다
        let pretty = try DataFileStore.encode(original, pretty: true)
        XCTAssertEqual(try DataFileStore.decode(pretty), original)
    }

    func testKeysAndDatesAreStoredAsStrings() throws {
        let encoded = try DataFileStore.encode(makeFullData())
        let json = String(decoding: encoded, as: UTF8.self)
        XCTAssertTrue(json.contains("\"recurringMonth\":\"2026-11\""))
        XCTAssertTrue(json.contains("\"paidOffMonth\":\"2027-02\""))
        XCTAssertTrue(json.contains("\"startMonth\":\"2026-09\""))
        XCTAssertTrue(json.contains("\"schemaVersion\":1"))
        XCTAssertTrue(json.contains("\"repeatRule\":\"weekly\""))
        XCTAssertTrue(json.contains("\"calendarStyle\":\"stack\""))
        XCTAssertTrue(json.contains("\"day\":\"2026-12-01\""))
        XCTAssertTrue(json.contains("\"budgetOverrides\":{\"2026-12\":1500000}"))
        // ISO 8601 날짜 (Z 로 끝나는 문자열)
        XCTAssertTrue(json.contains("\"createdAt\":\"20"))
    }

    // MARK: - 기본값으로 채우기

    func testEmptyObjectDecodesToDefaults() throws {
        let decoded = try DataFileStore.decode(Data("{}".utf8))
        XCTAssertEqual(decoded, AppData())
        XCTAssertEqual(decoded.schemaVersion, AppData.currentSchemaVersion)
        XCTAssertEqual(decoded.settings, AppSettings())
    }

    func testMissingKeysFallBackToDefaults() throws {
        let json = """
        {
          "transactions": [
            { "id": "11111111-1111-1111-1111-111111111111", "amount": 5000, "date": "2026-12-04T03:00:00Z" }
          ],
          "paymentMethods": [
            { "id": "22222222-2222-2222-2222-222222222222", "name": "신한카드" }
          ],
          "categories": [
            { "id": "33333333-3333-3333-3333-333333333333", "name": "간식" }
          ],
          "recurringRules": [
            { "id": "44444444-4444-4444-4444-444444444444", "title": "통신비", "amount": 55000, "startMonth": "2026-10" }
          ],
          "settings": { "defaultMonthlyBudget": 500000, "weekStartsOnMonday": true }
        }
        """
        let decoded = try DataFileStore.decode(Data(json.utf8))

        let transaction = try XCTUnwrap(decoded.transactions.first)
        XCTAssertEqual(transaction.kind, .expense)
        XCTAssertEqual(transaction.amount, 5000)
        XCTAssertEqual(transaction.title, "")
        XCTAssertEqual(transaction.note, "")
        XCTAssertNil(transaction.categoryID)
        XCTAssertNil(transaction.paymentMethodID)
        XCTAssertNil(transaction.installment)
        XCTAssertNil(transaction.recurringRuleID)
        XCTAssertNil(transaction.recurringMonth)
        XCTAssertNil(transaction.eventLink)
        XCTAssertEqual(transaction.date, ISO8601DateFormatter().date(from: "2026-12-04T03:00:00Z"))

        let method = try XCTUnwrap(decoded.paymentMethods.first)
        XCTAssertEqual(method.name, "신한카드")
        XCTAssertEqual(method.kind, .credit)
        XCTAssertEqual(method.color, .blue)
        XCTAssertEqual(method.lastDigits, "")
        XCTAssertNil(method.monthlyTarget)
        XCTAssertFalse(method.isArchived)
        XCTAssertEqual(method.sortOrder, 0)

        let category = try XCTUnwrap(decoded.categories.first)
        XCTAssertEqual(category.kind, .expense)
        XCTAssertEqual(category.symbol, "ellipsis.circle.fill")
        XCTAssertEqual(category.color, .gray)
        XCTAssertFalse(category.isArchived)

        let rule = try XCTUnwrap(decoded.recurringRules.first)
        XCTAssertEqual(rule.kind, .expense)
        XCTAssertEqual(rule.dayOfMonth, 1)
        XCTAssertEqual(rule.startMonth, TestDates.month(2026, 10))
        XCTAssertNil(rule.endMonth)
        XCTAssertTrue(rule.isActive)
        XCTAssertTrue(rule.skippedMonths.isEmpty)
        XCTAssertTrue(rule.remindDayBefore)

        XCTAssertEqual(decoded.settings.defaultMonthlyBudget, 500_000)
        XCTAssertTrue(decoded.settings.weekStartsOnMonday)
        // 예전 파일에는 없는 값: 밝은 화면으로 시작한다
        XCTAssertEqual(decoded.settings.appearance, .light)
        XCTAssertEqual(decoded.settings.calendarStyle, .detail)
        XCTAssertFalse(decoded.settings.showEventNamesInCalendar)
        XCTAssertFalse(decoded.settings.hasSpreadEventColors)
        XCTAssertFalse(decoded.settings.hasPlainCards)
        XCTAssertTrue(decoded.settings.showHolidays)
        XCTAssertTrue(decoded.settings.showAmountsInCalendar)
        XCTAssertTrue(decoded.settings.budgetAlertsEnabled)
        XCTAssertFalse(decoded.settings.hasCompletedOnboarding)
        XCTAssertTrue(decoded.settings.budgetOverrides.isEmpty)
        XCTAssertTrue(decoded.events.isEmpty)
        XCTAssertEqual(decoded.schemaVersion, AppData.currentSchemaVersion)
    }

    func testUnknownEnumValuesFallBack() throws {
        let json = """
        {
          "transactions": [
            { "id": "11111111-1111-1111-1111-111111111111", "kind": "refund", "amount": "abc", "date": "2026-12-04T03:00:00Z" }
          ],
          "events": [
            { "id": "55555555-5555-5555-5555-555555555555", "title": "회의", "start": "2026-12-04T01:00:00Z",
              "end": "2026-12-04T02:00:00Z", "repeatRule": "hourly", "color": "chartreuse", "alert": "whenever" }
          ],
          "paymentMethods": [
            { "id": "22222222-2222-2222-2222-222222222222", "name": "코인", "kind": "crypto" }
          ],
          "settings": { "defaultEventAlert": "sometimes", "calendarStyle": "poster" }
        }
        """
        let decoded = try DataFileStore.decode(Data(json.utf8))

        let transaction = try XCTUnwrap(decoded.transactions.first)
        XCTAssertEqual(transaction.kind, .expense)
        XCTAssertEqual(transaction.amount, 0)

        let event = try XCTUnwrap(decoded.events.first)
        XCTAssertEqual(event.repeatRule, EventRepeat.none)
        XCTAssertEqual(event.color, .blue)
        XCTAssertEqual(event.alert, EventAlert.none)
        XCTAssertEqual(event.title, "회의")

        XCTAssertEqual(decoded.paymentMethods.first?.kind, .credit)
        XCTAssertEqual(decoded.settings.defaultEventAlert, EventAlert.none)
        XCTAssertEqual(decoded.settings.calendarStyle, .detail)
    }

    /// 연결이 잘못 적혀 있으면 연결만 버리고 지출은 살린다
    func testBrokenEventLinkKeepsTheExpense() throws {
        let json = """
        {
          "transactions": [
            { "id": "11111111-1111-1111-1111-111111111111", "amount": 5000, "date": "2026-12-04T03:00:00Z",
              "eventLink": { "day": "2026-12-04" } },
            { "id": "22222222-2222-2222-2222-222222222222", "amount": 6000, "date": "2026-12-04T03:00:00Z",
              "eventLink": "여행" },
            { "id": "33333333-3333-3333-3333-333333333333", "amount": 7000, "date": "2026-12-04T03:00:00Z",
              "eventLink": { "eventID": "44444444-4444-4444-4444-444444444444", "day": "언젠가" } }
          ]
        }
        """
        let decoded = try DataFileStore.decode(Data(json.utf8))
        XCTAssertEqual(decoded.transactions.map(\.amount), [5_000, 6_000, 7_000])
        XCTAssertNil(decoded.transactions[0].eventLink)
        XCTAssertNil(decoded.transactions[1].eventLink)
        let link = try XCTUnwrap(decoded.transactions[2].eventLink)
        XCTAssertEqual(link.eventID.uuidString, "44444444-4444-4444-4444-444444444444")
        XCTAssertNil(link.day)
    }

    func testEventMissingEndUsesStart() throws {
        let json = """
        {
          "events": [
            { "id": "55555555-5555-5555-5555-555555555555", "title": "기념일", "start": "2026-12-04T01:00:00Z", "isAllDay": true,
              "excludedDays": ["2026-12-11"] }
          ]
        }
        """
        let decoded = try DataFileStore.decode(Data(json.utf8))
        let event = try XCTUnwrap(decoded.events.first)
        XCTAssertEqual(event.end, event.start)
        XCTAssertTrue(event.isAllDay)
        XCTAssertEqual(event.excludedDays, [TestDates.day(2026, 12, 11)])
        XCTAssertNil(event.repeatEnd)
        XCTAssertEqual(event.location, "")
    }

    func testNestedInstallmentDefaults() throws {
        let json = """
        {
          "transactions": [
            { "id": "11111111-1111-1111-1111-111111111111", "amount": 300000, "date": "2026-12-04T03:00:00Z",
              "installment": { "months": 6 } }
          ]
        }
        """
        let decoded = try DataFileStore.decode(Data(json.utf8))
        let installment = try XCTUnwrap(decoded.transactions.first?.installment)
        XCTAssertEqual(installment.months, 6)
        XCTAssertTrue(installment.isInterestFree)
        XCTAssertEqual(installment.totalFee, 0)
        XCTAssertNil(installment.paidOffMonth)
        XCTAssertEqual(decoded.transactions.first?.isInstallment, true)
    }

    func testFractionalSecondsAreDroppedOnSave() throws {
        // 저장 형식은 초 단위. 소수점 있는 시각은 초 단위로 저장되며 다시 읽을 수 있어야 한다.
        var data = AppData()
        data.transactions = [
            TransactionRecord(
                kind: .expense,
                amount: 1_000,
                date: Date(timeIntervalSince1970: 1_780_000_000.75),
                createdAt: TestDates.fixedCreatedAt,
                updatedAt: TestDates.fixedCreatedAt
            ),
        ]
        let decoded = try DataFileStore.decode(DataFileStore.encode(data))
        let date = try XCTUnwrap(decoded.transactions.first?.date)
        XCTAssertEqual(date.timeIntervalSince1970, 1_780_000_000, accuracy: 1)
    }
}
