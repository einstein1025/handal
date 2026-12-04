import Foundation

/// 한국 공휴일 계산.
/// - 양력 공휴일은 날짜가 고정되어 있다.
/// - 음력 공휴일(설날·부처님오신날·추석)은 한국 표준시(KST) 기준으로 삭(新月)과 중기(中氣)를 천문 계산해서 구한다.
///   중국 음력과 하루 차이가 나는 해(예: 2027년 설날)도 한국 달력대로 나온다.
/// - 대체공휴일 규칙(2023년 개정 기준)을 적용한다.
/// - 선거일·임시공휴일처럼 그때그때 정하는 휴일은 포함하지 않는다.
enum KoreanHolidays {
    private static let lock = NSLock()
    private static var cache: [Int: [Holiday]] = [:]

    /// 그 해의 모든 공휴일 (날짜순)
    static func holidays(in year: Int) -> [Holiday] {
        lock.lock()
        defer { lock.unlock() }
        if let cached = cache[year] {
            return cached
        }
        let computed = compute(year: year)
        cache[year] = computed
        return computed
    }

    /// 그 달의 공휴일을 날짜별로
    static func holidaysByDay(in month: MonthKey) -> [DayKey: [Holiday]] {
        var result: [DayKey: [Holiday]] = [:]
        for holiday in holidays(in: month.year) where month.contains(holiday.day) {
            result[holiday.day, default: []].append(holiday)
        }
        return result
    }

    static func holidays(on day: DayKey) -> [Holiday] {
        holidays(in: day.year).filter { $0.day == day }
    }

    static func isHoliday(_ day: DayKey) -> Bool {
        !holidays(on: day).isEmpty
    }

    // MARK: - 계산

    /// 공휴일 계산은 기기 시간대와 상관없이 한국 시간 기준으로 한다.
    static let koreaCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "ko_KR")
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? TimeZone(secondsFromGMT: 9 * 3600) ?? TimeZone.current
        return calendar
    }()

    private enum SubstituteRule {
        /// 대체공휴일 없음 (신정, 현충일)
        case none
        /// 토·일요일과 겹치면 (부처님오신날, 성탄절)
        case weekend
        /// 토·일요일 또는 다른 공휴일과 겹치면 (어린이날, 국경일)
        case weekendOrOverlap
        /// 연휴 중 일요일 또는 다른 공휴일과 겹치면 (설날, 추석)
        case sundayOrOverlap
    }

    private struct Entry {
        var days: [DayKey]
        var name: String
        var rule: SubstituteRule
    }

    private static func compute(year: Int) -> [Holiday] {
        let cal = koreaCalendar

        func day(_ month: Int, _ day: Int) -> DayKey {
            DayKey(year: year, month: month, day: day)
        }

        let seollal = LunarAstronomy.lunarMonthStart(year: year, principalTermLongitude: 330, approximateMonth: 2, approximateDay: 19)
        let buddhaMonthStart = LunarAstronomy.lunarMonthStart(year: year, principalTermLongitude: 60, approximateMonth: 5, approximateDay: 21)
        let chuseokMonthStart = LunarAstronomy.lunarMonthStart(year: year, principalTermLongitude: 180, approximateMonth: 9, approximateDay: 23)
        let chuseok = chuseokMonthStart.adding(days: 14, calendar: cal)

        let entries: [Entry] = [
            Entry(days: [day(1, 1)], name: "신정", rule: .none),
            Entry(days: [seollal.adding(days: -1, calendar: cal), seollal, seollal.adding(days: 1, calendar: cal)], name: "설날", rule: .sundayOrOverlap),
            Entry(days: [day(3, 1)], name: "삼일절", rule: .weekendOrOverlap),
            Entry(days: [day(5, 5)], name: "어린이날", rule: .weekendOrOverlap),
            Entry(days: [buddhaMonthStart.adding(days: 7, calendar: cal)], name: "부처님오신날", rule: .weekend),
            Entry(days: [day(6, 6)], name: "현충일", rule: .none),
            Entry(days: [day(8, 15)], name: "광복절", rule: .weekendOrOverlap),
            Entry(days: [chuseok.adding(days: -1, calendar: cal), chuseok, chuseok.adding(days: 1, calendar: cal)], name: "추석", rule: .sundayOrOverlap),
            Entry(days: [day(10, 3)], name: "개천절", rule: .weekendOrOverlap),
            Entry(days: [day(10, 9)], name: "한글날", rule: .weekendOrOverlap),
            Entry(days: [day(12, 25)], name: "성탄절", rule: .weekend),
        ]

        var holidays: [Holiday] = []
        for entry in entries {
            for d in entry.days {
                holidays.append(Holiday(day: d, name: entry.name, isSubstitute: false))
            }
        }

        // 날짜별로 몇 개의 공휴일 이름이 걸려 있는지 (겹침 판단용)
        var namesByDay: [DayKey: Set<String>] = [:]
        for holiday in holidays {
            namesByDay[holiday.day, default: []].insert(holiday.name)
        }
        var occupied = Set(holidays.map { $0.day })

        func isWeekend(_ d: DayKey) -> Bool {
            let weekday = d.weekday(calendar: cal)
            return weekday == 1 || weekday == 7
        }

        func overlapsOther(_ d: DayKey, name: String) -> Bool {
            (namesByDay[d]?.subtracting([name]).isEmpty == false)
        }

        // 날짜순으로 처리해야 대체공휴일이 겹치지 않게 차례로 배정된다.
        let ordered = entries.sorted { ($0.days.first ?? day(1, 1)) < ($1.days.first ?? day(1, 1)) }
        for entry in ordered {
            guard let last = entry.days.last else { continue }
            let needsSubstitute: Bool
            switch entry.rule {
            case .none:
                needsSubstitute = false
            case .weekend:
                needsSubstitute = entry.days.contains(where: isWeekend)
            case .weekendOrOverlap:
                needsSubstitute = entry.days.contains { isWeekend($0) || overlapsOther($0, name: entry.name) }
            case .sundayOrOverlap:
                needsSubstitute = entry.days.contains { $0.weekday(calendar: cal) == 1 || overlapsOther($0, name: entry.name) }
            }
            guard needsSubstitute else { continue }

            var candidate = last.adding(days: 1, calendar: cal)
            var guardCount = 0
            while (isWeekend(candidate) || occupied.contains(candidate)) && guardCount < 30 {
                candidate = candidate.adding(days: 1, calendar: cal)
                guardCount += 1
            }
            occupied.insert(candidate)
            holidays.append(Holiday(day: candidate, name: "대체공휴일", isSubstitute: true))
        }

        return holidays.sorted { lhs, rhs in
            if lhs.day != rhs.day { return lhs.day < rhs.day }
            return lhs.name < rhs.name
        }
    }
}

/// 음력 계산에 필요한 최소한의 천문 계산 (Jean Meeus, Astronomical Algorithms).
/// - 삭(新月): 49장 공식 (오차 1분 안팎)
/// - 태양 겉보기 황경: 25장 저정밀 공식 (오차 0.01° ≈ 15분)
enum LunarAstronomy {
    /// 그 해의 중기(principalTermLongitude, 도)가 들어 있는 음력 달의 첫날(KST).
    /// 예: 330°(우수) → 음력 1월 1일(설날), 60°(소만) → 음력 4월 1일, 180°(추분) → 음력 8월 1일
    static func lunarMonthStart(year: Int, principalTermLongitude: Double, approximateMonth: Int, approximateDay: Int) -> DayKey {
        let guess = julianDay(year: year, month: approximateMonth, day: approximateDay)
        let termJDE = solarTermJDE(longitude: principalTermLongitude, near: guess)
        let termDay = koreaDay(jde: termJDE)

        var k = ((termJDE - 2451550.09766) / 29.530588861).rounded(.down)
        var steps = 0
        while koreaDay(jde: newMoonJDE(k: k)) > termDay && steps < 5 {
            k -= 1
            steps += 1
        }
        steps = 0
        while koreaDay(jde: newMoonJDE(k: k + 1)) <= termDay && steps < 5 {
            k += 1
            steps += 1
        }
        return koreaDay(jde: newMoonJDE(k: k))
    }

    // MARK: Julian Day

    static func julianDay(of date: Date) -> Double {
        date.timeIntervalSince1970 / 86400.0 + 2440587.5
    }

    static func date(ofJulianDay jd: Double) -> Date {
        Date(timeIntervalSince1970: (jd - 2440587.5) * 86400.0)
    }

    /// 그레고리력 날짜(UTC 0시)의 율리우스일
    static func julianDay(year: Int, month: Int, day: Int) -> Double {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0) ?? TimeZone.current
        let date = utc.date(from: DateComponents(year: year, month: month, day: day)) ?? Date(timeIntervalSince1970: 0)
        return julianDay(of: date)
    }

    /// ΔT = TT - UT (초). Espenak & Meeus 2005~2050년 근사식.
    static func deltaTSeconds(jde: Double) -> Double {
        let year = 2000.0 + (jde - 2451545.0) / 365.25
        let t = year - 2000.0
        return 62.92 + 0.32217 * t + 0.005589 * t * t
    }

    /// 역학시(JDE)를 한국 날짜로
    static func koreaDay(jde: Double) -> DayKey {
        let jdUT = jde - deltaTSeconds(jde: jde) / 86400.0
        return DayKey(date: date(ofJulianDay: jdUT), calendar: KoreanHolidays.koreaCalendar)
    }

    // MARK: 삭 (Meeus 49장)

    static func newMoonJDE(k: Double) -> Double {
        let t = k / 1236.85
        let t2 = t * t
        let t3 = t2 * t
        let t4 = t3 * t

        var jde = 2451550.09766 + 29.530588861 * k
        jde += 0.00015437 * t2
        jde -= 0.000000150 * t3
        jde += 0.00000000073 * t4

        let e = 1.0 - 0.002516 * t - 0.0000074 * t2
        let m = radians(2.5534 + 29.10535670 * k - 0.0000014 * t2 - 0.00000011 * t3)
        var mpDeg = 201.5643 + 385.81693528 * k
        mpDeg += 0.0107582 * t2 + 0.00001238 * t3 - 0.000000058 * t4
        let mp = radians(mpDeg)
        var fDeg = 160.7108 + 390.67050284 * k
        fDeg += -0.0016118 * t2 - 0.00000227 * t3 + 0.000000011 * t4
        let f = radians(fDeg)
        let omega = radians(124.7746 - 1.56375588 * k + 0.0020672 * t2 + 0.00000215 * t3)

        var c = 0.0
        c += -0.40720 * sin(mp)
        c += 0.17241 * e * sin(m)
        c += 0.01608 * sin(2 * mp)
        c += 0.01039 * sin(2 * f)
        c += 0.00739 * e * sin(mp - m)
        c += -0.00514 * e * sin(mp + m)
        c += 0.00208 * e * e * sin(2 * m)
        c += -0.00111 * sin(mp - 2 * f)
        c += -0.00057 * sin(mp + 2 * f)
        c += 0.00056 * e * sin(2 * mp + m)
        c += -0.00042 * sin(3 * mp)
        c += 0.00042 * e * sin(m + 2 * f)
        c += 0.00038 * e * sin(m - 2 * f)
        c += -0.00024 * e * sin(2 * mp - m)
        c += -0.00017 * sin(omega)
        c += -0.00007 * sin(mp + 2 * m)
        c += 0.00004 * sin(2 * mp - 2 * f)
        c += 0.00004 * sin(3 * m)
        c += 0.00003 * sin(mp + m - 2 * f)
        c += 0.00003 * sin(2 * mp + 2 * f)
        c += -0.00003 * sin(mp + m + 2 * f)
        c += 0.00003 * sin(mp - m + 2 * f)
        c += -0.00002 * sin(mp - m - 2 * f)
        c += -0.00002 * sin(3 * mp + m)
        c += 0.00002 * sin(4 * mp)

        // 행성 섭동 보정
        let a1 = radians(299.77 + 0.107408 * k - 0.009173 * t2)
        let a2 = radians(251.88 + 0.016321 * k)
        let a3 = radians(251.83 + 26.651886 * k)
        let a4 = radians(349.42 + 36.412478 * k)
        let a5 = radians(84.66 + 18.206239 * k)
        let a6 = radians(141.74 + 53.303771 * k)
        let a7 = radians(207.14 + 2.453732 * k)
        let a8 = radians(154.84 + 7.306860 * k)
        let a9 = radians(34.52 + 27.261239 * k)
        let a10 = radians(207.19 + 0.121824 * k)
        let a11 = radians(291.34 + 1.844379 * k)
        let a12 = radians(161.72 + 24.198154 * k)
        let a13 = radians(239.56 + 25.513099 * k)
        let a14 = radians(331.55 + 3.592518 * k)

        var p = 0.0
        p += 0.000325 * sin(a1)
        p += 0.000165 * sin(a2)
        p += 0.000164 * sin(a3)
        p += 0.000126 * sin(a4)
        p += 0.000110 * sin(a5)
        p += 0.000062 * sin(a6)
        p += 0.000060 * sin(a7)
        p += 0.000056 * sin(a8)
        p += 0.000047 * sin(a9)
        p += 0.000042 * sin(a10)
        p += 0.000040 * sin(a11)
        p += 0.000037 * sin(a12)
        p += 0.000035 * sin(a13)
        p += 0.000023 * sin(a14)

        return jde + c + p
    }

    // MARK: 태양 황경 (Meeus 25장 저정밀)

    static func sunApparentLongitude(jde: Double) -> Double {
        let t = (jde - 2451545.0) / 36525.0
        let l0 = 280.46646 + 36000.76983 * t + 0.0003032 * t * t
        let m = radians(357.52911 + 35999.05029 * t - 0.0001537 * t * t)
        var center = (1.914602 - 0.004817 * t - 0.000014 * t * t) * sin(m)
        center += (0.019993 - 0.000101 * t) * sin(2 * m)
        center += 0.000289 * sin(3 * m)
        let trueLongitude = l0 + center
        let omega = radians(125.04 - 1934.136 * t)
        let apparent = trueLongitude - 0.00569 - 0.00478 * sin(omega)
        return normalizeDegrees(apparent)
    }

    /// 태양 황경이 longitude(도)가 되는 순간의 JDE. near 근처에서 찾는다.
    static func solarTermJDE(longitude: Double, near guess: Double) -> Double {
        var jde = guess
        for _ in 0..<20 {
            var diff = longitude - sunApparentLongitude(jde: jde)
            diff = normalizeDegrees(diff)
            if diff > 180 { diff -= 360 }
            jde += diff * 365.2422 / 360.0
            if abs(diff) < 0.000001 { break }
        }
        return jde
    }

    // MARK: 보조

    static func radians(_ degrees: Double) -> Double {
        normalizeDegrees(degrees) * Double.pi / 180.0
    }

    /// 0 ..< 360 범위로
    static func normalizeDegrees(_ degrees: Double) -> Double {
        var value = degrees.truncatingRemainder(dividingBy: 360.0)
        if value < 0 { value += 360.0 }
        return value
    }
}
