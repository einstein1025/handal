import Foundation

/// 예시 데이터. 온보딩의 "예시 데이터로 둘러볼게요", 설정 > 예시 데이터 넣기, SwiftUI 미리보기, 위젯 placeholder 에서 쓴다.
/// 모든 날짜는 now 기준이며, 직접 기록한 내역은 오늘 이후 날짜가 없다.
enum SampleData {
    static func make(now: Date = Date(), calendar: Calendar = .app) -> AppData {
        var data = DefaultData.makeInitial()
        let lookup = data
        let today = DayKey(date: now, calendar: calendar)
        let thisMonth = today.monthKey
        // 오늘 아직 오지 않은 시각을 앞으로 당길 때 어제(지난달)로 넘어가지 않게 하는 하한
        let startOfToday = today.date(calendar: calendar)
        let createdAt = calendar.date(byAdding: .month, value: -4, to: now) ?? now

        // 카테고리
        let food = DefaultData.categoryID(named: "식비", kind: .expense, in: lookup)
        let cafe = DefaultData.categoryID(named: "카페", kind: .expense, in: lookup)
        let transport = DefaultData.categoryID(named: "교통", kind: .expense, in: lookup)
        let shopping = DefaultData.categoryID(named: "쇼핑", kind: .expense, in: lookup)
        let living = DefaultData.categoryID(named: "생활", kind: .expense, in: lookup)
        let subscription = DefaultData.categoryID(named: "구독", kind: .expense, in: lookup)
        let phone = DefaultData.categoryID(named: "통신", kind: .expense, in: lookup)
        let medical = DefaultData.categoryID(named: "의료", kind: .expense, in: lookup)
        let culture = DefaultData.categoryID(named: "문화", kind: .expense, in: lookup)
        let education = DefaultData.categoryID(named: "교육", kind: .expense, in: lookup)
        let gift = DefaultData.categoryID(named: "선물", kind: .expense, in: lookup)
        let travel = DefaultData.categoryID(named: "여행", kind: .expense, in: lookup)
        let allowance = DefaultData.categoryID(named: "용돈", kind: .income, in: lookup)
        let partTime = DefaultData.categoryID(named: "알바비", kind: .income, in: lookup)
        let sideIncome = DefaultData.categoryID(named: "부수입", kind: .income, in: lookup)

        func categoryID(_ key: SampleCategory) -> UUID? {
            switch key {
            case .food: return food
            case .cafe: return cafe
            case .transport: return transport
            case .shopping: return shopping
            case .living: return living
            case .medical: return medical
            case .culture: return culture
            case .education: return education
            case .gift: return gift
            case .travel: return travel
            case .sideIncome: return sideIncome
            }
        }

        // 결제수단
        let kbID = UUID()
        let shinhanID = UUID()
        let dadID = UUID()
        data.paymentMethods.append(PaymentMethod(
            id: kbID, name: "국민카드", kind: .credit, color: .orange,
            lastDigits: "4021", monthlyTarget: 300_000, sortOrder: 1, createdAt: createdAt
        ))
        data.paymentMethods.append(PaymentMethod(
            id: shinhanID, name: "신한카드", kind: .debit, color: .blue,
            lastDigits: "7788", sortOrder: 2, createdAt: createdAt
        ))
        data.paymentMethods.append(PaymentMethod(
            id: dadID, name: "아빠카드", kind: .credit, color: .purple,
            memo: "꼭 필요한 데만 쓰기", sortOrder: 3, createdAt: createdAt
        ))

        func paymentID(_ key: SamplePayment) -> UUID? {
            switch key {
            case .cash: return PaymentMethod.cashID
            case .kb: return kbID
            case .shinhan: return shinhanID
            case .dad: return dadID
            case .none: return nil
            }
        }

        // 지난주에 다녀온 여행. 그때 쓴 돈을 이어 두어 일정 창에서 함께 보인다. 월초에는 1일보다 앞으로 가지 않는다
        let tripStart = thisMonth.day(max(1, today.day - 6), calendar: calendar)
        let tripEnd = thisMonth.day(min(today.day, tripStart.day + 1), calendar: calendar)
        let trip = CalendarEvent(
            title: "전주 여행",
            start: tripStart.date(calendar: calendar), end: tripEnd.date(calendar: calendar),
            isAllDay: true, color: .teal, location: "전주 한옥마을", createdAt: createdAt
        )

        // 직접 기록한 내역 (지지난달, 지난달, 이번 달 오늘까지)
        var transactions: [TransactionRecord] = []
        let plans: [(offset: Int, spends: [SampleSpend])] = [
            (-2, SampleSpend.twoMonthsAgo),
            (-1, SampleSpend.lastMonth),
            (0, SampleSpend.thisMonth),
        ]
        var stagger: TimeInterval = 0
        func record(_ spend: SampleSpend, on day: DayKey, link: EventLink? = nil) -> TransactionRecord {
            var date = CalendarMath.date(on: day, hour: spend.hour, minute: spend.minute, calendar: calendar)
            if date > now {
                // 오늘 아직 오지 않은 시각이면 조금 전으로 당긴다 (미래 내역 금지). 자정 직후라도 오늘 안에 둔다.
                stagger += 90
                date = max(startOfToday, now.addingTimeInterval(-stagger))
            }
            return TransactionRecord(
                kind: spend.kind,
                amount: spend.amount,
                title: spend.title,
                date: date,
                categoryID: categoryID(spend.category),
                paymentMethodID: spend.kind == .expense ? paymentID(spend.payment) : nil,
                eventLink: link,
                createdAt: date,
                updatedAt: date
            )
        }
        for plan in plans {
            let month = thisMonth.adding(months: plan.offset)
            var spends = plan.spends
            if plan.offset == 0 {
                spends = currentMonthSpends(from: plan.spends, today: today, now: now, calendar: calendar)
            }
            for spend in spends {
                transactions.append(record(spend, on: month.day(spend.day, calendar: calendar)))
            }
        }
        for spend in SampleSpend.trip {
            transactions.append(record(spend, on: spend.day == 1 ? tripStart : tripEnd, link: EventLink(eventID: trip.id)))
        }

        // 할부: 에어팟 (이번 달, 3개월), 노트북 (3달 전, 6개월)
        let airpodsDay = thisMonth.day(min(today.day, 6), calendar: calendar)
        var airpodsDate = CalendarMath.date(on: airpodsDay, hour: 15, minute: 20, calendar: calendar)
        if airpodsDate > now {
            airpodsDate = max(startOfToday, now.addingTimeInterval(-30 * 60))
        }
        transactions.append(TransactionRecord(
            kind: .expense,
            amount: 359_000,
            title: "에어팟",
            date: airpodsDate,
            categoryID: shopping,
            paymentMethodID: dadID,
            installment: Installment(months: 3),
            createdAt: airpodsDate,
            updatedAt: airpodsDate
        ))
        let laptopDay = thisMonth.adding(months: -3).day(20, calendar: calendar)
        let laptopDate = CalendarMath.date(on: laptopDay, hour: 14, minute: 0, calendar: calendar)
        transactions.append(TransactionRecord(
            kind: .expense,
            amount: 1_290_000,
            title: "노트북",
            date: laptopDate,
            categoryID: shopping,
            paymentMethodID: kbID,
            installment: Installment(months: 6),
            createdAt: laptopDate,
            updatedAt: laptopDate
        ))

        // 반복 내역 (지지난달부터)
        let ruleStart = thisMonth.adding(months: -2)
        let rules: [RecurringRule] = [
            RecurringRule(kind: .expense, title: "넷플릭스", amount: 17_000, categoryID: subscription, paymentMethodID: kbID,
                          dayOfMonth: 5, startMonth: ruleStart, createdAt: createdAt),
            RecurringRule(kind: .expense, title: "ChatGPT Plus", amount: 29_000, categoryID: subscription, paymentMethodID: kbID,
                          dayOfMonth: 12, startMonth: ruleStart, createdAt: createdAt),
            RecurringRule(kind: .expense, title: "유튜브 뮤직", amount: 11_990, categoryID: subscription, paymentMethodID: shinhanID,
                          dayOfMonth: 15, startMonth: ruleStart, createdAt: createdAt),
            RecurringRule(kind: .expense, title: "통신비", amount: 55_000, categoryID: phone, paymentMethodID: shinhanID,
                          dayOfMonth: 25, startMonth: ruleStart, createdAt: createdAt),
            RecurringRule(kind: .income, title: "용돈", amount: 500_000, categoryID: allowance,
                          dayOfMonth: 1, startMonth: ruleStart, createdAt: createdAt),
            RecurringRule(kind: .income, title: "알바비", amount: 420_000, categoryID: partTime,
                          dayOfMonth: 10, startMonth: ruleStart, createdAt: createdAt),
        ]
        data.recurringRules = rules

        // 반복 내역 중 날짜가 지난 것은 기록된 상태로
        let recorded = RecurringEngine.missingTransactions(rules: rules, existing: transactions, today: now, calendar: calendar)
        transactions.append(contentsOf: recorded)
        data.transactions = transactions

        // 일정
        func at(_ day: DayKey, _ hour: Int, _ minute: Int = 0) -> Date {
            CalendarMath.date(on: day, hour: hour, minute: minute, calendar: calendar)
        }
        func offsetDay(_ days: Int) -> DayKey {
            today.adding(days: days, calendar: calendar)
        }
        let partyTitle: String
        switch thisMonth.month {
        case 11, 12: partyTitle = "송년회"
        case 1: partyTitle = "신년회"
        default: partyTitle = "팀 회식"
        }

        data.events = [
            trip,
            CalendarEvent(
                title: "팀 회의",
                start: at(offsetDay(-21), 10), end: at(offsetDay(-21), 11),
                color: .blue, location: "3층 회의실", repeatRule: .weekly, alert: .minutes10, createdAt: createdAt
            ),
            CalendarEvent(
                title: "스터디",
                start: at(offsetDay(-14), 20), end: at(offsetDay(-14), 22),
                color: .green, location: "스터디카페", note: "알고리즘 2문제 풀어 오기", repeatRule: .weekly, createdAt: createdAt
            ),
            CalendarEvent(
                title: "치과",
                start: at(offsetDay(1), 16, 30), end: at(offsetDay(1), 17),
                color: .red, location: "연세바른치과", note: "스케일링", alert: .hour1, createdAt: createdAt
            ),
            CalendarEvent(
                title: "동기 모임",
                start: at(offsetDay(3), 19), end: at(offsetDay(3), 22),
                color: .purple, location: "강남역", alert: .hour1, createdAt: createdAt
            ),
            CalendarEvent(
                title: "엄마 생신",
                start: offsetDay(9).date(calendar: calendar), end: offsetDay(9).date(calendar: calendar),
                isAllDay: true, color: .pink, note: "케이크 예약하기", repeatRule: .yearly, alert: .day1, createdAt: createdAt
            ),
            CalendarEvent(
                title: "제주 여행",
                start: offsetDay(12).date(calendar: calendar), end: offsetDay(14).date(calendar: calendar),
                isAllDay: true, color: .cyan, location: "제주도", createdAt: createdAt
            ),
            CalendarEvent(
                title: partyTitle,
                start: at(offsetDay(18), 19), end: at(offsetDay(18), 22),
                color: .orange, location: "을지로", createdAt: createdAt
            ),
            CalendarEvent(
                title: "영화 보기",
                start: at(offsetDay(-10), 19, 30), end: at(offsetDay(-10), 21, 30),
                color: .mint, location: "CGV 용산", createdAt: createdAt
            ),
            CalendarEvent(
                title: "친구 결혼식",
                start: at(offsetDay(-25), 12), end: at(offsetDay(-25), 14),
                color: .yellow, location: "더채플앳청담", createdAt: createdAt
            ),
        ]
        // 날마다 따로 적은 같은 일정: 달력에서는 한 띠로 이어진다
        for offset in 5...7 {
            data.events.append(CalendarEvent(
                title: "기말고사",
                start: at(offsetDay(offset), 10), end: at(offsetDay(offset), 12),
                color: .indigo, location: "공학관", createdAt: createdAt
            ))
        }

        // 설정
        data.settings.defaultMonthlyBudget = 1_000_000
        data.settings.hasCompletedOnboarding = true

        DefaultData.ensureEssentials(&data)
        return data
    }

    /// 이번 달 내역: 오늘까지 날짜만. 월초라 너무 적으면 몇 개를 오늘로 당겨 채운다.
    private static func currentMonthSpends(from spends: [SampleSpend], today: DayKey, now: Date, calendar: Calendar) -> [SampleSpend] {
        var result = spends.filter { $0.day <= today.day }
        let minimumCount = 3
        if result.count < minimumCount {
            let extra = spends.filter { $0.day > today.day }.prefix(minimumCount - result.count)
            for spend in extra {
                var moved = spend
                moved.day = today.day
                result.append(moved)
            }
        }
        return result
    }
}

// MARK: - Sample templates

private enum SampleCategory {
    case food, cafe, transport, shopping, living, medical, culture, education, gift, travel, sideIncome
}

private enum SamplePayment {
    case cash, kb, shinhan, dad, none
}

private struct SampleSpend {
    var day: Int
    var hour: Int
    var minute: Int
    var title: String
    var amount: Won
    var category: SampleCategory
    var payment: SamplePayment
    var kind: TransactionKind

    init(_ day: Int, _ hour: Int, _ minute: Int, _ title: String, _ amount: Won, _ category: SampleCategory, _ payment: SamplePayment, kind: TransactionKind = .expense) {
        self.day = day
        self.hour = hour
        self.minute = minute
        self.title = title
        self.amount = amount
        self.category = category
        self.payment = payment
        self.kind = kind
    }

    static let twoMonthsAgo: [SampleSpend] = [
        SampleSpend(2, 12, 10, "김밥천국", 8_500, .food, .shinhan),
        SampleSpend(3, 8, 40, "스타벅스", 6_100, .cafe, .kb),
        SampleSpend(4, 9, 5, "교통카드 충전", 30_000, .transport, .shinhan),
        SampleSpend(6, 19, 30, "쿠팡", 32_800, .shopping, .kb),
        SampleSpend(8, 13, 0, "GS25", 4_300, .food, .cash),
        SampleSpend(9, 20, 10, "올리브영", 27_500, .shopping, .kb),
        SampleSpend(11, 12, 30, "회사 앞 국밥", 9_000, .food, .shinhan),
        SampleSpend(13, 15, 0, "메가커피", 2_000, .cafe, .shinhan),
        SampleSpend(15, 21, 0, "배달의민족", 24_900, .food, .kb),
        SampleSpend(17, 19, 0, "CGV", 15_000, .culture, .dad),
        SampleSpend(20, 10, 0, "중고거래 판매", 25_000, .sideIncome, .none, kind: .income),
        SampleSpend(21, 18, 40, "이마트", 58_200, .living, .kb),
        SampleSpend(23, 12, 20, "서브웨이", 8_900, .food, .shinhan),
        SampleSpend(26, 14, 0, "다이소", 7_000, .living, .cash),
        SampleSpend(28, 20, 0, "친구 생일 선물", 35_000, .gift, .kb),
    ]

    static let lastMonth: [SampleSpend] = [
        SampleSpend(1, 13, 0, "버거킹", 9_800, .food, .shinhan),
        SampleSpend(3, 8, 50, "스타벅스", 5_900, .cafe, .kb),
        SampleSpend(5, 19, 0, "쿠팡", 45_600, .shopping, .kb),
        SampleSpend(7, 12, 0, "김밥천국", 7_500, .food, .cash),
        SampleSpend(8, 23, 30, "카카오T 택시", 14_200, .transport, .kb),
        SampleSpend(10, 9, 0, "교통카드 충전", 30_000, .transport, .shinhan),
        SampleSpend(12, 20, 0, "무신사", 89_000, .shopping, .dad),
        SampleSpend(14, 13, 10, "투썸플레이스", 6_800, .cafe, .shinhan),
        SampleSpend(15, 18, 0, "중고거래 판매", 40_000, .sideIncome, .none, kind: .income),
        SampleSpend(16, 11, 0, "약국", 8_400, .medical, .cash),
        SampleSpend(18, 19, 30, "삼겹살 회식", 32_000, .food, .kb),
        SampleSpend(20, 15, 0, "교보문고", 18_000, .education, .shinhan),
        SampleSpend(22, 21, 0, "배달의민족", 21_500, .food, .kb),
        SampleSpend(24, 14, 30, "올리브영", 19_800, .shopping, .shinhan),
        SampleSpend(27, 12, 0, "GS25", 5_600, .food, .cash),
    ]

    static let thisMonth: [SampleSpend] = [
        SampleSpend(1, 12, 30, "김밥천국", 8_000, .food, .shinhan),
        SampleSpend(2, 8, 40, "스타벅스", 6_100, .cafe, .kb),
        SampleSpend(3, 18, 0, "지하철", 1_550, .transport, .shinhan),
        SampleSpend(5, 19, 20, "쿠팡", 27_900, .shopping, .kb),
        SampleSpend(7, 13, 0, "GS25", 3_800, .food, .cash),
        SampleSpend(9, 20, 0, "올리브영", 23_400, .shopping, .shinhan),
        SampleSpend(11, 12, 10, "회사 앞 국밥", 9_500, .food, .shinhan),
        SampleSpend(13, 15, 30, "메가커피", 2_000, .cafe, .shinhan),
        SampleSpend(15, 21, 10, "배달의민족", 26_000, .food, .kb),
        SampleSpend(17, 9, 0, "교통카드 충전", 30_000, .transport, .shinhan),
        SampleSpend(19, 19, 0, "CGV", 14_000, .culture, .dad),
        SampleSpend(21, 18, 30, "이마트", 38_400, .living, .kb),
        SampleSpend(23, 12, 0, "서브웨이", 8_900, .food, .shinhan),
        SampleSpend(25, 13, 0, "다이소", 5_000, .living, .cash),
        SampleSpend(27, 9, 0, "스타벅스", 5_900, .cafe, .kb),
    ]

    /// "전주 여행"에 이어 둔 지출. day 는 여행 며칠째인지 (1, 2)
    static let trip: [SampleSpend] = [
        SampleSpend(1, 8, 10, "KTX 승차권", 34_400, .transport, .kb),
        SampleSpend(1, 17, 0, "한옥 숙소", 58_000, .travel, .kb),
        SampleSpend(1, 18, 40, "비빔밥 저녁", 24_000, .food, .shinhan),
        SampleSpend(2, 11, 20, "한옥마을 카페", 9_800, .cafe, .shinhan),
    ]
}
