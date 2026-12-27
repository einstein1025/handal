import Foundation

/// 빠른 입력 한 줄에서 알아낸 것 ("오늘 점심 12000원 아빠카드")
struct QuickEntryItem: Identifiable, Hashable, Sendable {
    /// 적은 글에서 몇 번째 줄인지 (0부터, 빈 줄도 센다)
    var line: Int
    var kind: TransactionKind
    /// nil = 금액을 찾지 못했다
    var amount: Won?
    /// 날짜·금액·결제수단을 뺀 나머지 말
    var title: String
    var day: DayKey
    var categoryID: UUID? = nil
    /// 지출일 때만
    var paymentMethodID: UUID? = nil
    /// "3개월 할부"라고 적은 개월 수. 신용카드일 때만 쓴다 (`installment(with:)`)
    var installmentMonths: Int? = nil
    /// 지출·수입인지, 고정 지출·수입인지, 일정인지
    var form: QuickEntryForm = .transaction
    /// 고정 지출·수입: 매달 며칠 (31 = 말일)
    var dayOfMonth: Int? = nil
    /// 고정 지출·수입: "1월 5일부터"처럼 달까지 적었을 때 시작하는 달 (nil = 이번 달)
    var startMonth: MonthKey? = nil
    /// 일정: 시각·며칠 동안·반복 (시작하는 날은 `day`)
    var schedule: QuickSchedule? = nil

    var id: Int { line }

    var choice: QuickEntryChoice { QuickEntryChoice(form: form, kind: form == .event ? .expense : kind) }

    /// 이 결제수단으로 저장할 할부 정보 (신용카드가 아니면 nil)
    func installment(with method: PaymentMethod?) -> Installment? {
        guard kind == .expense, method?.kind == .credit, let installmentMonths else { return nil }
        return Installment(months: installmentMonths)
    }
}

/// 전에 같은 이름으로 적을 때 고른 카테고리와 결제수단
struct QuickEntryMemory: Sendable {
    fileprivate var categories: [String: UUID] = [:]
    fileprivate var methods: [String: UUID] = [:]
    fileprivate var knownTitles: Set<String> = []

    init() {}

    /// 최근 내역부터 본다. 저절로 적힌 고정 지출·수입은 뺀다.
    init(transactions: [TransactionRecord], limit: Int = 2_000) {
        let recent = transactions
            .filter { $0.recurringRuleID == nil && !$0.title.isEmpty }
            .sorted { $0.date > $1.date }
            .prefix(limit)
        for record in recent {
            let key = QuickEntryMemory.key(record.title, kind: record.kind)
            knownTitles.insert(key)
            if categories[key] == nil, let id = record.categoryID { categories[key] = id }
            if methods[key] == nil, let id = record.paymentMethodID { methods[key] = id }
        }
    }

    fileprivate static func key(_ title: String, kind: TransactionKind) -> String {
        // 전에 "씨유"로 적어 둔 것도 "CU"와 같은 이름으로 본다
        kind.rawValue + "|" + ShopName.natural(title).lowercased().filter { !$0.isWhitespace }
    }
}

/// 대충 적은 한 줄에서 날짜·금액·결제수단·카테고리를 찾아낸다. 남은 말이 내용이 된다.
///
///     "오늘 점심 12000원 아빠카드"          → 오늘, 점심, 12,000원, 아빠카드, 식비
///     "지에스25 6000원 아빠"               → GS25, 6,000원, 아빠카드
///     "치킨 2만 3천"                       → 치킨, 23,000원
///     "에어팟 30만 3개월 할부 아빠카드"     → 할부 3개월
///     "월급 250만"                         → 수입
///
/// 순서: 결제수단 → 할부 → 날짜 → 금액 (이름 안의 숫자나 "12월 3일"을 금액으로 읽지 않으려고) → 줄여 적은 결제수단.
enum QuickEntryParser {
    struct Context: Sendable {
        var today: DayKey
        /// 날짜를 안 적은 줄에 쓸 날
        var defaultDay: DayKey
        var calendar: Calendar = .app
        /// 보관하지 않은 것만 넣는다
        var methods: [PaymentMethod] = []
        /// 보관하지 않은 것만 넣는다
        var categories: [LedgerCategory] = []
        var memory = QuickEntryMemory()
        /// 결제수단을 안 적은 지출에 쓸 것 (가장 최근에 쓴 것)
        var defaultMethodID: UUID? = nil
        var maxAmount: Won = 999_999_999
        /// 캘린더에서 열었으면 true: 금액도 날짜도 없는 줄을 일정으로 본다
        var prefersEvents = false
    }

    /// 줄마다 하나씩. 빈 줄은 건너뛴다.
    /// - Parameter choices: 사용자가 종류를 눌러서 정한 줄
    static func items(from text: String, context: Context, choices: [Int: QuickEntryChoice] = [:]) -> [QuickEntryItem] {
        lines(of: text).enumerated().compactMap { index, line in
            item(from: line, line: index, context: context, choice: choices[index])
        }
    }

    static func lines(of text: String) -> [String] {
        text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
    }

    static func item(
        from line: String,
        line index: Int = 0,
        context: Context,
        choice: QuickEntryChoice? = nil
    ) -> QuickEntryItem? {
        let clean = line.precomposedStringWithCanonicalMapping
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        guard !clean.isEmpty else { return nil }

        switch choice?.form ?? form(of: clean, context: context) {
        case .transaction:
            return transactionItem(clean, line: index, context: context, kind: choice?.kind)
        case .recurring:
            return recurringItem(clean, line: index, context: context, kind: choice?.kind)
        case .event:
            return eventItem(clean, line: index, context: context)
        }
    }

    // MARK: - One expense or income

    private static func transactionItem(
        _ clean: String,
        line index: Int,
        context: Context,
        kind forced: TransactionKind?
    ) -> QuickEntryItem {
        var text = QuickText(clean)
        let written = takeMethod(&text, methods: context.methods)
        let months = takeInstallment(&text)
        let day = takeDay(&text, context: context) ?? context.defaultDay
        let money = takeAmount(&text, maxAmount: context.maxAmount)

        var rawWords = text.string.split(separator: " ").map(String.init)
        var words = cleaned(rawWords)
        // "30만원 들어와"처럼 금액이 있고 그 말로 끝나면 수입
        let isComing = money != nil && comingWords.contains(words.last ?? "")
        var kind = forced ?? (isComing ? TransactionKind.income : self.kind(of: rawWords, hasPlus: money?.hasPlus ?? false))
        var title = words.joined(separator: " ")
        // "+"나 "받음" 같은 말이 없어도 늘 수입으로만 적던 이름이면 수입으로 본다
        if forced == nil, kind == .expense, !title.isEmpty,
           context.memory.knownTitles.contains(QuickEntryMemory.key(title, kind: .income)),
           !context.memory.knownTitles.contains(QuickEntryMemory.key(title, kind: .expense)) {
            kind = .income
        }
        var short: UUID? = nil
        if kind == .expense, written == nil {
            short = takeShortMethod(
                &rawWords, amountIndex: wordIndex(of: money, in: text), endings: fillers, takesFront: true, context: context
            )
        }
        words = tidied(cleaned(rawWords))
        title = words.joined(separator: " ")

        let categories = context.categories.filter { $0.kind == kind }
        // "스타벅스 카페"처럼 끝에 덧붙인 카테고리 이름은 내용에서 뺀다 (빼도 같은 카테고리일 때만)
        if words.count > 1, let last = words.last,
           let named = categories.first(where: { $0.name == last }) {
            let shorter = words.dropLast().joined(separator: " ")
            if keywordCategory(for: shorter, in: categories)?.id == named.id {
                title = shorter
            }
        }
        let categoryID = category(for: title, kind: kind, categories: categories, memory: context.memory)

        var methodID: UUID? = nil
        var installment: Int? = nil
        if kind == .expense {
            methodID = method(written ?? short, title: title, kind: kind, context: context)
            if let months, Installment.monthsRange.contains(months) {
                installment = months
            }
        }

        return QuickEntryItem(
            line: index,
            kind: kind,
            amount: money?.value,
            title: title,
            day: day,
            categoryID: categoryID,
            paymentMethodID: methodID,
            installmentMonths: installment
        )
    }

    // MARK: - Payment method

    /// 적은 것 → 전에 같은 이름에 쓴 것 → 가장 최근에 쓴 것
    static func method(_ written: UUID?, title: String, kind: TransactionKind, context: Context) -> UUID? {
        let remembered = context.memory.methods[QuickEntryMemory.key(title, kind: kind)]
            .flatMap { id in context.methods.contains { $0.id == id } ? id : nil }
        return written ?? remembered ?? context.defaultMethodID
    }

    /// 이름 앞: 줄의 맨 앞, 띄어쓰기, 숫자나 "원" ("12000원아빠카드")
    private static let nameStart = #"(?:^|(?<=[\s0-9원,/]))"#
    /// 이름 뒤: "아빠카드로", "아빠카드 12000", "아빠카드12000"
    private static let nameEnd = #"(?:\s?(?:것으로|걸로|껄로|꺼로|거로)|으로|로|에서|에|꺼|거)?(?=[\s0-9,/]|$)"#

    static func takeMethod(_ text: inout QuickText, methods: [PaymentMethod]) -> UUID? {
        var best: (length: Int, match: QuickText.Match, id: UUID)? = nil
        // "아빠 신용카드", "내 체크카드", "카뱅카드"처럼 줄인 이름에 카드를 붙인 것. 하나로 정해지는 것만
        var shorts: [String: Int] = [:]
        for method in methods where method.kind != .cash {
            for short in shortNames(of: method) { shorts[short, default: 0] += 1 }
        }
        for method in methods {
            let name = method.name.precomposedStringWithCanonicalMapping.filter { !$0.isWhitespace }
            guard !name.isEmpty else { continue }
            var names = [name]
            if method.kind != .cash && !name.hasSuffix("카드") {
                names.append(name + "카드")
            }
            if method.kind != .cash {
                names += shortNames(of: method).filter { shorts[$0] == 1 }.map { $0 + "카드" }
            }
            for candidate in names where candidate.count > (best?.length ?? 0) {
                // 띄어쓰기는 다르게 적어도 된다 ("내 카드" = "내카드")
                let letters = candidate.map { NSRegularExpression.escapedPattern(for: String($0)) }
                let pattern = nameStart + letters.joined(separator: #"\s*"#) + nameEnd
                if let match = text.first(pattern) {
                    best = (candidate.count, match, method.id)
                }
            }
        }
        if let best {
            text.remove(best.match.range)
            return best.id
        }
        // 이름을 줄여 적은 카드: "국민카드" → "KB국민 톡톡". 하나로 정해질 때만 알아듣는다
        guard let match = text.first(nameStart + #"([가-힣A-Za-z]+?)\s?카드"# + nameEnd),
              let word = match.groups[0]?.lowercased() else { return nil }
        let found: [PaymentMethod]
        switch word {
        case "신용": found = methods.filter { $0.kind == .credit }
        case "체크": found = methods.filter { $0.kind == .debit }
        default:
            guard word.count >= 2 else { return nil }
            found = methods.filter { method in
                method.kind != .cash && method.name.lowercased().filter { !$0.isWhitespace }.contains(word)
            }
        }
        guard found.count == 1, let method = found.first else { return nil }
        text.remove(match.range)
        return method.id
    }

    // MARK: - Short payment method name

    /// 카드 이름 끝에 붙는 말. 떼고 적어도 알아듣는다 ("아빠카드" → "아빠")
    private static let methodEndings = ["신용카드", "체크카드", "카드", "통장", "계좌", "은행", "뱅크"]
    /// "아빠로", "아빠 걸로": 그것으로 냈다는 말. 긴 것부터 본다
    private static let payingEndings = ["것으로", "걸로", "껄로", "꺼로", "거로", "으로", "로"]
    /// "아빠 거", "내꺼"
    private static let owningEndings = ["거", "꺼", "것"]
    /// 카드 이름이지만 "커피 하나", "우리 점심"처럼 흔히 쓰는 말. 금액 뒤에 적었을 때만 카드로 본다
    private static let everydayWords: Set<String> = ["하나", "우리"]
    private static let people: Set<String> = [
        "아빠", "엄마", "아버지", "어머니", "부모님", "할머니", "할아버지", "형", "누나", "언니", "오빠", "동생", "남편", "아내", "와이프",
        "신랑", "아들", "딸", "이모", "삼촌", "고모", "남친", "여친", "친구",
    ]
    /// 이런 말이 있으면 "아빠"는 카드가 아니라 사람이다 ("선물 5만원 아빠")
    private static let giftWords = [
        "선물", "용돈", "생신", "생일", "환갑", "칠순", "효도", "어버이날", "카네이션", "기프티콘", "송금", "이체", "드림", "드렸", "드려",
        "줬음", "줬어", "보냄", "보냈", "갚", "빌려", "빌린",
    ]
    /// 은행·페이를 줄여 부르는 말
    private static let nicknames = [
        "카카오뱅크": "카뱅", "토스뱅크": "토뱅", "케이뱅크": "케뱅", "네이버페이": "네페", "카카오페이": "카페이",
    ]

    /// 이름을 줄여 적은 결제수단: "GS25 6000원 아빠" → 아빠카드 (사용자 요청 2026-12-28). 알아들은 말은 지운다.
    ///
    /// "아빠 선물"의 아빠까지 카드로 보지 않게, 내는 말이 붙은 것("아빠로")과 줄의 마지막 낱말, 가게 바로 앞에 적은 것만 본다.
    /// - Parameters:
    ///   - amountIndex: 금액 뒤에 적은 말이 시작하는 자리 (nil = 금액이 없다)
    ///   - endings: 끝에 붙어 있어도 이름으로 세지 않는 말
    ///   - takesFront: "아빠 GS25"처럼 가게 앞에 적은 것도 볼지
    static func takeShortMethod(
        _ words: inout [String],
        amountIndex: Int?,
        endings: Set<String>,
        takesFront: Bool,
        context: Context
    ) -> UUID? {
        // "6000원(아빠)", "아빠!"도 알아듣는다
        let marks = edgeMarks.union(CharacterSet(charactersIn: "()[]!~&"))
        let plain = words.map { $0.trimmingCharacters(in: marks).lowercased() }
        let places = plain.indices.filter { !plain[$0].isEmpty && plain[$0] != "지출" }
        var named = places.filter { !endings.contains(plain[$0]) }
        // "GS25 6000원 아빠 식비"처럼 끝에 덧붙인 카테고리 이름
        if let tail = named.last, isAfter(tail, amountIndex), !["선물", "여행"].contains(plain[tail]),
           context.categories.contains(where: { $0.kind == .expense && $0.name == plain[tail] }) {
            named.removeLast()
        }
        guard let last = named.last else { return nil }

        // 내는 말이 붙은 것: "아빠로", "아빠 걸로", "아빠가 긁음", "생활비에서"
        for (order, place) in places.enumerated().reversed() {
            let next: Int? = order + 1 < places.count ? places[order + 1] : nil
            let isLate = isAfter(place, amountIndex)
            var written = ""
            var allowsPart = true
            var used = [place]
            if let next, payingEndings.contains(plain[next]) {
                written = plain[place]
                used.append(next)
            } else if let ending = payingEndings.first(where: { plain[place].hasSuffix($0) }) {
                written = String(plain[place].dropLast(ending.count))
            } else if isLate, plain[place].hasSuffix("에서") {
                written = String(plain[place].dropLast(2))
                allowsPart = false
            } else if isLate, plain[place].hasSuffix("가"), let next, fillers.contains(plain[next]) {
                written = String(plain[place].dropLast())
                allowsPart = false
            }
            guard !written.isEmpty, isLate || !everydayWords.contains(written),
                  let id = shortMethod(written, allowsPart: allowsPart, context: context) else { continue }
            for index in used { words[index] = "" }
            return id
        }

        // 금액 바로 뒤에 "카드"라고만 적은 것은 이름이 아니다
        if named.count > 1, last == amountIndex, plain[last] == "카드" || plain[last] == "카드로" {
            words[last] = ""
            return nil
        }

        // 두 낱말로 적은 것: "GS25 6000원 아빠 신한", "점심 6000 신한 체크"
        if named.count > 2 {
            let previous = named[named.count - 2]
            if isAfter(previous, amountIndex),
               let id = shortMethod(plain[previous] + plain[last], allowsPart: false, context: context) {
                words[previous] = ""
                words[last] = ""
                return id
            }
        }

        // 마지막 낱말: "GS25 6000원 아빠", "GS25 아빠 6000원", "GS25 6000원 아빠 거"
        var place = last
        var used = [last]
        var name = plain[last]
        if isAfter(last, amountIndex) {
            if owningEndings.contains(name), named.count > 1 {
                place = named[named.count - 2]
                used.append(place)
                name = plain[place]
            } else if let ending = owningEndings.first(where: { name.hasSuffix($0) && name.count > $0.count }),
                      shortMethod(name, allowsPart: false, context: context) == nil {
                name = String(name.dropLast(ending.count))
            }
        }
        let rest = named.filter { !used.contains($0) }
        // "엄마 생활비 50만원"의 생활비는 통장이 아니라 보낸 돈이다
        let isLivingCost = name == "생활비" && !isAfter(place, amountIndex)
        if !rest.isEmpty, !isLivingCost, isMethodWord(name, at: place, among: rest, in: plain, amountIndex: amountIndex, context: context),
           let id = shortMethod(name, allowsPart: isAfter(place, amountIndex), context: context) {
            for index in used { words[index] = "" }
            return id
        }

        // 가게 바로 앞: "아빠 GS25 6000원"
        guard takesFront, let first = named.first, named.count > 1, !everydayWords.contains(plain[first]) else { return nil }
        let others = Array(named.dropFirst())
        guard startsWithShop(others.map { plain[$0] }),
              isMethodWord(plain[first], at: first, among: others, in: plain, amountIndex: amountIndex, context: context),
              let id = shortMethod(plain[first], allowsPart: false, context: context) else { return nil }
        words[first] = ""
        return id
    }

    /// 금액 뒤에 적은 낱말인지
    private static func isAfter(_ place: Int, _ amountIndex: Int?) -> Bool {
        amountIndex.map { place >= $0 } ?? false
    }

    /// 내는 말 없이 적은 낱말을 결제수단으로 봐도 되는지
    private static func isMethodWord(
        _ name: String,
        at place: Int,
        among rest: [Int],
        in plain: [String],
        amountIndex: Int?,
        context: Context
    ) -> Bool {
        if everydayWords.contains(name), !isAfter(place, amountIndex) { return false }
        // "티셔츠 3만 무신사"의 무신사는 가게, "택시 9000 교통"의 교통은 카테고리다
        if Brand.named(in: name) != nil || context.categories.contains(where: { $0.name == name }) { return false }
        guard people.contains(name) else { return true }
        // "친구 선물 20000 아빠"는 받는 사람이 따로 있으니 아빠가 낸 것이다
        let hasReceiver = isAfter(place, amountIndex)
            && rest.contains { !isAfter($0, amountIndex) && people.contains(plain[$0]) }
        let isGift = rest.contains { index in giftWords.contains { plain[index].contains($0) } || plain[index] == "줌" }
        if isGift && !hasReceiver { return false }
        // "외식 엄마 아빠", "저녁 엄마랑 아빠": 함께 간 사람
        guard let before = rest.last(where: { $0 < place }), isAfter(before, amountIndex) == isAfter(place, amountIndex) else { return true }
        let company = plain[before]
        if people.contains(company) || company.hasSuffix("랑") || company.hasSuffix("하고") { return false }
        return !((company.hasSuffix("와") || company.hasSuffix("과")) && people.contains(String(company.dropLast())))
    }

    /// "스타벅스 라떼", "파리 바게뜨 빵"은 맞고 "점심 스타벅스"는 아니다
    private static func startsWithShop(_ words: [String]) -> Bool {
        guard let first = words.first else { return false }
        if Brand.named(in: ShopName.natural(first)) != nil { return true }
        guard words.count > 1, Brand.named(in: ShopName.natural(words[1])) == nil else { return false }
        return Brand.named(in: ShopName.natural(first + " " + words[1])) != nil
    }

    /// 줄인 이름이 가리키는 결제수단. 여럿이면 그 가운데 가장 최근에 쓴 것이 있을 때만 고른다.
    /// - Parameter allowsPart: "국민" → "KB국민 톡톡"처럼 이름의 가운데만 적은 것도 볼지
    private static func shortMethod(_ name: String, allowsPart: Bool, context: Context) -> UUID? {
        let methods = context.methods.filter { $0.kind != .cash }
        var found = methods.filter { shortNames(of: $0).contains(name) }
        // "축의금 5만원 드림"의 드림은 "신한 딥드림"이 아니다
        if found.isEmpty, allowsPart, name.count >= 2, !methodEndings.contains(name), !expenseWords.contains(name) {
            switch name {
            case "신용": found = methods.filter { $0.kind == .credit }
            case "체크": found = methods.filter { $0.kind == .debit }
            default:
                found = methods.filter {
                    $0.name.precomposedStringWithCanonicalMapping.lowercased().filter { !$0.isWhitespace }.contains(name)
                }
            }
        }
        if found.count > 1 {
            return found.first { $0.id == context.defaultMethodID }?.id
        }
        return found.first?.id
    }

    /// "아빠카드" → 아빠, "신한 딥드림 체크카드" → 신한딥드림·신한 (뒤에 체크·신용을 붙인 것도: 아빠체크)
    private static func shortNames(of method: PaymentMethod) -> Set<String> {
        let parts = method.name.precomposedStringWithCanonicalMapping.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        let whole = parts.joined()
        var names: Set<String> = []
        if let ending = methodEndings.first(where: { whole.hasSuffix($0) && whole.count > $0.count }) {
            names.insert(String(whole.dropLast(ending.count)))
        }
        if parts.count > 1 {
            names.insert(parts[0])
        }
        for (name, nickname) in nicknames where whole.hasPrefix(name) {
            names.insert(nickname)
        }
        return names.union(names.flatMap { [$0 + "체크", $0 + "신용"] })
    }

    /// 금액 뒤에 적은 첫 낱말의 자리
    static func wordIndex(of money: Money?, in text: QuickText) -> Int? {
        money.map { text.substring(to: $0.location).split(separator: " ").count }
    }

    // MARK: - Installment

    static func takeInstallment(_ text: inout QuickText) -> Int? {
        let pattern = #"(?:무이자\s*)?(?<![0-9])([0-9]{1,2})\s*개월\s*(?:무이자\s*)?할부(?:로|으로)?"#
        guard let match = text.first(pattern) else { return nil }
        text.remove(match.range)
        return match.int(0)
    }

    // MARK: - Day

    static let dayStart = #"(?<![0-9A-Za-z가-힣.,/])"#
    private static let dayEnd = #"(?:에|은|는|날)?(?=\s|$)"#

    static func takeDay(_ text: inout QuickText, context: Context) -> DayKey? {
        let today = context.today
        let calendar = context.calendar

        // 2026년 12월 3일, 2026.12.3, 2026-12-03
        if let match = text.first(dayStart + #"(20[0-9]{2})\s*[.\-/년]\s*([0-9]{1,2})\s*[.\-/월]\s*([0-9]{1,2})(?:\s*일|\.)?"# + dayEnd),
           let year = match.int(0), let day = validDay(year, match.int(1), match.int(2)) {
            text.remove(match.range)
            return day
        }
        // 12월 3일, 12/3, 12.3: 해를 안 적었으면 오늘과 가장 가까운 해
        for pattern in [#"([0-9]{1,2})\s*월\s*([0-9]{1,2})\s*일"#, #"([0-9]{1,2})[/.]([0-9]{1,2})"#] {
            guard let match = text.first(dayStart + pattern + dayEnd) else { continue }
            let days = [-1, 0, 1].compactMap { validDay(today.year + $0, match.int(0), match.int(1)) }
            if let day = nearest(days, to: today, calendar: calendar) {
                text.remove(match.range)
                return day
            }
        }
        // 3일 전, 이틀 전
        if let match = text.first(dayStart + #"([0-9]{1,2})\s*일\s*전"# + dayEnd), let count = match.int(0) {
            text.remove(match.range)
            return today.adding(days: -count, calendar: calendar)
        }
        for (word, count) in [("이틀", 2), ("사흘", 3), ("나흘", 4), ("일주일", 7)] {
            if let match = text.first(dayStart + word + #"\s*전"# + dayEnd) {
                text.remove(match.range)
                return today.adding(days: -count, calendar: calendar)
            }
        }
        // 25일: 지난달·이번 달·다음 달 가운데 오늘과 가장 가까운 날
        if let match = text.first(dayStart + #"([0-9]{1,2})\s*일"# + dayEnd) {
            let days = [-1, 0, 1].compactMap { offset -> DayKey? in
                let month = today.monthKey.adding(months: offset)
                return validDay(month.year, month.month, match.int(0))
            }
            if let day = nearest(days, to: today, calendar: calendar) {
                text.remove(match.range)
                return day
            }
        }
        // 금요일 = 가장 최근의 금요일, 지난주 금요일 = 월요일에 시작하는 지난 한 주의 금요일
        if let match = text.first(dayStart + #"(지난\s*주\s*)?([월화수목금토일])요일"# + dayEnd),
           let name = match.groups[1], let target = ["월", "화", "수", "목", "금", "토", "일"].firstIndex(of: name) {
            text.remove(match.range)
            let current = (today.weekday(calendar: calendar) + 5) % 7
            let offset = match.groups[0] == nil ? -((current - target + 7) % 7) : target - current - 7
            return today.adding(days: offset, calendar: calendar)
        }
        for (word, offset) in [("그저께", -2), ("엊그제", -2), ("그제", -2), ("어저께", -1), ("어제", -1), ("오늘", 0), ("내일모레", 2), ("내일", 1), ("모레", 2)] {
            // "오늘점심"은 알아듣고 "오늘의집"은 건드리지 않는다
            let pattern = dayStart + word + "(?:" + dayEnd + "|(?=점심|저녁|아침|새벽|밤|낮))"
            if let match = text.first(pattern) {
                text.remove(match.range)
                return today.adding(days: offset, calendar: calendar)
            }
        }
        return nil
    }

    static func validDay(_ year: Int, _ month: Int?, _ day: Int?) -> DayKey? {
        guard let month, let day, (1...12).contains(month), day >= 1,
              day <= DayKey.gregorianDayCount(year: year, month: month) else { return nil }
        return DayKey(year: year, month: month, day: day)
    }

    /// 오늘과 가장 가까운 날 (똑같이 가까우면 지난 날)
    private static func nearest(_ days: [DayKey], to today: DayKey, calendar: Calendar) -> DayKey? {
        days.sorted().min { abs($0.days(to: today, calendar: calendar)) < abs($1.days(to: today, calendar: calendar)) }
    }

    // MARK: - Amount

    struct Money {
        var value: Won
        var hasPlus: Bool
        /// "원·만·천"이 붙었거나 천 원이 넘는 수. 아니면 방 번호 같은 것일 수도 있다
        var isSure: Bool
        /// 글에서 금액을 지운 자리
        var location: Int
    }

    private struct AmountCandidate {
        /// 2 = "원"이나 "만"이 붙은 것, 1 = 숫자만
        var rank: Int
        var value: Won
        var range: NSRange
    }

    /// 앞에 다른 수나 영어가 붙지 않은 숫자의 시작. "지에스25 만원"의 25처럼 가게 이름에 든 수는 뺀다
    private static let numberStart = #"(?<![0-9A-Za-z.,])(?!(?:24(?<=(?:이마트|예스)\s?24)|25(?<=(?:지에스|쥐에스|gs)\s?25)|31(?<=라빈스\s?31)|39(?<=디저트\s?39))\s)"#
    /// 이름 끝에 +가 붙는 서비스 ("디즈니+", "LG U+", "애플TV+"). 들어온 돈이라는 표시가 아니다
    private static let plusNames = ["디즈니", "disney", "클라우드", "cloud", "티비", "tv", "마운트", "mount", "u"]
    /// 금액이 아니라 개수·시각인 숫자 ("2잔", "7시", "2026년")
    private static let counters = #"^(?:개|잔|병|명|인|호|층|시|분|번|차|살|회|년|월|일|권|장|팩|동|평|석|주|박|%|k|g|m|l)(?![A-Za-z가-힣])"#

    /// 가장 금액다운 수를 하나 고른다: "원·만·천"이 붙은 것 먼저, 그다음 큰 것.
    static func takeAmount(_ text: inout QuickText, maxAmount: Won) -> Money? {
        let found = candidates(in: text).filter { $0.value > 0 && $0.value <= maxAmount }
        let best = found.max {
            ($0.rank, $0.value, $0.range.location) < ($1.rank, $1.value, $1.range.location)
        }
        guard let best else { return nil }

        var range = best.range
        // 뒤에 붙은 말: "12000원에", "12000원 정도", 얼마였는지 물었을 때 답하는 "12000원이요", "12000원이었어"
        let after = QuickText(text.substring(from: NSMaxRange(range)))
        if let tail = after.first(#"^(?:에|을|이|은|으로|짜리|어치|씩|(?:이|이에|이예|예|이었어|였어)?요|이야|입니다|이었어|였어|이었음|였음|임|인데|\s?정도|\s?쯤)(?=\s|$)"#) {
            range.length += tail.range.length
        }
        // 앞에 붙은 표시: "+50,000", "-₩12,000"
        var hasPlus = false
        let before = QuickText(text.substring(to: range.location))
        let sign = "(?:(?<!" + plusNames.joined(separator: "|") + #")[+\-])?"#
        if let head = before.first(sign + #"\s?[₩\\]?\s?"# + sign + "$") {
            hasPlus = before.substring(from: head.range.location).contains("+")
            range = NSRange(location: head.range.location, length: NSMaxRange(range) - head.range.location)
        }
        text.remove(range)
        return Money(value: best.value, hasPlus: hasPlus, isSure: best.rank > 1 || best.value >= 1_000, location: range.location)
    }

    private static func candidates(in text: QuickText) -> [AmountCandidate] {
        var result: [AmountCandidate] = []

        func add(_ rank: Int, _ value: Double, _ range: NSRange) {
            guard value.isFinite, value >= 0, value < 1e15 else { return }
            result.append(AmountCandidate(rank: rank, value: Won(value.rounded()), range: range))
        }

        // 1억 2000만원
        for match in text.all(numberStart + #"([0-9][0-9,]*(?:\.[0-9]+)?)\s*억(?:\s*([0-9][0-9,]*)\s*만)?\s*원?"#) {
            add(2, match.number(0) * 1e8 + match.number(1) * 1e4, match.range)
        }
        // 1만2천원, 2만 3000, 1.2만, 3만 5천 500원
        for match in text.all(numberStart + #"([0-9][0-9,]*(?:\.[0-9]+)?)\s*만(?:\s*([0-9](?:\.[0-9]+)?)\s*천(?:\s*([0-9]{3})(?![0-9]))?|\s*([0-9]{1,3},[0-9]{3}|[0-9]{3,4})(?![0-9]))?(?!\s*보)\s*원?"#) {
            add(2, match.number(0) * 1e4 + match.number(1) * 1e3 + match.number(2) + match.number(3), match.range)
        }
        // 5천원, 4천 500원, 4천5백원
        for match in text.all(numberStart + #"([0-9]{1,3}(?:\.[0-9]+)?)\s*천(?:\s*([0-9])\s*백|\s*([0-9]{3})(?![0-9]))?(?:\s*원|(?![가-힣]))"#) {
            add(2, match.number(0) * 1e3 + match.number(1) * 100 + match.number(2), match.range)
        }
        // 만이천원, 오천원, 만원
        for match in text.all(#"(?<![가-힣0-9A-Za-z.,])(?!이십오(?<=(?:지에스|쥐에스|gs)\s이십오)\s)((?:[일이삼사오육칠팔구0-9]?\s?[십백천만]\s?)+)원"#) {
            add(2, Double(koreanNumber(match.groups[0] ?? "")), match.range)
        }
        // 12000, 12,000원
        for match in text.all(numberStart + #"([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(\s*원)?(?![0-9])"#) {
            let value = match.number(0)
            if match.groups[1] != nil {
                add(2, value, match.range)
                continue
            }
            let after = QuickText(text.substring(from: NSMaxRange(match.range)))
            guard value >= 100, after.first(counters) == nil else { continue }
            // "31아이스크림"처럼 이름에 붙은 작은 수는 금액이 아니다
            if value < 1_000, after.first(#"^[A-Za-z가-힣.,:/~\-]"#) != nil { continue }
            add(1, value, match.range)
        }
        return result
    }

    /// "만이천" → 12,000. 숫자가 섞여도 된다 ("만 2천").
    static func koreanNumber(_ text: String) -> Won {
        let digits = Array("일이삼사오육칠팔구")
        var total = 0
        var section = 0
        var digit = 0
        for character in text {
            if let index = digits.firstIndex(of: character) {
                digit = index + 1
                continue
            }
            switch character {
            case "0"..."9": digit = character.wholeNumberValue ?? 0
            case "십": section += max(digit, 1) * 10; digit = 0
            case "백": section += max(digit, 1) * 100; digit = 0
            case "천": section += max(digit, 1) * 1_000; digit = 0
            case "만": total += max(section + digit, 1) * 10_000; section = 0; digit = 0
            default: break
            }
        }
        return total + section + digit
    }

    // MARK: - Kind

    private static let incomeWords = [
        "월급", "급여", "상여금", "상여", "보너스", "용돈", "세뱃돈", "알바비", "부수입", "장학금",
        "환급", "환급금", "환불", "캐시백", "배당금", "배당", "예금이자", "적금이자", "은행이자",
        "입금", "받음", "받았음", "받았어", "들어옴", "판매", "팔았음",
    ]
    /// 이 말이 있으면 "용돈"이나 "이자"가 있어도 나간 돈이다 ("엄마 용돈 드림", "대출 이자")
    private static let expenseWords = [
        "지출", "드림", "드렸음", "줌", "줬음", "보냄", "보냈음", "납부", "냄", "냈음", "대출", "대출이자", "갚음",
    ]

    static func kind(of rawWords: [String], hasPlus: Bool) -> TransactionKind {
        // "월급: 250만"
        let words = rawWords.map { $0.trimmingCharacters(in: edgeMarks) }
        if hasPlus || words.contains("수입") { return .income }
        if contains(expenseWords, in: words) { return .expense }
        // "피자"의 "이자"를 잡지 않게 "이자"는 따로 떨어져 있을 때만
        return words.contains("이자") || contains(incomeWords, in: words) ? .income : .expense
    }

    /// 낱말이 똑같거나 그 말로 끝나는지 ("회사월급"은 맞고 "월급날"은 아니다)
    static func contains(_ list: [String], in words: [String]) -> Bool {
        words.contains { word in
            list.contains { word == $0 || ($0.count >= 2 && word.hasSuffix($0)) }
        }
    }

    // MARK: - Title

    /// 낱말 끝에 붙은 부호. 이름이 아니다 ("월세: 50만원")
    private static let edgeMarks = CharacterSet(charactersIn: ",.:·/-+")

    static let fillers: Set<String> = [
        "결제", "결제함", "결제했음", "결제했어", "결제했다", "씀", "썼음", "썼어", "썼다", "냄", "냈음", "긁음", "사용", "샀음", "샀어", "샀다",
        "결제했어요", "썼어요", "냈어", "냈어요", "냈다", "긁었어", "긁었어요", "긁었음", "긁었다", "샀어요", "계산", "계산함", "계산했어", "일시불", "일시불로",
        "에", "에서", "로", "으로", "을", "를",
    ]

    static func cleaned(_ words: [String]) -> [String] {
        var result = words
            .map { word -> String in
                let name = word.trimmingCharacters(in: edgeMarks)
                // "디즈니+"의 +는 이름이다
                let hasPlus = word.hasSuffix(name + "+") && plusNames.contains { name.lowercased().hasSuffix($0) }
                return hasPlus ? name + "+" : name
            }
            .filter { !$0.isEmpty && $0 != "수입" && $0 != "지출" }
        while let last = result.last, fillers.contains(last) {
            result.removeLast()
        }
        return result
    }

    /// 가게 이름을 자연스럽게 적는다: "지에스이십오에서" → "GS25", "씨유에서 도시락" → "CU 도시락"
    static func tidied(_ words: [String]) -> [String] {
        var result = ShopName.natural(words.joined(separator: " ")).split(separator: " ").map(String.init)
        for index in result.indices {
            guard let particle = ["에서", "에"].first(where: { result[index].hasSuffix($0) && result[index].count > $0.count }) else { continue }
            let name = String(result[index].dropLast(particle.count))
            let isLast = index == result.count - 1
            let isShop = Brand.named(in: name) != nil || (index > 0 && Brand.named(in: result[index - 1] + " " + name) != nil)
            // "식당에서 12000"은 식당, "집에서 치킨"은 그대로
            if isShop || (isLast && particle == "에서") {
                result[index] = name
            }
        }
        return result
    }

    // MARK: - Category

    /// 전에 고른 것 → 카테고리 이름을 그대로 적은 것 → 아는 낱말 → "기타"
    static func category(
        for title: String,
        kind: TransactionKind,
        categories: [LedgerCategory],
        memory: QuickEntryMemory
    ) -> UUID? {
        if let id = memory.categories[QuickEntryMemory.key(title, kind: kind)],
           categories.contains(where: { $0.id == id }) {
            return id
        }
        let words = title.split(separator: " ").map(String.init)
        for word in words.reversed() {
            if let named = categories.first(where: { $0.name == word }) { return named.id }
        }
        // "친구선물 마카롱", "생일선물 블루보틀": 무엇을 샀든 선물이다
        if words.contains(where: { $0.hasSuffix("선물") }), let gift = categories.first(where: { $0.name == "선물" }) {
            return gift.id
        }
        return (keywordCategory(for: title, in: categories) ?? categories.first { $0.name == "기타" })?.id
    }

    /// 미리 적어 둔 가게·서비스·물건·카테고리 이름이나 "월급" 같은 말과 똑같은지 (두 글자부터)
    static func isKnownName(_ word: String) -> Bool {
        let name = word.lowercased()
        guard name.count >= 2 else { return false }
        return SubscriptionFinder.names.contains(name)
            || QuickEntryWords.contained.keys.contains(name)
            || incomeWords.contains(name)
            || QuickEntryWords.contained.values.contains { $0.contains(name) }
            || QuickEntryWords.exact.values.contains { $0.contains(name) }
    }

    /// 가장 긴 낱말이 맞는 카테고리 (길이가 같으면 뒤에 적은 말: "점심 커피" → 카페)
    static func keywordCategory(for title: String, in categories: [LedgerCategory]) -> LedgerCategory? {
        if let category = wordCategory(for: title, in: categories) { return category }
        // "netflix", "starbucks": 아는 가게면 다른 표기(넷플릭스, 스타벅스)로 찾아본다
        guard let brand = Brand.named(in: title) else { return nil }
        return (brand.keywords + brand.exact).lazy.compactMap { wordCategory(for: $0, in: categories) }.first
    }

    private static func wordCategory(for title: String, in categories: [LedgerCategory]) -> LedgerCategory? {
        let text = QuickText(title.lowercased())
        let split = title.lowercased().split(separator: " ").map(String.init)
        // "메가에서"는 "메가"로도 본다
        let words = Set(split + split.filter { $0.hasSuffix("에서") }.map { String($0.dropLast(2)) })
        var best: (length: Int, position: Int, category: LedgerCategory)? = nil

        for category in categories where category.name != "기타" {
            let own = category.name.lowercased()
            let keywords = (own.count >= 2 ? [own] : []) + (QuickEntryWords.contained[category.name] ?? [])
            for keyword in keywords {
                guard let position = text.position(ofWord: keyword) else { continue }
                if let best, (best.length, best.position) >= (keyword.count, position) { continue }
                best = (keyword.count, position, category)
            }
            for keyword in QuickEntryWords.exact[category.name] ?? [] where words.contains(keyword) {
                let position = text.position(ofWord: keyword) ?? 0
                if let best, (best.length, best.position) >= (keyword.count, position) { continue }
                best = (keyword.count, position, category)
            }
        }
        return best?.category
    }
}

// MARK: - Words

/// 기본 카테고리 이름마다 떠오르는 낱말. 사용자가 이름을 바꾼 카테고리에는 쓰지 않는다.
private enum QuickEntryWords {
    static let contained: [String: [String]] = [
        "식비": [
            "베이커리", "브레댄코", "뚜쥬루", "사과당", "다운타우너", "꾸브라꼬", "범프리카", "아구찜", "슬로우캘리", "샐러리아", "춘리마라", "캐치테이블", "테이블링",
            "점심", "저녁", "아침", "야식", "간식", "식당", "식사", "밥", "라면", "치킨", "피자", "버거", "맥도날드", "롯데리아", "버거킹", "맘스터치",
            "서브웨이", "배민", "배달", "요기요", "쿠팡이츠", "편의점", "gs25", "cu", "세븐일레븐", "이마트24", "마트", "장보기", "홈플러스", "빵", "떡볶이",
            "분식", "고기", "삼겹살", "갈비", "회식", "술집", "맥주", "소주", "치맥", "도시락", "학식", "파스타", "초밥", "족발", "보쌈", "찌개", "국수",
            "냉면", "마라탕", "돈가스", "돈까스", "샌드위치", "뷔페", "아이스크림", "배스킨", "베스킨", "과자", "과일", "우유", "만두", "라멘", "우동", "짬뽕",
            "짜장", "곱창", "통닭", "샤브", "kfc", "bbq", "bhc", "비비큐", "교촌", "굽네", "처갓집양념", "멕시카나", "푸라닭", "도미노", "파파존스",
            "알볼로", "파파이스", "써브웨이", "맥날", "이삭토스트", "에그드랍", "본죽", "엽떡", "한솥", "아웃백", "빕스", "애슐리", "쿠우쿠우", "매드포갈릭",
            "스시로", "하이디라오", "파리바게뜨", "파리바게트", "뚜레쥬르", "성심당", "요아정", "땡겨요", "먹깨비", "배달특급", "뚜레주르", "맥도널드", "맥모닝", "맘터",
            "에그드롭", "처갓집 양념", "처갓집 슈프림", "처갓집 후라이드", "땅스", "홈플", "코스트코", "쿠팡잇츠", "씨유", "국밥", "설렁탕", "순대국", "육개장",
            "찜닭", "닭갈비", "감자탕", "해장국", "쌀국수", "포케", "샐러드", "샐러디", "60계", "육십계", "지코바", "페리카나", "깐부", "피자나라", "쉐이크쉑",
            "쉑쉑", "파이브가이즈", "슈퍼두퍼", "타코벨", "청년다방", "김가네", "고봉민", "놀부", "원할머니", "보승회관", "큰맘할매", "명륜진사", "하남돼지", "투다리",
            "한신포차", "역전할머니", "홍콩반점", "제일제면소", "백소정", "하겐다즈", "바르다김선생", "바르다 김선생", "김선생김밥", "김선생 김밥", "한우육회", "육회바른",
            "육회집", "연어육회", "포케몬빵", "포케몬 빵", "신전로제", "떡복이", "떡뽁이", "떡볶기", "순댓국", "김밥", "마켓컬리", "오븐에빠진닭", "오븐에 빠진",
            "피나치공", "배떡로제", "파리바케트", "파리바케뜨", "빠리바게뜨", "파이브 가이즈", "청년 다방", "한신 포차", "큰맘 할매", "하남 돼지집", "또래오래", "맛닭꼬",
            "후라이드참잘", "순살만공격", "치폴레", "퀴즈노스", "지미존스", "스쿨푸드", "얌샘", "강강술래", "셰이크쉑", "하겐다스",
        ],
        "카페": [
            "더리터", "아임일리터", "청자다방", "차백도", "고망고", "빨라쪼", "패스오더",
            "메가mgc",
            "커피", "스타벅스", "스벅", "이디야", "투썸", "메가커피", "컴포즈", "빽다방", "할리스", "폴바셋", "공차", "아메리카노", "라떼", "디저트", "케이크",
            "도넛", "더벤티", "매머드", "탐앤탐스", "바나프레소", "텐퍼센트", "테라로사", "아티제", "요거프레소", "네스프레소", "팀홀튼", "쥬씨", "버블티", "밀크티",
            "설빙", "빙수", "던킨", "크리스피크림", "노티드", "와플", "마카롱", "백다방", "콤포즈", "파스쿠찌", "엔제리너스", "블루보틀", "런던베이글", "런베뮤",
            "앤티앤스", "스무디", "베이글", "파스쿠치", "먼치킨", "탐엔탐스", "드롭탑", "팀호튼", "팀홀턴", "블루바틀", "브런치빈", "아마스빈", "빌리엔젤", "앤티엔스",
            "엔티앤스", "크리스피도너츠", "덩킨", "케익",
        ],
        "교통": [
            "itx", "gtx", "세차", "주유소 gs", "기름 gs",
            "택시", "버스", "지하철", "티머니", "교통카드", "기차", "ktx", "srt", "주유", "기름값", "주차", "톨비", "하이패스", "따릉이", "킥보드",
            "대리운전", "칼텍스", "주유 gs", "카카오t", "코스트코 주유", "코스트코주유", "코스트코 기름", "코스트코에서 주유",
        ],
        "쇼핑": [
            "kream",
            "abc마트", "h&m", "ssg", "ak플라자", "w컨셉", "ssf샵", "lf몰", "gs shop",
            "옷", "신발", "운동화", "무신사", "쿠팡", "네이버", "11번가", "지마켓", "g마켓", "옥션", "올리브영", "올영", "화장품", "가방", "에이블리",
            "지그재그", "백화점", "유니클로", "테무", "알리익스프레스", "29cm", "당근", "에어팟", "노트북", "의자", "스마트폰", "스마트스토어", "하이마트",
            "번개장터", "곱창밴드", "곱창끈", "머리끈", "티셔츠", "곱창 밴드", "곱창 끈", "곱창 헤어", "잠옷", "필라멘트", "만두카", "홈쇼핑",
            "gs샵", "gs 샵",
        ],
        "생활": [
            "kt&g",
            "월세", "관리비", "전기세", "전기요금", "수도세", "가스비", "가스요금", "다이소", "세탁", "휴지", "세제", "미용실", "이발", "머리", "오늘의집",
            "이케아", "청소", "웨이브펌", "웨이브 펌", "코스트코 휴지", "코스트코 세제", "이불", "수건", "와플팬", "와플 팬", "와플메이커", "와플 메이커", "웨이브파마",
            "웨이브 파마", "웨이브 세팅", "웨이브 셋팅", "웨이브 머리", "웨이브 고데기", "컬리 펌", "컬리 파마",
        ],
        "구독": [
            "라프텔", "캔바", "듀오링고", "밀리의서재", "밀리의 서재",
            "gpt", "애플tv",
            "넷플릭스", "넷플", "유튜브", "유투브", "스포티파이", "멜론", "지니뮤직", "디즈니", "티빙", "웨이브", "왓챠",
            "쿠팡플레이", "로켓와우", "네이버플러스", "챗gpt", "chatgpt", "챗지피티", "지피티", "클로드", "claude", "제미나이",
            "gemini", "구글원", "아이클라우드", "icloud", "애플뮤직", "어도비", "노션",
        ],
        "통신": ["u+", "통신비", "텔레콤", "핸드폰", "휴대폰", "폰요금", "인터넷", "skt", "kt", "유플러스", "알뜰폰"],
        "의료": ["병원", "약국", "치과", "안과", "내과", "외과", "피부과", "이비인후과", "한의원", "진료", "영양제", "감기약", "두통약", "렌즈", "코스트코 영양제"],
        "문화": [
            "웹툰", "웹소설", "카카오페이지", "리디북스",
            "ssg 야구", "ssg 랜더스", "ssg랜더스",
            "영화", "cgv", "롯데시네마", "메가박스", "공연", "콘서트", "뮤지컬", "전시", "노래방", "피시방", "pc방", "피씨방", "게임", "스팀", "헬스",
            "필라테스", "운동", "볼링", "야구", "메가 박스", "포케몬", "플라멘코",
        ],
        "교육": [
            "교재", "학원", "강의", "인강", "등록금", "문제집", "교보문고", "알라딘", "예스24", "시험", "응시료", "토익", "과외", "프린트", "문구",
            "메가스터디", "메가 스터디", "메가패스", "메가 패스", "모의고사", "메가 수학", "메가 국어", "메가 영어", "메가 러셀",
        ],
        "선물": ["축의금", "조의금", "부의금", "생일선물"],
        "여행": [
            "숙소", "호텔", "에어비앤비", "에어비엔비", "항공", "비행기", "펜션", "야놀자", "여기어때", "렌터카", "교촌마을", "교촌 마을", "교촌한옥", "교촌 한옥",
            "신전 입장", "신전 투어", "신전 티켓",
        ],
        "월급": ["급여", "상여", "보너스"],
        "용돈": ["세뱃돈"],
        "알바비": ["알바"],
        "부수입": ["판매", "중고", "당근", "장학금"],
        "환급": ["환불", "캐시백"],
        "이자": ["배당"],
    ]

    /// 다른 말 안에 흔히 들어 있어서 따로 떨어져 있을 때만 세는 낱말 ("약속", "산책", "미술")
    static let exact: [String: [String]] = [
        "식비": [
            "술", "술값", "두찜", "두끼", "배라", "파바", "빠바", "네네", "이삭", "호식이", "컬리", "신전", "배떡", "응떡", "유가네", "오빠닭", "미소야",
            "역할맥", "육회", "더플레이스", "코스코", "gs",
        ],
        "카페": ["메가", "커반", "블보", "런베"],
        "쇼핑": ["알리", "번장", "니트"],
        "문화": ["메박", "롯시"],
        "교통": ["기름", "대리"],
        "의료": ["약"],
        "교육": ["책"],
    ]
}

// MARK: - QuickText

/// 정규식으로 찾고 지우는 글. 지운 자리는 한 칸 띄운다 (양옆 낱말이 붙지 않게).
struct QuickText {
    private(set) var string: String

    init(_ string: String) {
        self.string = string
    }

    struct Match {
        let range: NSRange
        let groups: [String?]

        func int(_ index: Int) -> Int? {
            groups[index].flatMap { Int($0) }
        }

        /// 쉼표를 뺀 수. 그 자리가 비었으면 0
        func number(_ index: Int) -> Double {
            groups[index].flatMap { Double($0.replacingOccurrences(of: ",", with: "")) } ?? 0
        }
    }

    func first(_ pattern: String) -> Match? {
        guard let regex = QuickText.regex(pattern) else { return nil }
        let whole = NSRange(location: 0, length: (string as NSString).length)
        return regex.firstMatch(in: string, range: whole).map(match)
    }

    func all(_ pattern: String) -> [Match] {
        guard let regex = QuickText.regex(pattern) else { return [] }
        let whole = NSRange(location: 0, length: (string as NSString).length)
        return regex.matches(in: string, range: whole).map(match)
    }

    /// 낱말이 있는 자리 (마지막에 나온 곳). 영어 낱말은 다른 영어 글자에 붙어 있지 않을 때만 ("cu"와 "discus")
    func position(ofWord word: String) -> Int? {
        var pattern = NSRegularExpression.escapedPattern(for: word)
        if word.allSatisfy({ $0.isASCII }) {
            pattern = "(?<![A-Za-z])" + pattern + "(?![A-Za-z])"
        }
        return all(pattern).last?.range.location
    }

    func substring(from index: Int) -> String { (string as NSString).substring(from: index) }

    func substring(to index: Int) -> String { (string as NSString).substring(to: index) }

    mutating func remove(_ range: NSRange) {
        replace(range, with: " ")
    }

    mutating func replace(_ range: NSRange, with text: String) {
        string = (string as NSString).replacingCharacters(in: range, with: text)
    }

    private func match(_ result: NSTextCheckingResult) -> Match {
        let source = string as NSString
        var groups: [String?] = []
        if result.numberOfRanges > 1 {
            for index in 1..<result.numberOfRanges {
                let range = result.range(at: index)
                groups.append(range.location == NSNotFound ? nil : source.substring(with: range))
            }
        }
        return Match(range: result.range, groups: groups)
    }

    /// 글자를 칠 때마다 다시 읽으므로 만들어 둔 정규식을 다시 쓴다
    private static let cache = NSCache<NSString, NSRegularExpression>()

    private static func regex(_ pattern: String) -> NSRegularExpression? {
        if let cached = cache.object(forKey: pattern as NSString) { return cached }
        guard let made = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        cache.setObject(made, forKey: pattern as NSString)
        return made
    }
}
