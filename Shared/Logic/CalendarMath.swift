import Foundation

/// 오늘을 기준으로 한 달의 위치.
enum MonthPhase: String, Hashable, Sendable {
    /// 지난 달
    case past
    /// 이번 달
    case current
    /// 다음 달 이후
    case future

    init(month: MonthKey, today: DayKey) {
        let currentMonth = today.monthKey
        if month < currentMonth {
            self = .past
        } else if month > currentMonth {
            self = .future
        } else {
            self = .current
        }
    }
}

/// 달력 격자·날짜 조합 도우미. Foundation 만 쓰므로 앱과 위젯에서 함께 쓴다.
enum CalendarMath {
    /// 화면에 보여줄 요일 순서. 값은 1 = 일요일 … 7 = 토요일.
    static func weekdayOrder(weekStartsOnMonday: Bool) -> [Int] {
        weekStartsOnMonday ? [2, 3, 4, 5, 6, 7, 1] : [1, 2, 3, 4, 5, 6, 7]
    }

    /// 요일(1 = 일요일 … 7 = 토요일)이 격자의 몇 번째 칸(0...6)에 오는지.
    static func column(ofWeekday weekday: Int, weekStartsOnMonday: Bool) -> Int {
        let sundayBased = ((weekday - 1) % 7 + 7) % 7
        if weekStartsOnMonday {
            return (sundayBased + 6) % 7
        }
        return sundayBased
    }

    /// 한 달 달력 격자. 7칸짜리 주(행) 배열이며 그 달이 아닌 칸은 nil.
    /// 행 수는 달에 따라 4~6개.
    static func weeks(of month: MonthKey, weekStartsOnMonday: Bool, calendar: Calendar = .app) -> [[DayKey?]] {
        let days = month.days(calendar: calendar)
        guard let first = days.first else { return [] }
        let leading = column(ofWeekday: first.weekday(calendar: calendar), weekStartsOnMonday: weekStartsOnMonday)
        var cells: [DayKey?] = Array(repeating: nil, count: leading)
        for day in days {
            cells.append(day)
        }
        while cells.count % 7 != 0 {
            cells.append(nil)
        }
        var rows: [[DayKey?]] = []
        var index = 0
        while index + 7 <= cells.count {
            rows.append(Array(cells[index..<(index + 7)]))
            index += 7
        }
        return rows
    }

    /// day 날짜의 hour시 minute분.
    static func date(on day: DayKey, hour: Int, minute: Int = 0, calendar: Calendar = .app) -> Date {
        let components = DateComponents(year: day.year, month: day.month, day: day.day, hour: hour, minute: minute)
        return calendar.date(from: components) ?? day.date(calendar: calendar)
    }

    /// day 날짜에 time 의 시·분을 붙인 시각.
    static func combine(day: DayKey, timeOf time: Date, calendar: Calendar = .app) -> Date {
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        return date(on: day, hour: parts.hour ?? 9, minute: parts.minute ?? 0, calendar: calendar)
    }

    /// start 부터 end 까지(양끝 포함) 날짜 목록. 안전을 위해 최대 limit 개까지만 만든다.
    static func days(from start: DayKey, through end: DayKey, limit: Int = 1000, calendar: Calendar = .app) -> [DayKey] {
        guard start <= end else { return [] }
        var result: [DayKey] = []
        var current = start
        while current <= end && result.count < limit {
            result.append(current)
            current = current.adding(days: 1, calendar: calendar)
        }
        return result
    }

    /// 해당 연도가 윤년인지
    static func isLeapYear(_ year: Int) -> Bool {
        (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
    }
}
