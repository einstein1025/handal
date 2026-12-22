import Foundation

/// 반복 일정을 실제 회차(EventOccurrence)로 펼친다.
///
/// - 반복: 매일, 매주, 2주마다, 매월(그 날이 없는 달은 건너뜀 — iOS 캘린더와 같음),
///   매년(2월 29일은 윤년에만).
/// - `repeatEnd` 는 마지막 날(포함), `excludedDays` 는 빠진 회차의 시작일.
/// - 하루 종일 일정: start = 첫날 0시, end = 마지막 날 0시 (포함).
///   시간 일정: end 미포함 (정확히 0시에 끝나면 그날은 포함하지 않음).
/// - 요청한 범위와 겹치는 회차만 만든다. 매일·매주 반복은 첫 후보 회차를 계산으로 바로 찾는다.
enum EventExpander {
    /// 일정 하나에서 만드는 회차 수 상한 (안전장치)
    static let maxIterations = 5000

    // MARK: - 범위 펼치기

    /// [from, to) 와 겹치는 일정 하나의 회차들 (시작 순)
    static func occurrences(of event: CalendarEvent, from: Date, to: Date, calendar: Calendar = .app) -> [EventOccurrence] {
        guard from < to else { return [] }
        let span = spanDays(of: event, calendar: calendar)

        guard event.isRepeating else {
            let occurrence = makeOccurrence(of: event, start: event.start, span: span, calendar: calendar)
            return overlaps(occurrence, from: from, to: to, calendar: calendar) ? [occurrence] : []
        }

        let baseDay = DayKey(date: event.start, calendar: calendar)
        let fromDay = DayKey(date: from, calendar: calendar)
        let repeatEndDay: DayKey? = event.repeatEnd.map { DayKey(date: $0, calendar: calendar) }
        let time = calendar.dateComponents([.hour, .minute, .second], from: event.start)

        // 범위 직전부터 시작할 회차 번호 (그 앞 회차는 범위에 닿지 않는다)
        let firstIndex: Int
        switch event.repeatRule {
        case .none:
            firstIndex = 0
        case .daily, .weekly, .biweekly:
            let step = stepDays(of: event.repeatRule)
            let distance = baseDay.days(to: fromDay, calendar: calendar) - span
            firstIndex = max(0, floorDivide(distance, step) - 1)
        case .monthly:
            let distance = baseDay.monthKey.months(to: fromDay.monthKey) - span / 28
            firstIndex = max(0, distance - 2)
        case .yearly:
            let distance = fromDay.year - baseDay.year - span / 365
            firstIndex = max(0, distance - 1)
        }

        var result: [EventOccurrence] = []
        var index = firstIndex
        var iterations = 0
        while iterations < maxIterations {
            iterations += 1
            let candidate = candidateStart(
                of: event,
                index: index,
                baseDay: baseDay,
                time: time,
                calendar: calendar
            )
            index += 1

            // 이 회차가 들어갈 수 있는 가장 이른 시각이 범위 끝을 넘으면 끝
            if candidate.periodStart >= to { break }
            guard let start = candidate.start else { continue }

            let startDay = DayKey(date: start, calendar: calendar)
            if let endDay = repeatEndDay, startDay > endDay { break }
            if event.excludedDays.contains(startDay) { continue }

            let occurrence = makeOccurrence(of: event, start: start, span: span, calendar: calendar)
            if overlaps(occurrence, from: from, to: to, calendar: calendar) {
                result.append(occurrence)
            }
        }
        return result
    }

    /// [from, to) 와 겹치는 모든 일정의 회차 (시작 순)
    static func occurrences(events: [CalendarEvent], from: Date, to: Date, calendar: Calendar = .app) -> [EventOccurrence] {
        var result: [EventOccurrence] = []
        for event in events {
            result.append(contentsOf: occurrences(of: event, from: from, to: to, calendar: calendar))
        }
        result.sort { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            return isInDayOrder(lhs, rhs, calendar: calendar)
        }
        return result
    }

    /// 그 달의 날짜별 회차. 여러 날에 걸친 회차는 걸친 모든 날에 들어간다.
    /// 날짜 안 정렬: 여러 날 일정(먼저 시작, 더 긴 것 먼저) → 하루 종일 → 시간 일정(시작 순) → 제목.
    static func occurrencesByDay(events: [CalendarEvent], in month: MonthKey, calendar: Calendar = .app) -> [DayKey: [EventOccurrence]] {
        let from = month.firstDay(calendar: calendar)
        let to = month.endDate(calendar: calendar)
        let monthFirst = DayKey(year: month.year, month: month.month, day: 1)
        let monthLast = DayKey(year: month.year, month: month.month, day: month.numberOfDays(calendar: calendar))

        var result: [DayKey: [EventOccurrence]] = [:]
        for occurrence in occurrences(events: events, from: from, to: to, calendar: calendar) {
            let first = max(firstDay(of: occurrence, calendar: calendar), monthFirst)
            let last = min(lastDay(of: occurrence, calendar: calendar), monthLast)
            guard first <= last else { continue }
            for dayNumber in first.day...last.day {
                let key = DayKey(year: month.year, month: month.month, day: dayNumber)
                result[key, default: []].append(occurrence)
            }
        }
        return result.mapValues { list in
            list.sorted { isInDayOrder($0, $1, calendar: calendar) }
        }
    }

    /// 그 날에 걸친 회차 (날짜 안 정렬 순서)
    static func occurrences(events: [CalendarEvent], on day: DayKey, calendar: Calendar = .app) -> [EventOccurrence] {
        let from = day.date(calendar: calendar)
        let to = day.adding(days: 1, calendar: calendar).date(calendar: calendar)
        return occurrences(events: events, from: from, to: to, calendar: calendar)
            .sorted { isInDayOrder($0, $1, calendar: calendar) }
    }

    /// 다가오는 회차: 아직 끝나지 않았고 withinDays 일 안에 시작하는 회차를 시작 순으로 limit 개까지.
    /// 오늘 일정도 들어간다: 하루 종일 일정은 그날 내내, 시간 일정은 끝날 때까지,
    /// 전에 시작해 오늘까지 이어지는 여러 날 일정도 끝나기 전까지 남는다.
    static func upcoming(
        events: [CalendarEvent],
        after date: Date,
        limit: Int,
        withinDays: Int = 30,
        calendar: Calendar = .app
    ) -> [EventOccurrence] {
        guard limit > 0, withinDays > 0 else { return [] }
        let todayKey = DayKey(date: date, calendar: calendar)
        let horizon = todayKey.adding(days: withinDays, calendar: calendar).date(calendar: calendar)
        guard date < horizon else { return [] }
        let list = occurrences(events: events, from: date, to: horizon, calendar: calendar)
        return Array(list.prefix(limit))
    }

    /// "다음 일정" 하나. 오늘 일정이 먼저다:
    /// 오늘 아직 끝나지 않은 시간 일정(진행 중 포함, 시작 순) → 오늘에 걸친 하루 종일 일정
    /// → 내일부터 withinDays 일 안에 시작하는 일정.
    static func next(
        events: [CalendarEvent],
        after date: Date,
        withinDays: Int = 30,
        calendar: Calendar = .app
    ) -> EventOccurrence? {
        nextList(events: events, after: date, limit: 1, withinDays: withinDays, calendar: calendar).first
    }

    /// `next` 와 같은 순서로 limit 개까지 (첫 번째가 `next`, 두 번째가 그다음 일정)
    static func nextList(
        events: [CalendarEvent],
        after date: Date,
        limit: Int,
        withinDays: Int = 30,
        calendar: Calendar = .app
    ) -> [EventOccurrence] {
        guard limit > 0 else { return [] }
        let todayKey = DayKey(date: date, calendar: calendar)
        let tomorrow = todayKey.adding(days: 1, calendar: calendar).date(calendar: calendar)
        let todays = occurrences(events: events, from: date, to: tomorrow, calendar: calendar)
        var result = todays.filter { !$0.isAllDay } + todays.filter { $0.isAllDay }
        let horizon = todayKey.adding(days: withinDays, calendar: calendar).date(calendar: calendar)
        if result.count < limit && tomorrow < horizon {
            // 오늘부터 이어지는 일정은 위에서 이미 넣었으므로 내일부터 시작하는 것만 더한다.
            result += occurrences(events: events, from: tomorrow, to: horizon, calendar: calendar)
                .filter { $0.start >= tomorrow }
        }
        return Array(result.prefix(limit))
    }

    /// 일정 자체(첫 회차)를 회차 형태로. 반복·제외 여부와 상관없이 항상 만든다.
    static func baseOccurrence(of event: CalendarEvent, calendar: Calendar = .app) -> EventOccurrence {
        makeOccurrence(of: event, start: event.start, span: spanDays(of: event, calendar: calendar), calendar: calendar)
    }

    /// 특정 시작 시각의 회차 (편집 화면에서 선택한 회차 찾기). 없으면 nil.
    static func occurrence(of event: CalendarEvent, startingAt start: Date, calendar: Calendar = .app) -> EventOccurrence? {
        let day = DayKey(date: start, calendar: calendar)
        let from = day.date(calendar: calendar)
        let to = day.adding(days: 1, calendar: calendar).date(calendar: calendar)
        return occurrences(of: event, from: from, to: to, calendar: calendar).first { abs($0.start.timeIntervalSince(start)) < 1 }
    }

    // MARK: - 날짜 도우미 (calendar 를 명시적으로 쓴다)

    /// 회차의 첫날
    static func firstDay(of occurrence: EventOccurrence, calendar: Calendar = .app) -> DayKey {
        DayKey(date: occurrence.start, calendar: calendar)
    }

    /// 회차의 마지막 날 (포함)
    static func lastDay(of occurrence: EventOccurrence, calendar: Calendar = .app) -> DayKey {
        lastDay(start: occurrence.start, end: occurrence.end, isAllDay: occurrence.isAllDay, calendar: calendar)
    }

    /// 여러 날에 걸친 회차인지
    static func isMultiDay(_ occurrence: EventOccurrence, calendar: Calendar = .app) -> Bool {
        firstDay(of: occurrence, calendar: calendar) != lastDay(of: occurrence, calendar: calendar)
    }

    /// 하루 안 정렬 순서: 여러 날 일정(먼저 시작, 더 긴 것 먼저) → 하루 종일 → 시간 일정(시작 순) → 제목
    static func isInDayOrder(_ lhs: EventOccurrence, _ rhs: EventOccurrence, calendar: Calendar = .app) -> Bool {
        let lhsMulti = isMultiDay(lhs, calendar: calendar)
        let rhsMulti = isMultiDay(rhs, calendar: calendar)
        if lhsMulti != rhsMulti { return lhsMulti }

        if lhsMulti {
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            let lhsLast = lastDay(of: lhs, calendar: calendar)
            let rhsLast = lastDay(of: rhs, calendar: calendar)
            if lhsLast != rhsLast { return lhsLast > rhsLast }
        } else {
            if lhs.isAllDay != rhs.isAllDay { return lhs.isAllDay }
            if !lhs.isAllDay && lhs.start != rhs.start { return lhs.start < rhs.start }
        }

        let titleOrder = lhs.title.localizedStandardCompare(rhs.title)
        if titleOrder != .orderedSame { return titleOrder == .orderedAscending }
        return lhs.id < rhs.id
    }

    // MARK: - Private

    /// 후보 회차. periodStart 는 그 회차가 들어갈 수 있는 가장 이른 시각(범위 끝 판단용),
    /// start 가 nil 이면 그 회차는 없다 (예: 31일이 없는 달).
    private struct Candidate {
        var start: Date?
        var periodStart: Date
    }

    private static func candidateStart(
        of event: CalendarEvent,
        index: Int,
        baseDay: DayKey,
        time: DateComponents,
        calendar: Calendar
    ) -> Candidate {
        switch event.repeatRule {
        case .none:
            return Candidate(start: index == 0 ? event.start : nil, periodStart: index == 0 ? event.start : Date.distantFuture)
        case .daily, .weekly, .biweekly:
            let offset = index * stepDays(of: event.repeatRule)
            let start = calendar.date(byAdding: .day, value: offset, to: event.start)
                ?? event.start.addingTimeInterval(Double(offset) * 86_400)
            return Candidate(start: start, periodStart: start)
        case .monthly:
            let month = baseDay.monthKey.adding(months: index)
            let periodStart = month.firstDay(calendar: calendar)
            guard baseDay.day <= month.numberOfDays(calendar: calendar) else {
                return Candidate(start: nil, periodStart: periodStart)
            }
            let start = makeDate(year: month.year, month: month.month, day: baseDay.day, time: time, calendar: calendar)
            return Candidate(start: start, periodStart: start ?? periodStart)
        case .yearly:
            let targetMonth = MonthKey(year: baseDay.year + index, month: baseDay.month)
            let periodStart = targetMonth.firstDay(calendar: calendar)
            guard baseDay.day <= targetMonth.numberOfDays(calendar: calendar) else {
                // 2월 29일 일정은 윤년에만
                return Candidate(start: nil, periodStart: periodStart)
            }
            let start = makeDate(year: targetMonth.year, month: targetMonth.month, day: baseDay.day, time: time, calendar: calendar)
            return Candidate(start: start, periodStart: start ?? periodStart)
        }
    }

    private static func makeDate(year: Int, month: Int, day: Int, time: DateComponents, calendar: Calendar) -> Date? {
        let components = DateComponents(
            year: year,
            month: month,
            day: day,
            hour: time.hour ?? 0,
            minute: time.minute ?? 0,
            second: time.second ?? 0
        )
        return calendar.date(from: components)
    }

    private static func stepDays(of rule: EventRepeat) -> Int {
        switch rule {
        case .daily: return 1
        case .weekly: return 7
        case .biweekly: return 14
        case .none, .monthly, .yearly: return 1
        }
    }

    /// 음수에서도 내림하는 정수 나눗셈
    private static func floorDivide(_ value: Int, _ divisor: Int) -> Int {
        guard divisor > 0 else { return value }
        let quotient = value / divisor
        if value % divisor != 0 && value < 0 {
            return quotient - 1
        }
        return quotient
    }

    /// 일정이 걸친 날 수 - 1 (하루짜리면 0)
    private static func spanDays(of event: CalendarEvent, calendar: Calendar) -> Int {
        let first = DayKey(date: event.start, calendar: calendar)
        let last = lastDay(start: event.start, end: event.end, isAllDay: event.isAllDay, calendar: calendar)
        return max(0, first.days(to: last, calendar: calendar))
    }

    private static func lastDay(start: Date, end: Date, isAllDay: Bool, calendar: Calendar) -> DayKey {
        if isAllDay {
            return DayKey(date: max(start, end), calendar: calendar)
        }
        return DayKey(date: max(start, end.addingTimeInterval(-1)), calendar: calendar)
    }

    private static func makeOccurrence(of event: CalendarEvent, start: Date, span: Int, calendar: Calendar) -> EventOccurrence {
        let end: Date
        if event.isAllDay {
            // 하루 종일: end = 마지막 날 0시
            end = calendar.date(byAdding: .day, value: span, to: start) ?? start.addingTimeInterval(Double(span) * 86_400)
        } else {
            end = start.addingTimeInterval(event.duration)
        }
        return EventOccurrence(
            eventID: event.id,
            title: event.title,
            start: start,
            end: end,
            isAllDay: event.isAllDay,
            color: event.color,
            location: event.location,
            isRepeating: event.isRepeating
        )
    }

    /// 회차가 [from, to) 와 겹치는지. 하루 종일은 마지막 날 끝까지, 길이 0인 시간 일정은 시작 순간만 차지한다.
    private static func overlaps(_ occurrence: EventOccurrence, from: Date, to: Date, calendar: Calendar) -> Bool {
        let effectiveEnd: Date
        if occurrence.isAllDay {
            let last = lastDay(start: occurrence.start, end: occurrence.end, isAllDay: true, calendar: calendar)
            effectiveEnd = last.adding(days: 1, calendar: calendar).date(calendar: calendar)
        } else if occurrence.end > occurrence.start {
            effectiveEnd = occurrence.end
        } else {
            effectiveEnd = occurrence.start.addingTimeInterval(1)
        }
        return occurrence.start < to && effectiveEnd > from
    }
}
