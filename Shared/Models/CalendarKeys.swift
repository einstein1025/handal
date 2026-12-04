import Foundation

/// 원(KRW) 단위 금액. 소수점 없이 정수로만 다룬다.
typealias Won = Int

extension Calendar {
    /// 앱 전체에서 쓰는 달력: 그레고리력, 한국어, 기기 시간대, 일요일 시작.
    static let app: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "ko_KR")
        calendar.timeZone = TimeZone.current
        calendar.firstWeekday = 1
        return calendar
    }()
}

// MARK: - MonthKey

/// 특정 연·월을 가리키는 값. JSON에는 "2026-12" 문자열로 저장된다.
struct MonthKey: Hashable, Comparable, Identifiable, Sendable, CustomStringConvertible {
    let year: Int
    /// 1...12
    let month: Int

    /// month가 범위를 벗어나면 연도를 넘겨 정규화한다. (예: 2026년 13월 → 2027년 1월)
    init(year: Int, month: Int) {
        let total = year * 12 + (month - 1)
        var normalizedYear = total / 12
        var zeroBasedMonth = total % 12
        if zeroBasedMonth < 0 {
            zeroBasedMonth += 12
            normalizedYear -= 1
        }
        self.year = normalizedYear
        self.month = zeroBasedMonth + 1
    }

    init(date: Date, calendar: Calendar = .app) {
        let components = calendar.dateComponents([.year, .month], from: date)
        self.init(year: components.year ?? 2000, month: components.month ?? 1)
    }

    /// "2026-12" 형식 문자열에서 만든다.
    init?(string: String) {
        let parts = string.split(separator: "-")
        guard parts.count == 2,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              (1...12).contains(month) else { return nil }
        self.init(year: year, month: month)
    }

    static func current(now: Date = Date(), calendar: Calendar = .app) -> MonthKey {
        MonthKey(date: now, calendar: calendar)
    }

    var id: String { description }
    var description: String { String(format: "%04d-%02d", year, month) }

    /// 0년 1월부터 센 월 순번. 월 간 거리 계산용.
    var index: Int { year * 12 + (month - 1) }

    init(index: Int) {
        self.init(year: 0, month: index + 1)
    }

    func adding(months: Int) -> MonthKey { MonthKey(year: year, month: month + months) }
    var previous: MonthKey { adding(months: -1) }
    var next: MonthKey { adding(months: 1) }

    /// self에서 other까지 몇 달 차이인지. (other가 뒤면 양수)
    func months(to other: MonthKey) -> Int { other.index - index }

    static func < (lhs: MonthKey, rhs: MonthKey) -> Bool { lhs.index < rhs.index }

    /// 이 달 1일 0시.
    func firstDay(calendar: Calendar = .app) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date(timeIntervalSince1970: 0)
    }

    /// 다음 달 1일 0시 (이 달의 끝, 미포함).
    func endDate(calendar: Calendar = .app) -> Date {
        next.firstDay(calendar: calendar)
    }

    func numberOfDays(calendar: Calendar = .app) -> Int {
        calendar.range(of: .day, in: .month, for: firstDay(calendar: calendar))?.count ?? 30
    }

    /// 이 달의 day일 0시. day가 말일보다 크면 말일로 맞춘다.
    func date(day: Int, calendar: Calendar = .app) -> Date {
        let clamped = min(max(day, 1), numberOfDays(calendar: calendar))
        return calendar.date(from: DateComponents(year: year, month: month, day: clamped)) ?? firstDay(calendar: calendar)
    }

    /// 이 달의 day일. day가 말일보다 크면 말일로 맞춘다.
    func day(_ day: Int, calendar: Calendar = .app) -> DayKey {
        DayKey(year: year, month: month, day: min(max(day, 1), numberOfDays(calendar: calendar)))
    }

    /// 이 달의 모든 날.
    func days(calendar: Calendar = .app) -> [DayKey] {
        (1...numberOfDays(calendar: calendar)).map { DayKey(year: year, month: month, day: $0) }
    }

    func contains(_ date: Date, calendar: Calendar = .app) -> Bool {
        MonthKey(date: date, calendar: calendar) == self
    }

    func contains(_ day: DayKey) -> Bool {
        day.year == year && day.month == month
    }

    /// start부터 end까지(양끝 포함) 모든 달. start > end면 빈 배열.
    static func range(from start: MonthKey, through end: MonthKey) -> [MonthKey] {
        guard start <= end else { return [] }
        return (0...start.months(to: end)).map { start.adding(months: $0) }
    }
}

extension MonthKey: Codable {
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let string = try container.decode(String.self)
        guard let key = MonthKey(string: string) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "잘못된 월 형식: \(string)")
        }
        self = key
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

// MARK: - DayKey

/// 특정 날짜(연·월·일)를 가리키는 값. JSON에는 "2026-12-04" 문자열로 저장된다.
struct DayKey: Hashable, Comparable, Identifiable, Sendable, CustomStringConvertible {
    let year: Int
    let month: Int
    let day: Int

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    init(date: Date, calendar: Calendar = .app) {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: components.year ?? 2000, month: components.month ?? 1, day: components.day ?? 1)
    }

    /// "2026-12-04" 형식 문자열에서 만든다.
    init?(string: String) {
        let parts = string.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]),
              (1...12).contains(month),
              day >= 1,
              day <= DayKey.gregorianDayCount(year: year, month: month) else { return nil }
        self.init(year: year, month: month, day: day)
    }

    /// 그레고리력 기준 그 달의 날 수 (2026-02-31 같은 없는 날짜를 거르는 용도)
    static func gregorianDayCount(year: Int, month: Int) -> Int {
        switch month {
        case 2:
            let isLeap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
            return isLeap ? 29 : 28
        case 4, 6, 9, 11:
            return 30
        default:
            return 31
        }
    }

    static func today(now: Date = Date(), calendar: Calendar = .app) -> DayKey {
        DayKey(date: now, calendar: calendar)
    }

    var id: String { description }
    var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    var monthKey: MonthKey { MonthKey(year: year, month: month) }

    /// 이 날 0시.
    func date(calendar: Calendar = .app) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? Date(timeIntervalSince1970: 0)
    }

    func adding(days: Int, calendar: Calendar = .app) -> DayKey {
        let start = date(calendar: calendar)
        let moved = calendar.date(byAdding: .day, value: days, to: start) ?? start
        return DayKey(date: moved, calendar: calendar)
    }

    /// 1 = 일요일 … 7 = 토요일
    func weekday(calendar: Calendar = .app) -> Int {
        calendar.component(.weekday, from: date(calendar: calendar))
    }

    /// self에서 other까지 며칠 차이인지. (other가 뒤면 양수)
    func days(to other: DayKey, calendar: Calendar = .app) -> Int {
        calendar.dateComponents([.day], from: date(calendar: calendar), to: other.date(calendar: calendar)).day ?? 0
    }

    static func < (lhs: DayKey, rhs: DayKey) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

extension DayKey: Codable {
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let string = try container.decode(String.self)
        guard let key = DayKey(string: string) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "잘못된 날짜 형식: \(string)")
        }
        self = key
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

// MARK: - Lenient decoding

extension KeyedDecodingContainer {
    /// 키가 없거나 형식이 맞지 않으면 기본값을 쓴다.
    /// 나중에 필드를 추가하거나 바꿔도 예전 데이터가 깨지지 않게 하려는 용도.
    func value<T: Decodable>(_ key: Key, default defaultValue: @autoclosure () -> T) -> T {
        if let decoded = try? decodeIfPresent(T.self, forKey: key) {
            return decoded
        }
        return defaultValue()
    }

    /// 배열에서 읽을 수 없는 항목만 건너뛰고 나머지는 살린다.
    /// 항목 하나가 깨졌다고 목록 전체가 비어 버리면, 다음 저장 때 데이터가 통째로 사라지기 때문.
    /// 키가 없거나 배열이 아니면 빈 배열.
    func lossyArray<Element: Decodable>(_ key: Key, of type: Element.Type = Element.self) -> [Element] {
        guard var items = try? nestedUnkeyedContainer(forKey: key) else { return [] }
        var result: [Element] = []
        if let count = items.count { result.reserveCapacity(count) }
        while !items.isAtEnd {
            let index = items.currentIndex
            if let element = try? items.decode(Element.self) {
                result.append(element)
                continue
            }
            // 실패한 항목은 소비만 하고 넘어간다.
            _ = try? items.decode(SkippedDecodableElement.self)
            if items.currentIndex == index { break }
        }
        return result
    }
}

/// 어떤 JSON 값이든 받아서 버리는 자리표시자. `lossyArray`가 깨진 항목을 건너뛸 때 쓴다.
private struct SkippedDecodableElement: Decodable {
    init(from decoder: Decoder) throws {}
}
