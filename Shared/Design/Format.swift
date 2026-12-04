import Foundation

// MARK: - WonFormat

/// 원(KRW) 금액 표기. 항상 세 자리마다 쉼표("1,234,567").
/// 포매터는 한 번만 만들어 재사용한다 (달력 칸·위젯처럼 많이 부르는 곳 대비).
///
/// | 함수 | 예 |
/// |---|---|
/// | `number(12000)` | "12,000" |
/// | `full(12000)` | "12,000원" |
/// | `signed(12000, kind: .expense)` | "-12,000원" |
/// | `signed(500000, kind: .income)` | "+500,000원" |
/// | `compact(15500)` | "1.6만" |
/// | `koreanUnits(1234567)` | "123만 4,567원" |
enum WonFormat {
    /// 금액을 가릴 때 쓰는 글자 (위젯 "금액 숨기기")
    static let hiddenText = "•••••"

    private static let groupingFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = ","
        formatter.groupingSize = 3
        formatter.minusSign = "-"
        formatter.maximumFractionDigits = 0
        return formatter
    }()

    /// "12,000" (음수는 "-12,000")
    static func number(_ value: Won) -> String {
        groupingFormatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// "12,000원"
    static func full(_ value: Won) -> String {
        number(value) + "원"
    }

    /// 목록용 부호 붙은 금액: 지출 "-12,000원", 수입 "+500,000원".
    /// 부호는 kind 로 정하고 금액은 절댓값을 쓴다. 0 이면 부호 없이 "0원".
    static func signed(_ value: Won, kind: TransactionKind) -> String {
        let magnitude = value.magnitude
        guard magnitude > 0 else { return "0원" }
        return kind.sign + grouped(magnitude) + "원"
    }

    /// 좁은 곳(달력 칸, 차트 축, 위젯)용 짧은 표기. "원"은 붙이지 않는다.
    /// - 1만 미만: "8,000"
    /// - 100만 미만: "1.2만" (0.1만 단위 반올림, 끝의 ".0"은 지움 → "1만", "100만")
    /// - 1억 미만: "125만", "1,250만" (만 단위 반올림)
    /// - 1억 이상: "1.2억", "12.3억" (0.1억 단위 반올림)
    /// - 음수는 앞에 "-"를 붙인다.
    /// 반올림은 사사오입(.5는 올림): 15,500 → "1.6만", 999,999 → "100만", 99,999,999 → "1억".
    static func compact(_ value: Won) -> String {
        let sign = value < 0 ? "-" : ""
        return sign + compactMagnitude(value.magnitude)
    }

    /// 짧은 표기 + 부호: 수입 "+50만", 지출 "-1.2만". 0 이면 "0".
    static func compactSigned(_ value: Won, kind: TransactionKind) -> String {
        let magnitude = value.magnitude
        guard magnitude > 0 else { return "0" }
        return kind.sign + compactMagnitude(magnitude)
    }

    /// 금액을 한국어 단위로 풀어 읽기: "123만 4,567원", "1억 5,000만원", "5만원".
    /// 금액 입력 화면에서 큰 숫자 아래에 보여 주면 자릿수를 헷갈리지 않는다.
    static func koreanUnits(_ value: Won) -> String {
        let magnitude = value.magnitude
        guard magnitude > 0 else { return "0원" }
        let sign = value < 0 ? "-" : ""
        let eok = magnitude / 100_000_000
        let man = (magnitude % 100_000_000) / 10_000
        let rest = magnitude % 10_000
        var parts: [String] = []
        if eok > 0 { parts.append(grouped(eok) + "억") }
        if man > 0 { parts.append(grouped(man) + "만") }
        if rest > 0 { parts.append(grouped(rest)) }
        return sign + parts.joined(separator: " ") + "원"
    }

    /// 비율(0.654) → "65%". 무한대·NaN 은 "0%".
    static func percent(_ ratio: Double) -> String {
        guard ratio.isFinite else { return "0%" }
        let clamped = min(max(ratio * 100, -1_000_000), 1_000_000)
        return String(Int(clamped.rounded())) + "%"
    }

    // MARK: Private

    private static func grouped(_ magnitude: UInt) -> String {
        groupingFormatter.string(from: NSNumber(value: magnitude)) ?? String(magnitude)
    }

    private static func compactMagnitude(_ magnitude: UInt) -> String {
        if magnitude < 10_000 {
            return grouped(magnitude)
        }
        if magnitude < 1_000_000 {
            // 0.1만(= 1,000원) 단위로 반올림
            let tenths = (magnitude + 500) / 1_000
            return decimalString(tenths) + "만"
        }
        if magnitude < 100_000_000 {
            let man = (magnitude + 5_000) / 10_000
            // 반올림해서 1억이 되면 억 표기로 넘긴다 ("10,000만" 대신 "1억")
            if man < 10_000 {
                return grouped(man) + "만"
            }
        }
        // 0.1억(= 1,000만원) 단위로 반올림
        let tenths = (magnitude + 5_000_000) / 10_000_000
        return decimalString(tenths) + "억"
    }

    /// 0.1 단위 정수 → "1.2" / "100" / "1,234.5" (끝의 .0 은 지운다)
    private static func decimalString(_ tenths: UInt) -> String {
        let whole = tenths / 10
        let fraction = tenths % 10
        if fraction == 0 {
            return grouped(whole)
        }
        return grouped(whole) + "." + String(fraction)
    }
}

// MARK: - DateText

/// 날짜·시간 표기 (한국어). 모두 `Calendar.app` 기준이고 포매터는 한 번만 만든다.
///
/// | 함수 | 예 |
/// |---|---|
/// | `monthTitle(m)` | "2026년 12월" |
/// | `monthShort(m)` | "12월" |
/// | `dayTitle(d)` | "12월 4일 금요일" |
/// | `dayShort(d)` | "4일 (금)" |
/// | `dayWithWeekday(d)` | "4일 금요일" |
/// | `monthDay(d)` | "12.4" |
/// | `weekdaySymbol(6)` | "금" |
/// | `time(date)` | "오후 2:00" |
/// | `timeRange(start:end:)` | "오후 2:00 – 3:00" |
/// | `relativeDay(d, today:)` | "오늘" / "내일" / "어제" / "12.8 (화)" |
enum DateText {
    private static let weekdaySymbols: [String] = ["일", "월", "화", "수", "목", "금", "토"]

    /// "오후 2:00"
    private static let timeFormatter: DateFormatter = makeFormatter("a h:mm")
    /// "2:00" (오전/오후 없이)
    private static let clockFormatter: DateFormatter = makeFormatter("h:mm")

    private static func makeFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.calendar = Calendar.app
        formatter.timeZone = Calendar.app.timeZone
        formatter.amSymbol = "오전"
        formatter.pmSymbol = "오후"
        formatter.dateFormat = format
        return formatter
    }

    // MARK: Month

    /// "2026년 12월"
    static func monthTitle(_ month: MonthKey) -> String {
        "\(month.year)년 \(month.month)월"
    }

    /// 그 해(currentYear)면 "12월", 다른 해면 "2027년 1월"
    static func monthTitle(_ month: MonthKey, hidingYear currentYear: Int) -> String {
        month.year == currentYear ? monthShort(month) : monthTitle(month)
    }

    /// "12월"
    static func monthShort(_ month: MonthKey) -> String {
        "\(month.month)월"
    }

    /// "2026년"
    static func yearTitle(_ year: Int) -> String {
        "\(year)년"
    }

    // MARK: Day

    /// "12월 4일 금요일"
    static func dayTitle(_ day: DayKey, calendar: Calendar = .app) -> String {
        let weekday = weekdayName(day.weekday(calendar: calendar))
        return "\(day.month)월 \(day.day)일 \(weekday)"
    }

    /// "4일 (금)"
    static func dayShort(_ day: DayKey, calendar: Calendar = .app) -> String {
        let symbol = weekdaySymbol(day.weekday(calendar: calendar))
        return "\(day.day)일 (\(symbol))"
    }

    /// "4일 금요일" (가계부 날짜별 묶음 머리글)
    static func dayWithWeekday(_ day: DayKey, calendar: Calendar = .app) -> String {
        let weekday = weekdayName(day.weekday(calendar: calendar))
        return "\(day.day)일 \(weekday)"
    }

    /// "12월 4일"
    static func monthDayLong(_ day: DayKey) -> String {
        "\(day.month)월 \(day.day)일"
    }

    /// "12.4"
    static func monthDay(_ day: DayKey) -> String {
        "\(day.month).\(day.day)"
    }

    /// "12.4" (Date 버전)
    static func monthDay(_ date: Date, calendar: Calendar = .app) -> String {
        monthDay(DayKey(date: date, calendar: calendar))
    }

    /// "2026년 12월 4일"
    static func fullDate(_ day: DayKey) -> String {
        "\(day.year)년 \(day.month)월 \(day.day)일"
    }

    /// 여러 날: "12.10 – 12.12", 하루면 "12.10"
    static func dayRange(from start: DayKey, to end: DayKey) -> String {
        if start == end {
            return monthDay(start)
        }
        return monthDay(start) + " – " + monthDay(end)
    }

    // MARK: Weekday

    /// 1 = "일" … 7 = "토". 범위를 벗어나면 빈 문자열.
    static func weekdaySymbol(_ weekday: Int) -> String {
        guard (1...7).contains(weekday) else { return "" }
        return weekdaySymbols[weekday - 1]
    }

    /// 1 = "일요일" … 7 = "토요일". 범위를 벗어나면 빈 문자열.
    static func weekdayName(_ weekday: Int) -> String {
        let symbol = weekdaySymbol(weekday)
        return symbol.isEmpty ? "" : symbol + "요일"
    }

    // MARK: Time

    /// "오후 2:00"
    static func time(_ date: Date) -> String {
        timeFormatter.string(from: date)
    }

    /// 같은 날 같은 오전/오후면 "오후 2:00 – 3:00", 아니면 "오전 11:00 – 오후 1:00".
    /// 끝이 시작보다 빠르거나 같으면 시작 시각만.
    static func timeRange(start: Date, end: Date, calendar: Calendar = .app) -> String {
        let startText = time(start)
        guard end > start else { return startText }
        let sameDay = DayKey(date: start, calendar: calendar) == DayKey(date: end, calendar: calendar)
        let startIsPM = calendar.component(.hour, from: start) >= 12
        let endIsPM = calendar.component(.hour, from: end) >= 12
        if sameDay && startIsPM == endIsPM {
            return startText + " – " + clockFormatter.string(from: end)
        }
        return startText + " – " + time(end)
    }

    // MARK: Relative

    /// "오늘", "내일", "어제", 그 밖에는 "12.8 (화)"
    static func relativeDay(_ day: DayKey, today: DayKey, calendar: Calendar = .app) -> String {
        let offset = today.days(to: day, calendar: calendar)
        switch offset {
        case 0:
            return "오늘"
        case 1:
            return "내일"
        case -1:
            return "어제"
        default:
            let symbol = weekdaySymbol(day.weekday(calendar: calendar))
            return monthDay(day) + " (" + symbol + ")"
        }
    }

    /// 다가오는 일정의 시작 표시: "오늘 오후 2:00", "내일" (하루 종일), "12.8 (화) 오후 2:00"
    static func relativeStart(_ start: Date, isAllDay: Bool, today: DayKey, calendar: Calendar = .app) -> String {
        let dayText = relativeDay(DayKey(date: start, calendar: calendar), today: today, calendar: calendar)
        return isAllDay ? dayText : dayText + " " + time(start)
    }
}
