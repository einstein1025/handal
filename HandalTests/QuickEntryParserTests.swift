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

    private func context(
        memory: QuickEntryMemory = QuickEntryMemory(),
        defaultDay: DayKey? = nil,
        prefersEvents: Bool = false
    ) -> QuickEntryParser.Context {
        QuickEntryParser.Context(
            today: today,
            defaultDay: defaultDay ?? today,
            calendar: TestDates.calendar,
            methods: [DefaultData.cashMethod, dad, mine, bank],
            categories: categories,
            memory: memory,
            defaultMethodID: mine.id,
            prefersEvents: prefersEvents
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
            // 여기서 아빠는 카드가 아니라 사람이다
            ("아빠 선물 5만원", mine.id, "아빠 선물"),
            ("교통카드 충전 1만원", mine.id, "교통카드 충전"),
        ]
        for (line, method, title) in cases {
            let item = try parse(line)
            XCTAssertEqual(item.paymentMethodID, method, line)
            XCTAssertEqual(item.title, title, line)
        }
    }

    /// "아빠"라고만 적어도 아빠카드로 알아듣고 이름에는 남기지 않는다 (사용자 요청 2026-12-28)
    func testShortPaymentMethodNames() throws {
        let cases: [(String, UUID, String)] = [
            ("GS25 6000원 아빠", dad.id, "GS25"),
            ("GS25 6,000원 아빠로", dad.id, "GS25"),
            ("GS25 아빠 6000원", dad.id, "GS25"),
            ("아빠 GS25 6000원", dad.id, "GS25"),
            ("아빠로 GS25 6000원", dad.id, "GS25"),
            ("GS25 6000 아빠 걸로", dad.id, "GS25"),
            ("GS25 6000 아빠꺼", dad.id, "GS25"),
            ("GS25 6000원 아빠 결제", dad.id, "GS25"),
            ("GS25 6000원 아빠 어제", dad.id, "GS25"),
            ("아빠 카드로 GS25에서 6,000원으로 결제했다", dad.id, "GS25"),
            ("CU 2500 내꺼로", mine.id, "CU"),
            ("점심 12000 아빠", dad.id, "점심"),
            ("사과 5000 아빠", dad.id, "사과"),
            ("아빠 파리 바게뜨 빵 8000", dad.id, "파리 바게뜨 빵"),
            ("헬스장 30만원 국민", bank.id, "헬스장"),
            ("스타벅스 6100원 카드로", mine.id, "스타벅스"),
            ("GS25 6000원(아빠)", dad.id, "GS25"),
            ("GS25 6000 아빠!", dad.id, "GS25"),
            ("GS25 6000 아빠 식비", dad.id, "GS25"),
            ("GS25 6000 아빠 신용카드로", dad.id, "GS25"),
            ("GS25 6000 아빠 체크", dad.id, "GS25"),
            ("GS25 6000 아빠 카드 걸로", dad.id, "GS25"),
            ("GS25 6000 아빠 긁었어", dad.id, "GS25"),
            ("치킨 23000 아빠가 결제", dad.id, "치킨"),
            ("친구 선물 20000 아빠", dad.id, "친구 선물"),
            ("노트북 120만원 아빠 일시불", dad.id, "노트북"),
            // 사람이나 다른 뜻이면 그대로 둔다
            ("선물 5만원 아빠", mine.id, "선물 아빠"),
            ("아빠 약 12000", mine.id, "아빠 약"),
            ("아빠 5만원", mine.id, "아빠"),
            ("아빠랑 점심 12000", mine.id, "아빠랑 점심"),
            ("외식 10만원 엄마 아빠", mine.id, "외식 엄마 아빠"),
            ("아빠 스타벅스 기프티콘 30000", mine.id, "아빠 스타벅스 기프티콘"),
            ("저녁 30000 엄마와 아빠", mine.id, "저녁 엄마와 아빠"),
            ("돈 갚음 20000 아빠", mine.id, "돈 갚음 아빠"),
            ("GS25 6000 엄마", mine.id, "GS25 엄마"),
            ("국민 연금 9만원", mine.id, "국민 연금"),
            ("기프트 카드 5만원", mine.id, "기프트 카드"),
        ]
        for (line, method, title) in cases {
            let item = try parse(line)
            XCTAssertEqual(item.paymentMethodID, method, line)
            XCTAssertEqual(item.title, title, line)
            XCTAssertEqual(item.kind, .expense, line)
        }
        // 들어온 돈이면 보낸 사람이다
        let income = try parse("+50000 아빠")
        XCTAssertEqual(income.title, "아빠")
        XCTAssertEqual(income.kind, .income)
        XCTAssertEqual(try parse("내일 아빠 만나기").title, "아빠 만나기")
        XCTAssertEqual(try parse("에어팟 30만 3개월 할부 아빠").installment(with: dad)?.months, 3)
        // 고정 지출도 같다
        let rule = try parse("매달 5일 넷플릭스 17000 아빠")
        XCTAssertEqual(rule.title, "넷플릭스")
        XCTAssertEqual(rule.paymentMethodID, dad.id)
        XCTAssertEqual(try parse("넷플릭스 17000 아빠로 매달 나가").paymentMethodID, dad.id)
        XCTAssertEqual(try parse("아빠 보험 매달 10만원").title, "아빠 보험")
    }

    /// 줄인 이름이 여러 카드에 맞으면 가장 최근에 쓴 카드일 때만 고른다
    func testShortNameWithSeveralCards() throws {
        let shinhan = PaymentMethod(name: "아빠 신한카드", kind: .credit)
        let samsung = PaymentMethod(name: "아빠 삼성카드", kind: .credit)
        let hana = PaymentMethod(name: "하나카드", kind: .debit)
        var several = context()
        several.methods = [DefaultData.cashMethod, shinhan, samsung, hana]
        several.defaultMethodID = hana.id
        XCTAssertEqual(QuickEntryParser.item(from: "GS25 6000 아빠", context: several)?.title, "GS25 아빠")
        XCTAssertEqual(QuickEntryParser.item(from: "GS25 6000 신한", context: several)?.paymentMethodID, shinhan.id)
        several.defaultMethodID = samsung.id
        let item = try XCTUnwrap(QuickEntryParser.item(from: "GS25 6000 아빠", context: several))
        XCTAssertEqual(item.title, "GS25")
        XCTAssertEqual(item.paymentMethodID, samsung.id)
        // "커피 하나"의 하나는 개수다
        XCTAssertEqual(QuickEntryParser.item(from: "커피 하나 4500", context: several)?.title, "커피 하나")
        XCTAssertEqual(QuickEntryParser.item(from: "커피 4500 하나", context: several)?.paymentMethodID, hana.id)
        // 두 낱말로 적으면 여럿 가운데서도 찾는다
        let both = try XCTUnwrap(QuickEntryParser.item(from: "GS25 6000 아빠 신한", context: several))
        XCTAssertEqual(both.title, "GS25")
        XCTAssertEqual(both.paymentMethodID, shinhan.id)
        // "드림"은 준 것이고, "엄마 생활비"의 생활비는 보낸 돈이다
        let account = PaymentMethod(name: "생활비 통장", kind: .debit)
        let dream = PaymentMethod(name: "신한 딥드림 체크카드", kind: .debit)
        several.methods = [DefaultData.cashMethod, hana, account, dream]
        several.defaultMethodID = hana.id
        XCTAssertEqual(QuickEntryParser.item(from: "축의금 5만원 드림", context: several)?.paymentMethodID, hana.id)
        XCTAssertEqual(QuickEntryParser.item(from: "엄마 생활비 50만원", context: several)?.title, "엄마 생활비")
        XCTAssertEqual(QuickEntryParser.item(from: "장보기 45000 생활비에서", context: several)?.paymentMethodID, account.id)
    }

    // MARK: - 가게 이름

    /// 소리 나는 대로 적은 이름은 평소에 쓰는 이름으로 적는다 (사용자 요청 2026-12-28)
    func testNaturalShopNames() throws {
        let cases: [(String, Won, String)] = [
            ("지에스25 6000원 아빠", 6_000, "GS25"),
            ("지에스 25 6000원", 6_000, "GS25"),
            ("지에스이십오 6000원", 6_000, "GS25"),
            ("지에스 이십오 육천 원", 6_000, "GS25"),
            ("gs25 6000", 6_000, "GS25"),
            ("씨유 3000", 3_000, "CU"),
            ("씨유에서 도시락 5500원", 5_500, "CU 도시락"),
            ("cu 이천원", 2_000, "CU"),
            ("케이에프씨 12000", 12_000, "KFC"),
            ("씨지브이 영화 15000", 15_000, "CGV 영화"),
            ("케이티엑스 59800", 59_800, "KTX"),
            ("엘지유플러스 66000", 66_000, "LG유플러스"),
            ("에이비씨 마트 신발 89000", 89_000, "ABC마트 신발"),
            ("챗지피티 29000", 29_000, "챗GPT"),
            ("헬스 피티 50만원", 500_000, "헬스 PT"),
            ("이마트이십사 4000", 4_000, "이마트24"),
            // 이름에 든 수를 금액으로 읽지 않는다
            ("지에스25 만원", 10_000, "GS25"),
            ("지에스 이십오 만원", 10_000, "GS25"),
            ("지에스25 만이천원", 12_000, "GS25"),
            ("이마트24 만원", 10_000, "이마트24"),
            ("지에스 25만원", 250_000, "GS"),
            ("카카오 티 12000", 12_000, "카카오T"),
            ("케이티 엑스 부산 59800", 59_800, "KTX 부산"),
            ("피시 방 5000", 5_000, "PC방"),
            ("엠엘비 모자 45000", 45_000, "MLB 모자"),
            // 한글로 쓰는 게 자연스러운 이름과 다른 말은 그대로
            ("유튜브 14900", 14_900, "유튜브"),
            ("스타벅스 4500", 4_500, "스타벅스"),
            ("포도씨유 8000", 8_000, "포도씨유"),
            ("포도 씨유 8000", 8_000, "포도 씨유"),
            ("에스케이프룸 20000", 20_000, "에스케이프룸"),
            ("해피티켓 9000", 9_000, "해피티켓"),
            // 어디에서 썼는지만 남긴다
            ("GS25에서 6000원 썼어", 6_000, "GS25"),
            ("식당에서 12000", 12_000, "식당"),
            ("집에서 치킨 20000", 20_000, "집에서 치킨"),
        ]
        for (line, amount, title) in cases {
            let item = try parse(line)
            XCTAssertEqual(item.title, title, line)
            XCTAssertEqual(item.amount, amount, line)
        }
        XCTAssertEqual(categoryName(try parse("씨유 3000")), "식비")
        XCTAssertEqual(categoryName(try parse("지에스칼텍스 7만원")), "교통")
        XCTAssertEqual(categoryName(try parse("에스케이텔레콤 55000")), "통신")
        XCTAssertEqual(categoryName(try parse("지피티 29000")), "구독")
        XCTAssertEqual(categoryName(try parse("netflix 17000")), "구독")
        XCTAssertEqual(try parse("넷플릭스 17000").title, "넷플릭스")
        XCTAssertEqual(categoryName(try parse("메가 엠지씨 2000")), "카페")
        XCTAssertEqual(categoryName(try parse("에이비씨마트 89000")), "쇼핑")
        XCTAssertEqual(categoryName(try parse("GS SHOP 30000")), "쇼핑")
        XCTAssertEqual(categoryName(try parse("기름 지에스 5만원")), "교통")
        XCTAssertEqual(try parse("챗지피티 구독 29000").title, "챗GPT")
        XCTAssertEqual(try parse("내일 7시 씨지브이 영화").title, "CGV 영화")
        XCTAssertEqual(ShopName.natural("케이티 페리 콘서트"), "케이티 페리 콘서트")
        XCTAssertEqual(ShopName.natural("강남cu 앞 엘지 케이티 경기"), "강남CU 앞 LG KT 경기")
    }

    /// 이름 끝의 +는 들어온 돈이라는 표시가 아니다
    func testPlusInName() throws {
        for (line, title) in [("디즈니+ 9900", "디즈니+"), ("LG U+ 55,000원", "LG U+"), ("애플티비+ 6500", "애플TV+")] {
            let item = try parse(line)
            XCTAssertEqual(item.kind, .expense, line)
            XCTAssertEqual(item.title, title, line)
        }
        for line in ["아빠+50000", "아빠 +50000", "+50,000원 아빠"] {
            let item = try parse(line)
            XCTAssertEqual(item.kind, .income, line)
            XCTAssertEqual(item.title, "아빠", line)
            XCTAssertEqual(item.amount, 50_000, line)
        }
    }

    /// 전에 "씨유"로 적어 둔 것도 "CU"와 같은 가게로 기억한다
    func testRemembersShopWrittenInKorean() throws {
        let memory = QuickEntryMemory(transactions: [
            TestFactory.expense(5_000, on: TestDates.date(2026, 12, 1), title: "씨유", payment: dad.id),
        ])
        XCTAssertEqual(try parse("cu 3000", memory: memory).paymentMethodID, dad.id)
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
            ("메가 아아 2000", "카페"),
            ("베스킨 4300", "식비"),
            ("메가 패스 300000", "교육"),
            ("생일선물 마카롱 12000", "선물"),
            ("친구선물 블루보틀 30000", "선물"),
            ("코스트코 주유 80000", "교통"),
            ("김선생님 과외비 300000", "교육"),
            ("체육회비 20000", "기타"),
            ("파바에서 빵 5000", "식비"),
            ("마켓컬리 42000", "식비"),
            ("제미나이 29000", "구독"),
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

    // MARK: - 지출인지 고정 지출인지 일정인지

    func testForms() throws {
        let transactions = [
            "점심", "오늘 점심", "점심 12", "7시 영화 14000원", "25일 월세 50만원", "넷플릭스 17000", "금요일 회식 45000",
            "3시 1만원 주차", "어제 치과", "용돈", "월급 250만", "매주 용돈 5만원", "넷플릭스 구독 해지", "회의 아빠카드",
            "비정기지출 3만원", "집 들어와 치킨 2만원", "커피 한 달에 5만원 썼어",
        ]
        for line in transactions {
            XCTAssertEqual(try parse(line).form, .transaction, line)
        }
        let recurring = [
            "매달 5일 넷플릭스 17000", "넷플릭스 17000 매달 5일", "유튜브 구독 14900", "유튜브구독 14900 15일",
            "월 17,000원 넷플릭스", "월급 250만 매달 25일", "매달 25일 월세", "월세 25일마다 50만원", "통신비 매달 말일 55000",
            "고정지출 헬스장 45000", "전기세 자동이체 35000 20일",
            "아이클라우드 고정 비용", "아이클라우드 고정비용 4400", "아이클라우드로 고정 비용이 매달 나간다", "넷플릭스 정기 구독 17000",
            "월세가 매달 25일 나간다", "월급이 매달 25일 들어온다",
        ]
        for line in recurring {
            XCTAssertEqual(try parse(line).form, .recurring, line)
        }
        let events = [
            "내일 3시 치과", "내일 치과", "내일 점심", "금요일 회식", "3시 스터디룸 102", "매주 화요일 7시 스터디",
            "엄마 생일", "제주 여행", "저녁 7시", "매달 15일 동아리 모임", "1월 3일~5일 제주 여행", "구독자 모임 내일",
            "정기 검진 내일", "정기 모임 금요일",
            // 누가 들어온다는 말은 수입이 아니다
            "내일 7시 동생 들어와", "매주 월요일 알바생 들어와", "매달 5일 신입 들어와",
        ]
        for line in events {
            XCTAssertEqual(try parse(line).form, .event, line)
        }
    }

    /// 캘린더에서 열면 금액도 날짜도 없는 줄을 일정으로 본다
    func testCalendarPrefersEvents() throws {
        XCTAssertEqual(try parse("민수랑 산책").form, .transaction)
        let calendar = context(prefersEvents: true)
        XCTAssertEqual(QuickEntryParser.item(from: "민수랑 산책", context: calendar)?.form, .event)
        XCTAssertEqual(QuickEntryParser.item(from: "점심", context: calendar)?.form, .transaction)
        XCTAssertEqual(QuickEntryParser.item(from: "점심 9000", context: calendar)?.form, .transaction)
    }

    func testChosenFormWins() throws {
        let line = "넷플릭스 17000 5일"
        let rule = try XCTUnwrap(QuickEntryParser.item(from: line, context: context(), choice: QuickEntryChoice(form: .recurring)))
        XCTAssertEqual(rule.form, .recurring)
        XCTAssertEqual(rule.dayOfMonth, 5)
        XCTAssertEqual(rule.amount, 17_000)
        let income = try XCTUnwrap(QuickEntryParser.item(
            from: "중고 책 5000", context: context(), choice: QuickEntryChoice(form: .transaction, kind: .income)
        ))
        XCTAssertEqual(income.kind, .income)
        XCTAssertNil(income.paymentMethodID)
        let event = try XCTUnwrap(QuickEntryParser.item(from: "점심", context: context(), choice: QuickEntryChoice(form: .event)))
        XCTAssertEqual(event.title, "점심")
        XCTAssertEqual(event.day, today)
    }

    // MARK: - 고정 지출

    func testRecurring() throws {
        let cases: [(String, Int, Won, String)] = [
            ("매달 5일 넷플릭스 17000", 5, 17_000, "넷플릭스"),
            ("넷플릭스 17000 매달 5일", 5, 17_000, "넷플릭스"),
            // 날을 안 적으면 오늘
            ("유튜브 구독 14900", 26, 14_900, "유튜브"),
            ("유튜브구독 14900 15일", 15, 14_900, "유튜브"),
            ("월 17,000원 넷플릭스", 26, 17_000, "넷플릭스"),
            ("월세 25일마다 50만원", 25, 500_000, "월세"),
            ("통신비 매달 말일 55000", 31, 55_000, "통신비"),
            ("고정지출 헬스장 45000", 26, 45_000, "헬스장"),
            ("구독 5000", 26, 5_000, "구독"),
        ]
        for (line, day, amount, title) in cases {
            let item = try parse(line)
            XCTAssertEqual(item.dayOfMonth, day, line)
            XCTAssertEqual(item.amount, amount, line)
            XCTAssertEqual(item.title, title, line)
            XCTAssertEqual(item.kind, .expense, line)
            XCTAssertNil(item.startMonth, line)
        }
        XCTAssertEqual(categoryName(try parse("유튜브 구독 14900")), "구독")
        XCTAssertEqual(categoryName(try parse("처음 보는 구독 5000")), "구독")
        XCTAssertEqual(try parse("매달 5일 넷플릭스 17000 아빠카드").paymentMethodID, dad.id)

        let salary = try parse("월급 250만 매달 25일")
        XCTAssertEqual(salary.kind, .income)
        XCTAssertEqual(salary.dayOfMonth, 25)
        XCTAssertNil(salary.paymentMethodID)

        // 달까지 적으면 그 달부터
        let later = try parse("1월 5일부터 매달 넷플릭스 17000")
        XCTAssertEqual(later.startMonth, TestDates.month(2027, 1))
        XCTAssertEqual(later.dayOfMonth, 5)
        XCTAssertEqual(later.title, "넷플릭스")
    }

    /// "고정 비용"처럼 매달 나간다는 말은 이름에 남기지 않는다 (사용자 요청 2026-12-27)
    func testFixedWordsStayOutOfTitle() throws {
        let cases: [(String, Won?, String)] = [
            ("아이클라우드 고정 비용", nil, "아이클라우드"),
            ("아이클라우드 고정비용 4400", 4_400, "아이클라우드"),
            ("아이클라우드고정비용 4400", 4_400, "아이클라우드"),
            ("아이클라우드로 고정 비용이 매달 나간다", nil, "아이클라우드"),
            ("아이클라우드로 한 달에 4,400원 나감", 4_400, "아이클라우드"),
            ("매달 나가는 돈 아이클라우드 4400", 4_400, "아이클라우드"),
            ("icloud 고정지출로 등록해줘 4400", 4_400, "icloud"),
            ("고정 비용 등록 헬스장 45000", 45_000, "헬스장"),
            ("넷플릭스 요금 매달 17000", 17_000, "넷플릭스"),
            ("넷플릭스 정기구독 17000", 17_000, "넷플릭스"),
            ("유튜브 구독이 매달 14900 나가", 14_900, "유튜브"),
            ("월세자동이체 50만원", 500_000, "월세"),
            ("관리비자동이체 12만", 120_000, "관리비"),
            // 모르는 이름은 적은 대로 둔다
            ("통신 요금 매달 55000", 55_000, "통신 요금"),
            ("피자 가게로 매달 3만원", 30_000, "피자 가게로"),
            ("따릉이 정기결제 5000", 5_000, "따릉이"),
            ("추가 데이터 매달 5500", 5_500, "추가 데이터"),
            ("고정지출: 월세 50만원", 500_000, "월세"),
            ("아이클라우드 비용이 매달 4400 나간다", 4_400, "아이클라우드"),
            ("핸드폰 요금이 매달 55000 나감", 55_000, "핸드폰 요금"),
            ("보험료가 매달 10만원 빠져나가요", 100_000, "보험료"),
            ("매달 나가는 거 넷플릭스 17000", 17_000, "넷플릭스"),
            ("넷플릭스로 매달 돈이 나가 17000", 17_000, "넷플릭스"),
            ("부모님 용돈 매달 20만원 나감", 200_000, "부모님 용돈"),
            ("고정지출 부모님 용돈 20만원", 200_000, "부모님 용돈"),
            ("아이클라우드로 매달 4400원이 나가요", 4_400, "아이클라우드"),
            ("적금이 매달 10만원 빠져요", 100_000, "적금"),
            ("매달 나가는 돈 등록 헬스장 45000", 45_000, "헬스장"),
            ("용돈으로 매달 넷플릭스 17000", 17_000, "용돈으로 넷플릭스"),
        ]
        for (line, amount, title) in cases {
            let item = try parse(line)
            XCTAssertEqual(item.form, .recurring, line)
            XCTAssertEqual(item.title, title, line)
            XCTAssertEqual(item.amount, amount, line)
            XCTAssertEqual(item.kind, .expense, line)
        }
        XCTAssertEqual(categoryName(try parse("아이클라우드 고정 비용")), "구독")
        XCTAssertEqual(categoryName(try parse("신문 정기구독료 20000")), "구독")

        let salary = try parse("매달 25일 월급 250만 들어온다")
        XCTAssertEqual(salary.title, "월급")
        XCTAssertEqual(salary.kind, .income)
        XCTAssertEqual(salary.dayOfMonth, 25)
        XCTAssertEqual(try parse("월급은 매달 25일").kind, .income)
        XCTAssertEqual(try parse("월급: 매달 25일").kind, .income)
        XCTAssertEqual(try parse("30만원 들어와").kind, .income)
        XCTAssertEqual(try parse("집 들어와 치킨 2만원").kind, .expense)
        let side = try parse("수입: 과외 40만원")
        XCTAssertEqual(side.title, "과외")
        XCTAssertEqual(side.kind, .income)
        let lesson = try parse("매달 들어오는 돈 과외비 40만")
        XCTAssertEqual(lesson.title, "과외비")
        XCTAssertEqual(lesson.kind, .income)
    }

    // MARK: - 일정

    func testEventDays() throws {
        let cases: [(String, DayKey, Int, String)] = [
            ("내일 치과", TestDates.day(2026, 12, 27), 0, "치과"),
            // 일정은 앞으로 올 날
            ("금요일 회식", TestDates.day(2027, 1, 1), 0, "회식"),
            ("다음주 금요일 면접", TestDates.day(2027, 1, 1), 0, "면접"),
            ("25일 영화 약속", TestDates.day(2027, 1, 25), 0, "영화 약속"),
            ("1월 3일~5일 제주 여행", TestDates.day(2027, 1, 3), 2, "제주 여행"),
            ("1/3~1/5 여행", TestDates.day(2027, 1, 3), 2, "여행"),
            ("12월 30일부터 1월 2일까지 부산 여행", TestDates.day(2026, 12, 30), 3, "부산 여행"),
            ("제주도 2박 3일 1월 3일", TestDates.day(2027, 1, 3), 2, "제주도"),
            ("금요일부터 일요일까지 캠핑", TestDates.day(2027, 1, 1), 2, "캠핑"),
            ("내일모레 민수 생일", TestDates.day(2026, 12, 28), 0, "민수 생일"),
            ("3일 뒤 발표", TestDates.day(2026, 12, 29), 0, "발표"),
            ("다음 달 3일 시험", TestDates.day(2027, 1, 3), 0, "시험"),
            ("이번 주말 캠핑", today, 1, "캠핑"),
            ("엄마 생일", today, 0, "엄마 생일"),
        ]
        for (line, day, extra, title) in cases {
            let item = try parse(line)
            XCTAssertEqual(item.form, .event, line)
            XCTAssertEqual(item.day, day, line)
            XCTAssertEqual(item.schedule?.extraDays, extra, line)
            XCTAssertEqual(item.title, title, line)
            XCTAssertNil(item.schedule?.startMinute, line)
        }
    }

    func testEventTimes() throws {
        let cases: [(String, Int, Int, String)] = [
            ("내일 3시 치과", 15 * 60, 16 * 60, "치과"),
            ("내일 세시 반 병원", 15 * 60 + 30, 16 * 60 + 30, "병원"),
            ("내일 오전 9시 면접", 9 * 60, 10 * 60, "면접"),
            ("내일 10시~1시 알바", 10 * 60, 13 * 60, "알바"),
            ("3-5시 회의 101호", 15 * 60, 17 * 60, "회의 101호"),
            ("14:00-15:30 미팅", 14 * 60, 15 * 60 + 30, "미팅"),
            ("내일 오후 2시 30분부터 4시까지 면접", 14 * 60 + 30, 16 * 60, "면접"),
            ("저녁 약속 8시", 20 * 60, 21 * 60, "저녁 약속"),
            ("내일저녁 7시 고기", 19 * 60, 20 * 60, "고기"),
            ("내일 점심 12시", 12 * 60, 13 * 60, "점심"),
            ("오늘 밤 12시 축구", 24 * 60, 25 * 60, "축구"),
            ("토요일 1시 결혼식 2시간", 13 * 60, 15 * 60, "결혼식"),
            ("3시 스터디룸 102", 15 * 60, 16 * 60, "스터디룸 102"),
        ]
        for (line, start, end, title) in cases {
            let item = try parse(line)
            XCTAssertEqual(item.form, .event, line)
            XCTAssertEqual(item.schedule?.startMinute, start, line)
            XCTAssertEqual(item.schedule?.endMinute, end, line)
            XCTAssertEqual(item.title, title, line)
        }
        // "밤 12시"는 다음 날 0시
        let night = try parse("오늘 밤 12시 축구")
        XCTAssertEqual(
            night.schedule?.start(on: night.day, calendar: TestDates.calendar),
            TestDates.date(2026, 12, 27, 0, 0)
        )
    }

    func testRepeatingEvents() throws {
        let class1 = try parse("매주 월수 10시~11시 반 수업")
        XCTAssertEqual(class1.title, "수업")
        XCTAssertEqual(class1.schedule?.repeatRule, .weekly)
        XCTAssertEqual(class1.day, TestDates.day(2026, 12, 28))
        XCTAssertEqual(class1.schedule?.moreDays, [TestDates.day(2026, 12, 30)])
        XCTAssertEqual(class1.schedule?.endMinute, 11 * 60 + 30)

        let cases: [(String, EventRepeat, DayKey, String)] = [
            ("매주 화요일 7시 스터디", .weekly, TestDates.day(2026, 12, 29), "스터디"),
            ("화요일마다 필라테스", .weekly, TestDates.day(2026, 12, 29), "필라테스"),
            ("격주 금요일 회의", .biweekly, TestDates.day(2027, 1, 1), "회의"),
            ("매일 아침 7시 운동", .daily, today, "운동"),
            ("매달 15일 동아리 모임", .monthly, TestDates.day(2027, 1, 15), "동아리 모임"),
            ("매년 3월 2일 엄마 생일", .yearly, TestDates.day(2027, 3, 2), "엄마 생일"),
        ]
        for (line, rule, day, title) in cases {
            let item = try parse(line)
            XCTAssertEqual(item.form, .event, line)
            XCTAssertEqual(item.schedule?.repeatRule, rule, line)
            XCTAssertEqual(item.day, day, line)
            XCTAssertEqual(item.title, title, line)
        }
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
        XCTAssertEqual(id("GS 도시락"), 426_644_449)
        XCTAssertNil(id("GS 칼텍스"))
        XCTAssertNil(id("GS칼텍스"))
        XCTAssertNil(id("KT&G"))
        XCTAssertNil(id("주유 GS"))
        XCTAssertNil(id("GS 셀프주유소"))
        XCTAssertNil(id("GS SHOP"))
        XCTAssertNil(id("포도 씨유"))
        XCTAssertNil(id("focus 문구"))
        XCTAssertEqual(id("KTX 부산"), 1_000_558_562)
        XCTAssertEqual(id("KT 요금"), 355_838_434)
        XCTAssertNil(id("점심"))
        XCTAssertNil(id(""))
    }

    func testFindsCafesAndRestaurants() {
        XCTAssertEqual(id("메가커피"), 1_473_428_031)
        XCTAssertEqual(id("메가 커피 아아"), 1_473_428_031)
        XCTAssertEqual(id("메가 라떼"), 1_473_428_031)
        XCTAssertEqual(id("컴포즈커피"), 6_742_086_811)
        XCTAssertEqual(id("베스킨"), 6_742_874_436)
        XCTAssertEqual(id("배스킨라빈스 파인트"), 6_742_874_436)
        XCTAssertEqual(id("BBQ 황금올리브"), 6_463_020_512)
        XCTAssertEqual(id("도미노피자"), 371_008_429)
        XCTAssertEqual(id("메가박스"), 894_443_858)
        XCTAssertEqual(id("구글 플레이"), 284_815_942)
        XCTAssertEqual(id("구글원"), 1_451_784_328)
        XCTAssertEqual(id("제미나이"), 6_477_489_729)
    }

    /// 다른 말 속에 우연히 든 이름은 그 가게가 아니다
    func testNamesInsideOtherWordsDoNotCount() {
        XCTAssertNil(id("오메가3"))
        XCTAssertNil(id("만두찜"))
        XCTAssertNil(id("브로컬리"))
        XCTAssertNil(id("담배 라이터"))
        XCTAssertNil(id("이번 장보기"))
        XCTAssertNil(id("파티 빙수"))
        XCTAssertNil(id("사과당근주스"))
        XCTAssertNil(id("처갓집 선물"))
        XCTAssertNil(id("전자담배"))
        XCTAssertNil(id("야구글러브"))
        XCTAssertNil(id("커피 베이글"))
        XCTAssertNil(id("기본 도시락"))
        XCTAssertNil(id("포도씨유"))
        XCTAssertNil(id("당근 케이크"))
        XCTAssertNil(id("알로에 베라 젤"))
        XCTAssertEqual(id("하이마트"), 503_522_370)
        XCTAssertEqual(id("메가 패스"), 670_116_327)
        XCTAssertEqual(id("투썸 커피 베이글"), 1_225_957_208)
    }

    /// 한국에 앱이 없거나 앱이 아예 없는 곳
    func testFindsPlacesWithoutAnApp() {
        XCTAssertEqual(Brand.named(in: "던킨 먼치킨")?.country, "us")
        XCTAssertEqual(Brand.named(in: "스시로")?.country, "jp")
        XCTAssertEqual(Brand.named(in: "빕스 저녁")?.picture?.host(), "www.ivips.co.kr")
        XCTAssertNotNil(Brand.named(in: "신전 떡볶이"))
        XCTAssertNotNil(Brand.named(in: "60계 치킨"))
        XCTAssertNil(id("오빠 닭갈비"))
        XCTAssertNil(id("먹고피자"))
        XCTAssertNil(id("햄버거리뷰"))
        XCTAssertNil(id("병원 할머니 약"))
        XCTAssertNil(id("하남 돼지국밥"))
        XCTAssertNil(id("신전 입장료"))
        XCTAssertNil(id("경주 교촌 마을"))
        XCTAssertEqual(id("메가 인강"), 670_116_327)
        XCTAssertEqual(id("메가에서 아아"), 1_473_428_031)
        XCTAssertEqual(id("신전에서 떡볶이"), 6_743_470_847)
    }

    /// 두 낱말에 걸쳐 우연히 이어진 글자는 세지 않고, 띄어 쓴 이름은 센다
    func testNamesMayBeSpacedButNotSplitOverOtherWords() {
        XCTAssertNil(id("선배 민지 밥"))
        XCTAssertNil(id("수제 미니버거"))
        XCTAssertNil(id("인터넷 플랜"))
        XCTAssertNil(id("친구 글씨"))
        XCTAssertNil(id("브로컬리 장보기"))
        XCTAssertEqual(id("배달의 민족"), 378_084_485)
        XCTAssertEqual(id("어제 메가 커피"), 1_473_428_031)
        XCTAssertEqual(id("처갓집 양념치킨"), 1_660_491_555)
        XCTAssertEqual(id("배민에서 치킨"), 378_084_485)
        XCTAssertEqual(id("당근에서 의자"), 1_018_769_995)
        XCTAssertEqual(id("아이클라우드"), -34)
        XCTAssertEqual(id("iCloud+ 200GB"), -34)
    }

    func testStoreNumbersAndNamesAreUnique() {
        XCTAssertEqual(Set(Brand.all.map(\.id)).count, Brand.all.count)
        let words = Brand.all.flatMap { $0.keywords + $0.exact }
        XCTAssertEqual(Set(words).count, words.count)
        XCTAssertTrue(words.allSatisfy { $0 == $0.lowercased() && !$0.isEmpty })
        XCTAssertTrue(Brand.all.allSatisfy { !($0.keywords + $0.exact).isEmpty })
        // 앱이 없는 곳은 로고 주소가 있고, 안전한 주소(https)다
        for brand in Brand.all where brand.id <= 0 {
            XCTAssertEqual(brand.picture?.scheme, "https", brand.keywords.first ?? brand.exact.first ?? "")
        }
    }
}
