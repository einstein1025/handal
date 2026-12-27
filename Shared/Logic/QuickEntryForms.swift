import Foundation

/// 빠른 입력 한 줄을 무엇으로 적을지
enum QuickEntryForm: Hashable, Sendable {
    /// 지출이나 수입 한 건
    case transaction
    /// 고정 지출이나 고정 수입 (매달 저절로 적힌다)
    case recurring
    /// 캘린더의 일정
    case event
}

/// 사용자가 눌러서 정한 종류. 정하면 알아서 고르지 않고 그대로 읽는다.
struct QuickEntryChoice: Hashable, Sendable {
    var form: QuickEntryForm
    /// 일정이면 쓰지 않는다
    var kind: TransactionKind = .expense

    var title: String {
        switch form {
        case .transaction: return kind.displayName
        case .recurring: return kind.fixedName
        case .event: return "일정"
        }
    }

    static let all: [QuickEntryChoice] = [
        QuickEntryChoice(form: .transaction, kind: .expense),
        QuickEntryChoice(form: .transaction, kind: .income),
        QuickEntryChoice(form: .recurring, kind: .expense),
        QuickEntryChoice(form: .recurring, kind: .income),
        QuickEntryChoice(form: .event),
    ]
}

/// 지출·고정 지출·일정 가운데 무엇인지 알아내고, 고정 지출과 일정을 읽는다 (사용자 요청 2026-12-27).
///
///     "점심 12000원"                 → 지출
///     "매달 5일 넷플릭스 17000"       → 고정 지출
///     "유튜브 구독 14900 15일"        → 고정 지출
///     "내일 3시 치과"                 → 일정
extension QuickEntryParser {
    // MARK: - Form

    /// 매달 나가거나 들어온다는 말
    /// ("고정 비용", "고정비용이", "정기 결제로". 긴 말은 이름에 붙여 적어도 알아듣는다: "아이클라우드고정비용", "관리비자동이체". "비정기지출"은 아니다)
    static let fixedWords = #"(?:(?<![가-힣])(?:고정\s(?:지출|수입|비용|비|금액|요금|결제|납부|이체|구독료?)|고정비|정기\s(?:결제|구독료?|납부|이체|지출)|자동\s(?:결제|이체|납부)|월정액|고정(?=(?:으로|로)?(?:[\s0-9,.:]|$)))|(?:(?<!비)|(?<=[가-힣]비))(?:고정(?:지출|수입|비용|금액|요금|결제|납부|이체|구독료?)|정기(?:결제|구독료?|납부|이체|지출)|자동(?:결제|이체|납부)))"# + wordEnd
    static let subscriptionWord = #"구독\s?(?:료|비용|비|요금|결제)?"# + wordEnd
    static let monthlyWords = #"(?<![가-힣])(?:매달|매월|달마다|다달이|월마다)(?:마다|에)?(?=[\s0-9,.:]|$)"#
    /// "월 17,000원", "한 달에 17,000원"
    static let monthlyPrice = #"(?<![가-힣0-9])(?:월|한\s?달에)\s?(?=[0-9][0-9,.]*\s*(?:만|천|원)|[0-9][0-9,]{3,})"#
    /// 뒤에 붙는 토씨까지 함께 지운다 ("고정 비용이", "정기결제로")
    private static let wordEnd = #"(?:으로|로|이|가|은|는|을|를|에)?(?=[\s0-9,.:]|$)"#

    /// 돈이 나가거나 들어온다는 말. 이름이 아니므로 고정 지출·수입의 제목에 남기지 않는다 ("아이클라우드로 고정 비용이 매달 나간다").
    /// 매달 되풀이되는 줄에서만 본다. "내일 7시 동생 들어와"는 일정이다
    private static let leavingWords: Set<String> = [
        "나간다", "나가", "나가요", "나감", "나가는", "나가는거", "나가는것", "나갈",
        "빠져나간다", "빠져나가", "빠져나가요", "빠져나감", "빠져나가는", "빠져", "빠져요", "빠진다", "빠짐",
        "드려", "드려요", "드린다",
    ]
    static let comingWords: Set<String> = ["들어온다", "들어와", "들어와요", "들어옴", "들어오는", "들어오는거", "들어오는것"]
    private static let movingWords = leavingWords.union(comingWords)
    private static let askingWords: Set<String> = ["등록해줘", "추가해줘", "해줘"]
    private static let addingWords: Set<String> = ["등록", "추가"]
    /// 줄 끝에 붙어 있어도 이름으로 세지 않는 말
    private static let recurringEndings = fillers.union(movingWords).union(askingWords).union(addingWords).union(["부터", "마다"])

    /// 금액 없이 "매달"만 적었을 때 일정이 아니라 돈으로 보는 말
    private static let billWords = [
        "월세", "관리비", "통신비", "보험", "보험료", "적금", "대출", "이자", "요금", "회비", "렌탈", "전기세", "수도세", "가스비", "학원비",
    ]

    private static let eventWords = [
        "약속", "예약", "모임", "회의", "미팅", "생일", "시험", "고사", "발표", "면접", "수업", "강의", "여행", "결혼식", "콘서트", "공연",
        "마감", "제출", "방문", "행사", "파티", "데이트", "회식", "동창회", "세미나", "스터디", "과제", "상담", "진료", "검진", "졸업식",
        "입학식", "축제", "개강", "종강", "방학", "휴가", "출장", "이사", "기념일", "제사", "만나기",
    ]

    /// 날짜만 적고 금액을 아직 안 적었을 때, 지출을 적는 중이라고 보는 카테고리
    private static let everydayCategories: Set<String> = ["식비", "카페", "교통", "쇼핑", "생활", "구독", "통신"]

    static func form(of clean: String, context: Context) -> QuickEntryForm {
        var text = QuickText(clean)
        let hasMethod = takeMethod(&text, methods: context.methods) != nil
        if takeInstallment(&text) != nil { return .transaction }

        let isStopping = text.first("해지|취소|환불") != nil
        // "이번 한 달에 30만원 썼어"는 이미 쓴 돈이다
        let patterns = [fixedWords, subscriptionWord] + (text.first("썼") == nil ? [monthlyPrice] : [])
        let isFixed = patterns.contains { text.first($0) != nil }
        if isFixed && !isStopping { return .recurring }
        let isMonthly = text.first(monthlyWords) != nil
        // "월세 25일마다 50만원"
        let isEachDay = text.first(#"(?:[0-9]\s*일|말일)\s?마다(?=\s|$)"#) != nil

        var rest = text
        let found = QuickScheduleParser.take(&rest, today: context.today, calendar: context.calendar)
        let money = takeAmount(&rest, maxAmount: context.maxAmount)
        let words = cleaned(rest.string.split(separator: " ").map(String.init))
        let title = words.joined(separator: " ")

        if isMonthly {
            // "월세가 매달 나간다"도 월세로 본다
            let names = withoutParticles(words)
            let isBill = money != nil || hasMethod || contains(billWords, in: names)
                || kind(of: names, hasPlus: false) == .income || SubscriptionFinder.hasSubscriptionName(title)
            return isBill ? .recurring : .event
        }
        if isEachDay, let money, money.isSure { return .recurring }
        // "3시 스터디룸 102"의 102처럼 작은 수는 시각이 있으면 금액으로 보지 않는다
        if let money, money.isSure || !found.hasTime { return .transaction }
        if hasMethod { return .transaction }
        if title.isEmpty { return found.meal != nil ? .event : .transaction }
        if contains(eventWords, in: words) { return .event }
        if kind(of: words, hasPlus: false) == .income { return .transaction }
        if found.hasTime || found.isRepeating { return .event }

        let expenses = context.categories.filter { $0.kind == .expense }
        let isEveryday = keywordCategory(for: title, in: expenses).map { everydayCategories.contains($0.name) } ?? false
        if let day = found.day {
            // "오늘 점심"이나 "어제 병원"은 금액을 마저 적으려는 것, "내일 점심"은 약속
            return day < context.today || (isEveryday && day == context.today) ? .transaction : .event
        }
        return context.prefersEvents && !isEveryday ? .event : .transaction
    }

    // MARK: - Recurring

    static func recurringItem(_ clean: String, line: Int, context: Context, kind forced: TransactionKind?) -> QuickEntryItem {
        var text = QuickText(clean)
        let written = takeMethod(&text, methods: context.methods)
        // "고정 수입", "고정 지출", "고정 비용"은 적은 그대로 따른다
        var spoken: TransactionKind? = nil
        if text.first(#"고정\s?수입"#) != nil {
            spoken = .income
        } else if text.first(#"고정\s?(?:지출|비)"#) != nil {
            spoken = .expense
        }
        let hasFixedWord = text.first(fixedWords) != nil
        // "정기구독료"는 아래에서 통째로 지워지므로 먼저 본다
        let hasSubscriptionWord = text.first(subscriptionWord) != nil
        for pattern in [fixedWords, monthlyWords, monthlyPrice] {
            while let match = text.first(pattern) {
                text.remove(match.range)
            }
        }
        // "유튜브 구독"은 유튜브로 적는다. 구독이라고만 적었으면 그대로 둔다
        if let match = text.first(subscriptionWord) {
            text.remove(match.range)
        }

        if let match = text.first(#"(?<=일)부터(?=\s|$)"#) {
            text.remove(match.range)
        }
        var day = context.defaultDay
        var dayOfMonth = day.day
        var startMonth: MonthKey? = nil
        if let match = text.first(dayStart + #"(?:말일|월말|마지막\s?날)(?:마다|에)?(?=\s|$)"#) {
            text.remove(match.range)
            dayOfMonth = 31
        } else if text.first(#"[0-9]\s*[월/]\s*[0-9]"#) != nil, let exact = takeDay(&text, context: context) {
            // "1월 5일부터 매달"처럼 달까지 적었으면 그 달부터
            day = exact
            dayOfMonth = exact.day
            startMonth = exact.monthKey
        } else if let match = text.first(dayStart + #"([0-9]{1,2})\s*일(?:마다|날|에)?(?=\s|$)"#),
                  let number = match.int(0), (1...31).contains(number) {
            text.remove(match.range)
            dayOfMonth = number
        } else if let written = takeDay(&text, context: context) {
            day = written
            dayOfMonth = written.day
        }

        let money = takeAmount(&text, maxAmount: context.maxAmount)
        var rawWords = text.string.split(separator: " ").map(String.init)
        let kind = forced ?? spoken ?? recurringKind(rawWords, hasPlus: money?.hasPlus ?? false)
        var short: UUID? = nil
        if kind == .expense, written == nil {
            // "아빠 넷플릭스"는 아빠가 보는 넷플릭스일 수 있어서 앞에 적은 것은 보지 않는다
            short = takeShortMethod(
                &rawWords, amountIndex: wordIndex(of: money, in: text), endings: recurringEndings, takesFront: false, context: context
            )
        }
        var title = tidied(recurringTitle(rawWords, hasFixedWord: hasFixedWord).split(separator: " ").map(String.init)).joined(separator: " ")
        if title.isEmpty && hasSubscriptionWord {
            title = "구독"
        }

        let categories = context.categories.filter { $0.kind == kind }
        var categoryID = category(for: title, kind: kind, categories: categories, memory: context.memory)
        let isUnknown = categoryID == nil || categories.first { $0.id == categoryID }?.name == "기타"
        if kind == .expense, isUnknown, hasSubscriptionWord || SubscriptionFinder.hasSubscriptionName(title),
           let subscription = categories.first(where: { $0.name == "구독" }) {
            categoryID = subscription.id
        }
        return QuickEntryItem(
            line: line,
            kind: kind,
            amount: money?.value,
            title: title,
            day: day,
            categoryID: categoryID,
            paymentMethodID: kind == .expense ? method(written ?? short, title: title, kind: kind, context: context) : nil,
            form: .recurring,
            dayOfMonth: dayOfMonth,
            startMonth: startMonth
        )
    }

    /// 나간다고 적었으면 지출, 들어온다고 적었으면 수입 ("부모님 용돈 매달 20만원 나감"은 지출)
    private static func recurringKind(_ rawWords: [String], hasPlus: Bool) -> TransactionKind {
        let words = cleaned(rawWords)
        if words.contains(where: { comingWords.contains($0) }) { return .income }
        if words.contains(where: { leavingWords.contains($0) }) { return .expense }
        // "월급은 매달 25일"도 월급이다
        return kind(of: withoutParticles(rawWords), hasPlus: hasPlus)
    }

    /// "용돈으로 넷플릭스"의 "용돈으로"는 들어오는 돈이 아니라 그 돈으로 낸다는 말이라 그대로 둔다
    private static func withoutParticles(_ words: [String]) -> [String] {
        words.map { $0.hasSuffix("로") && words.count > 1 ? $0 : withoutParticle($0) }
    }

    /// 이름만 남긴다: "아이클라우드로 고정 비용이 매달 나간다" → "아이클라우드"
    /// - Parameter hasFixedWord: "고정 비용" 같은 말이 있었는지. 없으면 "추가 데이터"의 "추가"는 이름이다
    private static func recurringTitle(_ rawWords: [String], hasFixedWord: Bool) -> String {
        let written = cleaned(rawWords).filter { $0 != "부터" && $0 != "마다" && !askingWords.contains($0) }
        var words: [String] = []
        for (index, word) in written.enumerated() where !movingWords.contains(word) {
            // "나가는 돈", "나가는 거", "돈이 나간다"
            if index > 0, movingWords.contains(written[index - 1]),
               ["돈", "돈은", "돈이", "거", "거는", "건", "게", "것", "것은", "날", "날은", "날이", "비용", "비용은", "금액"].contains(word) { continue }
            if index + 1 < written.count, movingWords.contains(written[index + 1]), ["돈", "돈이"].contains(word) { continue }
            words.append(word)
        }
        while let first = words.first, words.count > 1, first == "등록" || (hasFixedWord && first == "추가") { words.removeFirst() }
        while let last = words.last, addingWords.contains(last) { words.removeLast() }
        // "넷플릭스 요금이"는 넷플릭스로 적는다. "통신 요금이"는 "통신 요금"
        let fees = ["비용", "요금", "이용료", "사용료"]
        if let last = words.last, let fee = fees.first(where: { last.hasPrefix($0) }),
           ["이", "가", "은", "는", "을", "를"].contains(String(last.dropFirst(fee.count))) {
            words[words.count - 1] = fee
        }
        if words.count > 1, let last = words.last, fees.contains(last),
           SubscriptionFinder.hasSubscriptionName(words.dropLast().joined(separator: " ")) {
            words.removeLast()
        }
        if let last = words.last {
            words[words.count - 1] = withoutParticle(last)
        }
        return words.joined(separator: " ")
    }

    /// 토씨를 떼면 아는 이름이 되는 말만 뗀다 ("아이클라우드로" → "아이클라우드", "피자 가게로"는 그대로)
    private static func withoutParticle(_ word: String) -> String {
        if isKnownName(word) || billWords.contains(word) { return word }
        for particle in ["으로", "로", "이", "가", "은", "는", "을", "를", "에"] where word.hasSuffix(particle) {
            let name = String(word.dropLast(particle.count))
            if isKnownName(name) || billWords.contains(name) { return name }
        }
        return word
    }

    // MARK: - Event

    static func eventItem(_ clean: String, line: Int, context: Context) -> QuickEntryItem {
        var text = QuickText(clean)
        let found = QuickScheduleParser.take(&text, today: context.today, calendar: context.calendar)
        return QuickEntryItem(
            line: line,
            kind: .expense,
            amount: nil,
            title: ShopName.natural(QuickScheduleParser.title(from: text, meal: found.meal)),
            day: found.day ?? context.defaultDay,
            form: .event,
            schedule: found.schedule
        )
    }
}
