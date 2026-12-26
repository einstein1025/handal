import XCTest
@testable import Handal

/// 빠른 입력: 한 줄에서 날짜·금액·결제수단·카테고리를 알아내는 규칙
final class QuickEntryParserTests: XCTestCase {
    /// 2026-12-26 (토)
    private let today = TestDates.day(2026, 12, 26)
    private let dad = PaymentMethod(name: "아빠카드", kind: .credit)
    private let mine = PaymentMethod(name: "내카드", kind: .debit)
    private let bank = PaymentMethod(name: "KB국민 톡톡", kind: .credit)
    private let categories = DefaultData.makeCategories()

    private func context(memory: QuickEntryMemory = QuickEntryMemory(), defaultDay: DayKey? = nil) -> QuickEntryParser.Context {
        QuickEntryParser.Context(
            today: today,
            defaultDay: defaultDay ?? today,
            calendar: TestDates.calendar,
            methods: [DefaultData.cashMethod, dad, mine, bank],
            categories: categories,
            memory: memory,
            defaultMethodID: mine.id
        )
    }

    private func parse(_ line: String, memory: QuickEntryMemory = QuickEntryMemory()) throws -> QuickEntryItem {
        try XCTUnwrap(QuickEntryParser.item(from: line, context: context(memory: memory)), line)
    }

    private func categoryName(_ item: QuickEntryItem) -> String? {
        categories.first { $0.id == item.categoryID }?.name
    }

    // MARK: - 사용자가 말한 그대로

    func testUserExamples() throws {
        let first = try parse("오늘 점심 12000원 아빠카드")
        XCTAssertEqual(first.title, "점심")
        XCTAssertEqual(first.amount, 12_000)
        XCTAssertEqual(first.kind, .expense)
        XCTAssertEqual(first.day, today)
        XCTAssertEqual(first.paymentMethodID, dad.id)
        XCTAssertEqual(categoryName(first), "식비")

        let second = try parse("오늘 점심 12000원 내카드")
        XCTAssertEqual(second.paymentMethodID, mine.id)
    }

    // MARK: - 금액

    func testAmounts() throws {
        let cases: [(String, Won?, String)] = [
            ("어제 택시 18,000", 18_000, "택시"),
            ("점심12000아빠카드", 12_000, "점심"),
            ("1.2만 치킨", 12_000, "치킨"),
            ("치킨 2만 3천", 23_000, "치킨"),
            ("치킨 2만3000원", 23_000, "치킨"),
            ("저녁 3만5천원", 35_000, "저녁"),
            ("커피 4천5백원", 4_500, "커피"),
            ("점심 만이천원", 12_000, "점심"),
            ("점심 만 2천원", 12_000, "점심"),
            ("점심 만원", 10_000, "점심"),
            ("간식 오천원", 5_000, "간식"),
            ("월급 250만", 2_500_000, "월급"),
            ("피자 -23000원", 23_000, "피자"),
            ("12000원 정도 점심", 12_000, "점심"),
            ("12000", 12_000, ""),
            ("99999999999 이상함", nil, "99999999999 이상함"),
            ("점심 12", nil, "점심 12"),
            ("점심", nil, "점심"),
        ]
        for (line, amount, title) in cases {
            let item = try parse(line)
            XCTAssertEqual(item.amount, amount, line)
            XCTAssertEqual(item.title, title, line)
        }
    }

    /// 개수·시각·이름에 든 숫자는 금액이 아니다
    func testOtherNumbersStayInTitle() throws {
        let cases: [(String, Won, String)] = [
            ("커피 4500 2잔", 4_500, "커피 2잔"),
            ("GS25 3200", 3_200, "GS25"),
            ("배스킨라빈스31 8000", 8_000, "배스킨라빈스31"),
            ("7시 영화 14000원", 14_000, "7시 영화"),
            ("2026년 달력 9000", 9_000, "2026년 달력"),
            ("1588 대리 20000", 20_000, "1588 대리"),
            ("만보기 15000", 15_000, "만보기"),
            ("천안 기차 9,500원", 9_500, "천안 기차"),
        ]
        for (line, amount, title) in cases {
            let item = try parse(line)
            XCTAssertEqual(item.amount, amount, line)
            XCTAssertEqual(item.title, title, line)
        }
    }

    func testKoreanNumber() {
        XCTAssertEqual(QuickEntryParser.koreanNumber("만"), 10_000)
        XCTAssertEqual(QuickEntryParser.koreanNumber("삼만 오천"), 35_000)
        XCTAssertEqual(QuickEntryParser.koreanNumber("십이만 삼천사백"), 123_400)
    }

    // MARK: - 날짜

    func testDays() throws {
        let cases: [(String, DayKey, String)] = [
            ("어제 택시 18000", TestDates.day(2026, 12, 25), "택시"),
            ("그저께 책 15000", TestDates.day(2026, 12, 24), "책"),
            ("내일 영화 15000", TestDates.day(2026, 12, 27), "영화"),
            ("오늘점심 9000", today, "점심"),
            ("오늘의집 의자 89000", today, "오늘의집 의자"),
            ("12월 3일 저녁 35000", TestDates.day(2026, 12, 3), "저녁"),
            ("12/3 영화 14000", TestDates.day(2026, 12, 3), "영화"),
            ("12.3 영화 14000", TestDates.day(2026, 12, 3), "영화"),
            ("2026-11-30 영화 14000", TestDates.day(2026, 11, 30), "영화"),
            // 해를 안 적으면 가까운 쪽
            ("1월 3일 숙소 120000", TestDates.day(2027, 1, 3), "숙소"),
            ("25일 월세 50만원", TestDates.day(2026, 12, 25), "월세"),
            ("3일 전 책 15000", TestDates.day(2026, 12, 23), "책"),
            ("금요일 회식 45000", TestDates.day(2026, 12, 25), "회식"),
            ("토요일 회식 45000", today, "회식"),
            ("지난주 금요일 회식 45000", TestDates.day(2026, 12, 18), "회식"),
            // 없는 날짜는 건드리지 않는다
            ("13/40 영화 14000", today, "13/40 영화"),
        ]
        for (line, day, title) in cases {
            let item = try parse(line)
            XCTAssertEqual(item.day, day, line)
            XCTAssertEqual(item.title, title, line)
        }
    }

    func testDefaultDayIsUsedWithoutDate() throws {
        let other = TestDates.day(2026, 12, 10)
        let item = try XCTUnwrap(QuickEntryParser.item(from: "점심 9000", context: context(defaultDay: other)))
        XCTAssertEqual(item.day, other)
        let dated = try XCTUnwrap(QuickEntryParser.item(from: "오늘 점심 9000", context: context(defaultDay: other)))
        XCTAssertEqual(dated.day, today)
    }

    // MARK: - 결제수단

    func testPaymentMethods() throws {
        let cases: [(String, UUID, String)] = [
            ("점심 9000 내 카드로", mine.id, "점심"),
            ("점심 9000 현금", PaymentMethod.cashID, "점심"),
            ("KTX 59800 kb국민톡톡", bank.id, "KTX"),
            // 줄여 적은 이름은 하나로 정해질 때만
            ("헬스장 30만원 국민카드", bank.id, "헬스장"),
            ("스타벅스 6,100원 체크카드로 결제", mine.id, "스타벅스"),
            ("엄마카드 점심 9000", mine.id, "엄마카드 점심"),
            // "아빠"만으로는 카드가 아니다
            ("아빠 선물 5만원", mine.id, "아빠 선물"),
            ("교통카드 충전 1만원", mine.id, "교통카드 충전"),
        ]
        for (line, method, title) in cases {
            let item = try parse(line)
            XCTAssertEqual(item.paymentMethodID, method, line)
            XCTAssertEqual(item.title, title, line)
        }
    }

    func testInstallmentOnlyWithCreditCard() throws {
        let credit = try parse("에어팟 30만 3개월 할부 아빠카드")
        XCTAssertEqual(credit.amount, 300_000)
        XCTAssertEqual(credit.title, "에어팟")
        XCTAssertEqual(credit.installment(with: dad)?.months, 3)
        XCTAssertNil(credit.installment(with: mine))
        // "할부"라는 말이 없으면 이름의 일부다
        let gym = try parse("3개월 헬스장 30만원 아빠카드")
        XCTAssertNil(gym.installmentMonths)
        XCTAssertEqual(gym.title, "3개월 헬스장")
    }

    // MARK: - 수입과 지출

    func testKinds() throws {
        let incomes = ["월급 250만", "+50000 엄마", "용돈 30만원 받음", "환불 12000 아빠카드", "이자 1200", "수입 30000 중고나라"]
        for line in incomes {
            let item = try parse(line)
            XCTAssertEqual(item.kind, .income, line)
            XCTAssertNil(item.paymentMethodID, line)
        }
        let expenses = ["엄마 용돈 20만원 드림", "월급날 회식 5만", "대출 이자 12만", "피자 23000", "점심 9000"]
        for line in expenses {
            XCTAssertEqual(try parse(line).kind, .expense, line)
        }
        XCTAssertEqual(try parse("수입 30000 중고나라").title, "중고나라")
        XCTAssertEqual(categoryName(try parse("월급 250만")), "월급")
        XCTAssertEqual(categoryName(try parse("용돈 30만원 받음")), "용돈")
    }

    // MARK: - 카테고리

    func testCategories() throws {
        let cases: [(String, String)] = [
            ("스타벅스 6100", "카페"),
            ("점심 커피 3000", "카페"),
            ("택시 9000", "교통"),
            ("KT 요금 55000", "통신"),
            ("KTX 59800", "교통"),
            ("넷플릭스 17000", "구독"),
            ("쿠팡이츠 21000", "식비"),
            ("쿠팡 21000", "쇼핑"),
            ("메가박스 14000", "문화"),
            ("친구 선물 30000", "선물"),
            ("감기약 5000", "의료"),
            ("친구 약속 5000", "기타"),
            ("처음 보는 곳 5000", "기타"),
        ]
        for (line, name) in cases {
            XCTAssertEqual(categoryName(try parse(line)), name, line)
        }
        // 끝에 덧붙인 카테고리 이름은 내용에서 뺀다
        XCTAssertEqual(try parse("스타벅스 4500원 카페").title, "스타벅스")
        XCTAssertEqual(try parse("친구 30000 선물").title, "친구 선물")
    }

    func testRemembersEarlierChoices() throws {
        let study = try XCTUnwrap(categories.first { $0.name == "교육" })
        let record = TestFactory.expense(
            5_000, on: TestDates.date(2026, 12, 1), title: "스터디 카페", category: study.id, payment: dad.id
        )
        let memory = QuickEntryMemory(transactions: [record])
        let item = try parse("스터디카페 6000", memory: memory)
        XCTAssertEqual(item.categoryID, study.id)
        XCTAssertEqual(item.paymentMethodID, dad.id)
        // 적은 카드가 먼저다
        XCTAssertEqual(try parse("스터디카페 6000 내카드", memory: memory).paymentMethodID, mine.id)
        // 지운 카드는 쓰지 않는다
        let gone = QuickEntryMemory(transactions: [
            TestFactory.expense(5_000, on: TestDates.date(2026, 12, 1), title: "분식", payment: UUID()),
        ])
        XCTAssertEqual(try parse("분식 6000", memory: gone).paymentMethodID, mine.id)
    }

    // MARK: - 여러 줄

    func testLines() {
        let items = QuickEntryParser.items(from: "점심 12000\n\n커피 4500\n어제 택시 18000", context: context())
        XCTAssertEqual(items.map(\.line), [0, 2, 3])
        XCTAssertEqual(items.map(\.amount), [12_000, 4_500, 18_000])
        XCTAssertTrue(QuickEntryParser.items(from: " \n ", context: context()).isEmpty)
    }

    func testFixesFollowTheirLines() {
        let fix = QuickEntryFix(day: today)
        // 위에 줄을 더하면 한 줄 내려간다
        XCTAssertEqual(QuickEntryFix.carried([1: fix], from: ["가", "나"], to: ["가", "새", "나"]), [2: fix])
        // 끝에 줄을 더하면 그대로
        XCTAssertEqual(QuickEntryFix.carried([1: fix], from: ["가", "나"], to: ["가", "나", ""]), [1: fix])
        // 글자만 고치면 그대로, 지운 줄의 것은 버린다
        XCTAssertEqual(QuickEntryFix.carried([1: fix], from: ["가", "나"], to: ["가", "나나"]), [1: fix])
        XCTAssertEqual(QuickEntryFix.carried([1: fix], from: ["가", "나", "다"], to: ["가", "다"]), [:])
    }

    func testChoosingIncomeCategoryTurnsIntoIncome() throws {
        let item = try parse("중고 책 5000")
        let side = try XCTUnwrap(categories.first { $0.name == "부수입" })
        let fixed = QuickEntryFix(categoryID: side.id).applied(to: item, categoryKind: .income, defaultMethodID: mine.id)
        XCTAssertEqual(fixed.kind, .income)
        XCTAssertNil(fixed.paymentMethodID)
    }
}

/// 내용에서 가게·서비스 이름 찾기
final class BrandTests: XCTestCase {
    private func id(_ title: String) -> Int? { Brand.named(in: title)?.id }

    func testFindsLongestName() {
        XCTAssertEqual(id("유튜브 프리미엄"), 544_007_664)
        XCTAssertEqual(id("유튜브 뮤직"), 1_017_492_454)
        XCTAssertEqual(id("쿠팡이츠 치킨"), 1_445_504_255)
        XCTAssertEqual(id("이마트24 삼각김밥"), 1_636_816_705)
        XCTAssertEqual(id("이마트 장보기"), 397_728_319)
        XCTAssertEqual(id("Netflix"), 363_590_051)
        XCTAssertEqual(id("ChatGPT Plus"), 6_448_311_069)
    }

    func testEnglishNamesNeedToStandAlone() {
        XCTAssertEqual(id("CU 삼각김밥"), 573_144_133)
        XCTAssertEqual(id("CU에서 간식"), 573_144_133)
        XCTAssertNil(id("focus 문구"))
        XCTAssertEqual(id("KTX 부산"), 1_000_558_562)
        XCTAssertEqual(id("KT 요금"), 355_838_434)
        XCTAssertNil(id("점심"))
        XCTAssertNil(id(""))
    }

    func testStoreNumbersAndNamesAreUnique() {
        XCTAssertEqual(Set(Brand.all.map(\.id)).count, Brand.all.count)
        let words = Brand.all.flatMap(\.keywords)
        XCTAssertEqual(Set(words).count, words.count)
        XCTAssertTrue(words.allSatisfy { $0 == $0.lowercased() && !$0.isEmpty })
    }
}
