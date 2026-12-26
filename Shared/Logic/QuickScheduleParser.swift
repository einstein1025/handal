import Foundation

/// 빠른 입력에서 알아낸 일정의 때. 시작하는 날은 `QuickEntryItem.day` 에 있다.
struct QuickSchedule: Hashable, Sendable {
    /// 그날 0시부터 몇 분 (nil = 하루 종일). "밤 12시"는 1,440분이라 다음 날 0시가 된다
    var startMinute: Int? = nil
    /// 마지막 날 0시부터 몇 분
    var endMinute: Int? = nil
    /// 며칠 더 이어지는지 (1월 3일~5일 = 2)
    var extraDays: Int = 0
    var repeatRule: EventRepeat = .none
    /// "매주 월수금"처럼 요일이 여럿일 때 나머지 요일의 첫날들 (요일마다 반복 일정을 하나씩 만든다)
    var moreDays: [DayKey] = []

    func start(on day: DayKey, calendar: Calendar) -> Date {
        QuickSchedule.date(day, minute: startMinute ?? 0, calendar: calendar)
    }

    func end(from day: DayKey, calendar: Calendar) -> Date {
        let last = day.adding(days: extraDays, calendar: calendar)
        guard let startMinute else { return last.date(calendar: calendar) }
        return QuickSchedule.date(last, minute: endMinute ?? startMinute + 60, calendar: calendar)
    }

    private static func date(_ day: DayKey, minute: Int, calendar: Calendar) -> Date {
        let start = day.adding(days: minute / 1_440, calendar: calendar)
        return CalendarMath.date(on: start, hour: minute % 1_440 / 60, minute: minute % 60, calendar: calendar)
    }
}

/// 일정으로 적은 줄에서 날짜·시각·반복을 찾아낸다. 지출과 달리 앞으로 올 날을 먼저 떠올린다 ("금요일" = 다가오는 금요일).
///
///     "내일 3시 치과"                → 내일 오후 3:00
///     "1월 3일~5일 제주 여행"         → 사흘 동안 하루 종일
///     "매주 월수 10시~11시 반 수업"   → 월요일과 수요일에 매주
enum QuickScheduleParser {
    struct Found {
        var day: DayKey? = nil
        var schedule = QuickSchedule()
        /// 시각 앞에 적은 "점심", "저녁". 이름을 따로 안 적었으면 이것이 이름이 된다
        var meal: String? = nil

        var hasTime: Bool { schedule.startMinute != nil }
        var isRepeating: Bool { schedule.repeatRule != .none }
    }

    /// 찾은 말은 글에서 지운다
    static func take(_ text: inout QuickText, today: DayKey, calendar: Calendar) -> Found {
        var found = Found()
        takeRepeat(&text, into: &found, today: today, calendar: calendar)
        takeNights(&text, into: &found)
        if found.day == nil {
            takeDays(&text, into: &found, today: today, calendar: calendar)
        }
        takeTime(&text, into: &found)
        return found
    }

    /// 남은 말로 만든 일정 이름
    static func title(from text: QuickText, meal: String?) -> String {
        let particles: Set<String> = ["에", "에는", "까지", "부터", "마다", "동안", "일정", "추가"]
        let words = text.string.split(separator: " ")
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ",.·/-~+")) }
            .filter { !$0.isEmpty }
        let kept = words.filter { !particles.contains($0) }
        if kept.isEmpty { return meal ?? (words.contains("일정") ? "일정" : "") }
        return kept.joined(separator: " ")
    }

    // MARK: - Repeat

    private static let weekdays = ["월", "화", "수", "목", "금", "토", "일"]
    private static let start = QuickEntryParser.dayStart
    /// 날짜나 요일 뒤에 붙는 말
    private static let end = #"(?:까지는|까지|에는|에|은|는|날|마다)?(?=\s|$)"#

    private static func takeRepeat(_ text: inout QuickText, into found: inout Found, today: DayKey, calendar: Calendar) {
        // "매주 월요일", "매주 월수금", "격주 화요일", "화요일마다", "평일마다"
        let full = #"[월화수목금토일]요일(?:\s*[,·/]?\s*[월화수목금토일]요일)*"#
        let short = "[월화수목금토일](?:[,·/]?[월화수목금토일])*"
        let every: String = [start, #"(매주|격주|2주마다|이주마다)\s*("#, full, "|", short, "|평일|주말)", end].joined()
        let each: String = [start, "()(", full, #"|평일|주말)마다(?=\s|$)"#].joined()
        for pattern in [every, each] {
            guard let match = text.first(pattern), let names = match.groups[1] else { continue }
            text.remove(match.range)
            let picked: [Int]
            switch names {
            case "평일": picked = Array(0...4)
            case "주말": picked = [5, 6]
            default:
                let letters = names.replacingOccurrences(of: "요일", with: "").map(String.init)
                picked = weekdays.indices.filter { letters.contains(weekdays[$0]) }
            }
            let current = mondayIndex(of: today, calendar: calendar)
            let days = picked.map { today.adding(days: ($0 - current + 7) % 7, calendar: calendar) }.sorted()
            found.day = days.first
            found.schedule.moreDays = Array(days.dropFirst())
            found.schedule.repeatRule = ["격주", "2주마다", "이주마다"].contains(match.groups[0] ?? "") ? .biweekly : .weekly
            return
        }
        let words: [(String, EventRepeat)] = [
            ("매일|날마다", .daily), ("격주|2주마다|이주마다", .biweekly), ("매주", .weekly),
            ("매달|매월|달마다|다달이", .monthly), ("매년|해마다", .yearly),
        ]
        for (word, rule) in words {
            if let match = text.first(start + "(?:" + word + #")(?=\s|$|[0-9])"#) {
                text.remove(match.range)
                found.schedule.repeatRule = rule
                return
            }
        }
    }

    /// 월요일 = 0 … 일요일 = 6
    private static func mondayIndex(of day: DayKey, calendar: Calendar) -> Int {
        (day.weekday(calendar: calendar) + 5) % 7
    }

    // MARK: - Days

    /// "2박 3일", "3일 동안": 며칠짜리인지
    private static func takeNights(_ text: inout QuickText, into found: inout Found) {
        if let match = text.first(start + #"([0-9]{1,2})\s*박\s*(?:[0-9]{1,2}\s*일)?"# + end), let nights = match.int(0) {
            text.remove(match.range)
            found.schedule.extraDays = min(nights, 60)
        } else if let match = text.first(start + #"([0-9]{1,2})\s*일\s*(?:동안|간)(?=\s|$)"#), let count = match.int(0), count > 0 {
            text.remove(match.range)
            found.schedule.extraDays = min(count - 1, 60)
        }
    }

    /// 날짜 하나를 적는 여러 방법
    private static let dayToken = [
        #"20[0-9]{2}\s*[.\-/년]\s*[0-9]{1,2}\s*[.\-/월]\s*[0-9]{1,2}(?:\s*일)?"#,
        #"[0-9]{1,2}\s*월\s*[0-9]{1,2}\s*일"#,
        #"(?:이번|다음|담)\s*달\s*[0-9]{1,2}\s*일"#,
        #"[0-9]{1,2}[/.][0-9]{1,2}"#,
        #"[0-9]{1,2}\s*일"#,
        #"(?:(?:이번|다다음|다음|담|지난)\s*주\s*)?[월화수목금토일]요일"#,
        "내일모레|오늘|내일|모레|글피",
    ].joined(separator: "|")

    private static func takeDays(_ text: inout QuickText, into found: inout Found, today: DayKey, calendar: Calendar) {
        // 1월 3일~5일, 3~5일, 1/3-1/5, 금요일부터 일요일까지
        let left = dayToken + #"|[0-9]{1,2}\s*월\s*[0-9]{1,2}|[0-9]{1,2}"#
        let range: String = [start, "(", left, #")\s*(?:부터|~|-|–)\s*("#, dayToken, ")", end].joined()
        if let match = text.first(range),
           let first = match.groups[0], let last = match.groups[1],
           let firstDay = resolve(first, today: today, calendar: calendar) ?? resolve(first + "일", today: today, calendar: calendar),
           let lastDay = resolve(last, today: today, calendar: calendar, after: firstDay) {
            let length = firstDay.days(to: lastDay, calendar: calendar)
            if length >= 0, length <= 366 {
                text.remove(match.range)
                found.day = firstDay
                found.schedule.extraDays = length
                return
            }
        }
        // 3일 뒤, 이틀 뒤, 2주 뒤, 일주일 후
        let later = #"\s*(?:뒤|후)"#
        if let match = text.first(start + #"([0-9]{1,3})\s*(일|주)"# + later + end), let count = match.int(0) {
            text.remove(match.range)
            found.day = today.adding(days: match.groups[1] == "주" ? count * 7 : count, calendar: calendar)
            return
        }
        for (word, count) in [("하루", 1), ("이틀", 2), ("사흘", 3), ("나흘", 4), ("일주일", 7), ("보름", 15)] {
            if let match = text.first(start + word + later + end) {
                text.remove(match.range)
                found.day = today.adding(days: count, calendar: calendar)
                return
            }
        }
        if let match = text.first(start + "(" + dayToken + ")" + end),
           let written = match.groups[0], let day = resolve(written, today: today, calendar: calendar) {
            text.remove(match.range)
            found.day = day
            return
        }
        // "내일저녁", "오늘밤": 붙여 쓴 말에서 날짜만 떼어 낸다
        if let match = text.first(start + "(오늘|내일|모레)(?=점심|저녁|아침|새벽|밤|낮|오전|오후)"), let written = match.groups[0] {
            text.remove(match.range)
            found.day = resolve(written, today: today, calendar: calendar)
            return
        }
        if let match = text.first(start + #"(이번\s*|다음\s*)?주말"# + end) {
            text.remove(match.range)
            let current = mondayIndex(of: today, calendar: calendar)
            let isNext = match.groups[0]?.hasPrefix("다음") == true
            // 이번 주말: 토요일부터 이틀. 일요일에 적었으면 오늘 하루
            if !isNext && current == 6 {
                found.day = today
            } else {
                found.day = today.adding(days: 5 - current + (isNext ? 7 : 0), calendar: calendar)
                found.schedule.extraDays = max(found.schedule.extraDays, 1)
            }
            return
        }
        // 어제·그저께·12월 3일 같은 지난 날도 적을 수 있다
        if let match = text.first(start + "(어제|그저께|그제)" + end) {
            text.remove(match.range)
            found.day = today.adding(days: match.groups[0] == "어제" ? -1 : -2, calendar: calendar)
        }
    }

    /// 날짜를 적은 말 하나 → 날. `after` 가 있으면 그날이거나 그 뒤의 가장 가까운 날.
    private static func resolve(_ written: String, today: DayKey, calendar: Calendar, after first: DayKey? = nil) -> DayKey? {
        let text = QuickText(written)
        if let match = text.first(#"^(20[0-9]{2})\D+([0-9]{1,2})\D+([0-9]{1,2})"#), let year = match.int(0) {
            return QuickEntryParser.validDay(year, match.int(1), match.int(2))
        }
        if let match = text.first(#"^(이번|다음|담)\s*달\s*([0-9]{1,2})"#) {
            let month = today.monthKey.adding(months: match.groups[0] == "이번" ? 0 : 1)
            return QuickEntryParser.validDay(month.year, month.month, match.int(1))
        }
        if let match = text.first(#"^([0-9]{1,2})\s*(?:월|/|\.)\s*([0-9]{1,2})"#) {
            let base = first ?? today
            let days = (-1...1).compactMap { QuickEntryParser.validDay(base.year + $0, match.int(0), match.int(1)) }
            // 막 지난 날(한 달 안)은 지난 일정을 적는 것으로 보고, 더 지난 날은 내년으로 본다
            let earliest = first ?? today.adding(days: -31, calendar: calendar)
            return days.first { $0 >= earliest }
        }
        if let match = text.first(#"^([0-9]{1,2})\s*일$"#) {
            let base = first ?? today
            let days = (0...2).compactMap { offset -> DayKey? in
                let month = base.monthKey.adding(months: offset)
                return QuickEntryParser.validDay(month.year, month.month, match.int(0))
            }
            return days.first { $0 >= base }
        }
        if let match = text.first(#"^(?:(이번|다다음|다음|담|지난)\s*주\s*)?([월화수목금토일])요일"#),
           let name = match.groups[1], let target = weekdays.firstIndex(of: name) {
            let current = mondayIndex(of: today, calendar: calendar)
            switch match.groups[0] {
            case "이번": return today.adding(days: target - current, calendar: calendar)
            case "다음", "담": return today.adding(days: target - current + 7, calendar: calendar)
            case "다다음": return today.adding(days: target - current + 14, calendar: calendar)
            case "지난": return today.adding(days: target - current - 7, calendar: calendar)
            default:
                let base = first ?? today
                let from = mondayIndex(of: base, calendar: calendar)
                return base.adding(days: (target - from + 7) % 7, calendar: calendar)
            }
        }
        let offsets = ["오늘": 0, "내일": 1, "모레": 2, "내일모레": 2, "글피": 3]
        return offsets[written].map { today.adding(days: $0, calendar: calendar) }
    }

    // MARK: - Time

    private static let period = "오전|오후|아침|새벽|점심|낮|저녁|밤"
    /// 때 + 시각. 자리는 차례로 때, 시, :분, 분, 반
    private static let clock: String = [
        "(?:(", period, #")\s*)?"#,
        #"([0-9]{1,2})\s*(?::\s*([0-9]{2})|시(?!간)(?:\s*([0-9]{1,2})\s*분|\s*(반)(?=\s|$|에|까지|부터|쯤|[~\-–]))?)"#,
    ].joined()

    private static func takeTime(_ text: inout QuickText, into found: inout Found) {
        spellOutHours(&text)
        let front = #"(?<![0-9:./])"#
        let back = #"(?:까지|부터|에는|에|쯤|정도)?(?=\s|$|[가-힣])"#
        let joint = #"\s*(?:부터|에서|~|-|–)\s*"#
        let hint = periodHint(in: text)

        // 3시~5시, 오후 2시 30분부터 4시까지, 14:00-15:30
        if let match = text.first(front + clock + joint + clock + back),
           let from = minute(match, at: 0, hint: hint), let to = endMinute(match, at: 5, after: from) {
            text.remove(match.range)
            setTime(from, to, meal: match.groups[0], into: &found)
            return
        }
        // 3~5시
        let shortRange: String = [front, "(?:(", period, #")\s*)?([0-9]{1,2})\s*[~\-–]\s*"#, clock, back].joined()
        if let match = text.first(shortRange),
           let hour = match.int(1),
           let from = minute(period: match.groups[0], hour: hour, minute: 0, hint: hint),
           let to = endMinute(match, at: 2, after: from) {
            text.remove(match.range)
            setTime(from, to, meal: match.groups[0], into: &found)
            return
        }
        if let match = text.first(front + clock + back),
           let from = minute(match, at: 0, hint: hint) {
            text.remove(match.range)
            // 따로 적지 않으면 한 시간. "2시간", "1시간 반"
            var length = 60
            if let lasting = text.first(#"(?<![0-9])([0-9]{1,2})\s*시간(?:\s*(반)|\s*([0-9]{1,2})\s*분)?(?:\s*동안)?(?=\s|$)"#), let hours = lasting.int(0) {
                text.remove(lasting.range)
                let extra = lasting.groups[1] != nil ? 30 : (lasting.int(2) ?? 0)
                length = max(15, hours * 60 + extra)
            }
            setTime(from, from + length, meal: match.groups[0], into: &found)
        }
    }

    private static func setTime(_ from: Int, _ to: Int, meal: String?, into found: inout Found) {
        found.schedule.startMinute = from
        found.schedule.endMinute = to
        if let meal, ["점심", "저녁", "아침"].contains(meal) {
            found.meal = meal
        }
    }

    /// "세시 반" → "3시 반", "정오" → "12시"
    private static func spellOutHours(_ text: inout QuickText) {
        let hours = ["열두": 12, "열한": 11, "한": 1, "두": 2, "세": 3, "네": 4, "다섯": 5, "여섯": 6, "일곱": 7, "여덟": 8, "아홉": 9, "열": 10]
        let pattern = "(?<![가-힣])(열두|열한|다섯|여섯|일곱|여덟|아홉|한|두|세|네|열)\\s?시(?!간)(?=\\s|$|반|에|부터|까지|쯤|~|-)"
        while let match = text.first(pattern), let word = match.groups[0], let hour = hours[word] {
            text.replace(match.range, with: String(hour) + "시")
        }
        if let match = text.first("(?<![가-힣])정오(?=\\s|$|에|부터|까지)") {
            text.replace(match.range, with: "낮 12시")
        } else if let match = text.first("(?<![가-힣])자정(?=\\s|$|에|부터|까지)") {
            text.replace(match.range, with: "밤 12시")
        }
    }

    /// 시각에 붙여 쓰지 않은 "저녁 약속 8시"도 저녁으로 알아듣는다
    private static func periodHint(in text: QuickText) -> String? {
        if text.first("저녁|(?<![가-힣])밤(?![가-힣])|회식|(?<![가-힣])술") != nil { return "저녁" }
        if text.first("아침|새벽|조식|등산") != nil { return "아침" }
        return nil
    }

    /// `clock` 의 자리(때, 시, :분, 분, 반)가 `index` 부터 놓인 짝에서 시각을 읽는다
    private static func minute(_ match: QuickText.Match, at index: Int, hint: String?) -> Int? {
        guard let hour = match.int(index + 1) else { return nil }
        return minute(period: match.groups[index], hour: hour, minute: minutes(match, at: index), hint: hint)
    }

    private static func minutes(_ match: QuickText.Match, at index: Int) -> Int {
        if match.groups[index + 4] != nil { return 30 }
        return match.int(index + 2) ?? match.int(index + 3) ?? 0
    }

    private static func minute(period: String?, hour: Int, minute: Int, hint: String?) -> Int? {
        guard hour <= 24, minute < 60 else { return nil }
        var result = hour
        if hour <= 12 {
            switch period {
            case "오전", "아침", "새벽":
                result = hour == 12 ? 0 : hour
            case "오후":
                result = hour == 12 ? 12 : hour + 12
            case "점심", "낮":
                result = hour >= 10 ? hour : hour + 12
            case "저녁":
                result = hour + 12
            case "밤":
                // 밤 12시와 밤 1시는 다음 날로 넘어간 시각
                result = hour == 12 ? 24 : (hour <= 5 ? hour + 24 : hour + 12)
            default:
                // 때를 안 적었으면 1~7시는 오후로 본다 (저녁이라는 말이 있으면 8~11시도)
                if hint == "아침" {
                    result = hour
                } else if (1...7).contains(hour) || (hint == "저녁" && (8...11).contains(hour)) {
                    result = hour + 12
                }
            }
        }
        return result * 60 + minute
    }

    /// 끝나는 시각: 때를 안 적었으면 시작보다 뒤인 가장 가까운 시각 ("10시~1시" = 오전 10시부터 오후 1시)
    private static func endMinute(_ match: QuickText.Match, at index: Int, after from: Int) -> Int? {
        guard let hour = match.int(index + 1), hour <= 24 else { return nil }
        let extra = minutes(match, at: index)
        guard extra < 60 else { return nil }
        if let period = match.groups[index], let written = minute(period: period, hour: hour, minute: extra, hint: nil) {
            return written > from ? written : written + 1_440
        }
        return [hour, hour + 12, hour + 24, hour + 36].map { $0 * 60 + extra }.first { $0 > from }
    }
}
