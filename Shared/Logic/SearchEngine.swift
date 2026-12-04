import Foundation

/// 검색 결과 (내역 / 일정으로 묶음, 각각 최신순)
struct SearchResults: Hashable, Sendable {
    var query: String
    /// 날짜 최신순
    var transactions: [TransactionRecord]
    /// 시작 최신순. 반복 일정은 다가오는 회차(없으면 가장 최근 회차) 하나로 나온다.
    var events: [EventOccurrence]

    var isEmpty: Bool { transactions.isEmpty && events.isEmpty }
    var totalCount: Int { transactions.count + events.count }

    static func empty(_ query: String = "") -> SearchResults {
        SearchResults(query: query, transactions: [], events: [])
    }
}

/// 내역·일정 검색.
/// - 내역: 내용, 메모, 카테고리 이름, 결제수단 이름, 금액 숫자("17000", "17,000원")
/// - 일정: 제목, 장소, 메모
/// - 띄어쓰기로 나눈 단어가 모두 들어 있어야 한다. 대소문자 무시.
/// - 초성만 입력하면 초성으로도 찾는다 (예: "ㅅㅌㅂㅅ" → 스타벅스).
enum SearchEngine {
    static let defaultLimit = 200

    static func search(
        _ query: String,
        in data: AppData,
        today: Date = Date(),
        limit: Int = SearchEngine.defaultLimit,
        calendar: Calendar = .app
    ) -> SearchResults {
        let tokens = tokenize(query)
        guard !tokens.isEmpty, limit > 0 else { return .empty(query) }

        var categoryNames: [UUID: String] = [:]
        for category in data.categories {
            categoryNames[category.id] = category.name
        }
        var paymentNames: [UUID: String] = [:]
        for method in data.paymentMethods {
            paymentNames[method.id] = method.name
        }

        // 내역
        var transactions: [TransactionRecord] = []
        for tx in data.transactions {
            let categoryName = tx.categoryID.flatMap { categoryNames[$0] } ?? ""
            let paymentName = tx.paymentMethodID.flatMap { paymentNames[$0] } ?? ""
            let fields = [tx.title, tx.note, categoryName, paymentName]
            let amountText = String(tx.amount)
            var allMatch = true
            for token in tokens {
                if !anyFieldMatches(fields, token: token) && !amountMatches(amountText, token: token) {
                    allMatch = false
                    break
                }
            }
            if allMatch {
                transactions.append(tx)
            }
        }
        transactions.sort { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date > rhs.date }
            return lhs.id.uuidString < rhs.id.uuidString
        }

        // 일정
        var occurrences: [EventOccurrence] = []
        for event in data.events {
            let fields = [event.title, event.location, event.note]
            var allMatch = true
            for token in tokens where !anyFieldMatches(fields, token: token) {
                allMatch = false
                break
            }
            if allMatch {
                occurrences.append(representativeOccurrence(of: event, today: today, calendar: calendar))
            }
        }
        occurrences.sort { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start > rhs.start }
            return lhs.id < rhs.id
        }

        return SearchResults(
            query: query,
            transactions: Array(transactions.prefix(limit)),
            events: Array(occurrences.prefix(limit))
        )
    }

    /// text 가 query 의 모든 단어를 포함하는지 (대소문자 무시, 초성 검색 지원)
    static func matches(_ text: String, query: String) -> Bool {
        let tokens = tokenize(query)
        guard !tokens.isEmpty else { return true }
        for token in tokens where !matches(text, token: token) {
            return false
        }
        return true
    }

    /// 검색어를 띄어쓰기로 나눈 단어들
    static func tokenize(_ query: String) -> [String] {
        query
            .split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" })
            .map { String($0) }
            .filter { !$0.isEmpty }
    }

    /// 한글 음절을 초성으로 바꾼다. (예: "스타벅스" → "ㅅㅌㅂㅅ") 한글이 아닌 글자는 그대로.
    static func choseong(of text: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            let value = scalar.value
            if value >= 0xAC00 && value <= 0xD7A3 {
                let index = Int((value - 0xAC00) / 588)
                if index >= 0 && index < choseongScalars.count, let jamo = Unicode.Scalar(choseongScalars[index]) {
                    result.append(jamo)
                    continue
                }
            }
            result.append(scalar)
        }
        return String(result)
    }

    /// 한글 자음(ㄱ~ㅎ)만으로 된 문자열인지
    static func isChoseongOnly(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        for scalar in text.unicodeScalars {
            let value = scalar.value
            if value < 0x3131 || value > 0x314E { return false }
        }
        return true
    }

    // MARK: - Private

    /// 초성 19자 (호환용 자모 코드)
    private static let choseongScalars: [UInt32] = [
        0x3131, 0x3132, 0x3134, 0x3137, 0x3138, 0x3139, 0x3141, 0x3142, 0x3143, 0x3145,
        0x3146, 0x3147, 0x3148, 0x3149, 0x314A, 0x314B, 0x314C, 0x314D, 0x314E,
    ]

    private static func matches(_ text: String, token: String) -> Bool {
        guard !token.isEmpty else { return true }
        guard !text.isEmpty else { return false }
        if text.localizedCaseInsensitiveContains(token) { return true }
        if isChoseongOnly(token) {
            let initials = choseong(of: text).replacingOccurrences(of: " ", with: "")
            return initials.contains(token)
        }
        return false
    }

    private static func anyFieldMatches(_ fields: [String], token: String) -> Bool {
        for field in fields where matches(field, token: token) {
            return true
        }
        return false
    }

    /// "17,000원" 처럼 숫자만 남기면 금액에 들어 있는지
    private static func amountMatches(_ amountText: String, token: String) -> Bool {
        let digits = token.filter { $0 != "," && $0 != "원" }
        guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return false }
        return amountText.contains(digits)
    }

    /// 검색 결과에 보여줄 회차: 반복이 아니면 일정 그대로, 반복이면 다가오는 회차 → 최근 회차 → 첫 회차
    private static func representativeOccurrence(of event: CalendarEvent, today: Date, calendar: Calendar) -> EventOccurrence {
        guard event.isRepeating else {
            return EventExpander.baseOccurrence(of: event, calendar: calendar)
        }
        if let next = EventExpander.upcoming(events: [event], after: today, limit: 1, withinDays: 400, calendar: calendar).first {
            return next
        }
        let todayKey = DayKey(date: today, calendar: calendar)
        let from = todayKey.adding(days: -400, calendar: calendar).date(calendar: calendar)
        if let recent = EventExpander.occurrences(of: event, from: from, to: today, calendar: calendar).last {
            return recent
        }
        return EventExpander.baseOccurrence(of: event, calendar: calendar)
    }
}
