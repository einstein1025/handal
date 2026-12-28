import Foundation

/// 위젯의 "오늘 · 내일" 일정 목록. 앱 캘린더의 일정을 그대로 읽어 몇 줄만 고른다.
///
///     (오늘) 16:00  팀 회의
///     ─────────────────
///      내일 | 10:00  세미나
///           | 14:00  캡스톤 회의
///           | 18:30  저녁 약속
///
/// - 오늘 일정이 먼저 자리를 차지하고, 남은 줄에 다음 날 일정을 적는다. 끝난 일정은 뺀다.
/// - 시간이 있는 일정을 시작 순으로 먼저, 하루를 다 쓰는 일정은 뒤에 적는다.
/// - 내일이 비어 있으면 일정이 있는 가장 가까운 날을 적는다 ("31일").
struct AgendaList: Equatable {
    struct Row: Equatable, Identifiable {
        let id: String
        /// "16:00", 하루 종일이면 "종일", 어제부터 이어지면 끝나는 시각 "~02:00"
        let time: String
        let title: String
    }

    struct Section: Equatable, Identifiable {
        let day: DayKey
        /// "오늘", "내일", "31일"
        let label: String
        let rows: [Row]
        /// 자리가 모자라 적지 못한 일정 수
        let hiddenCount: Int

        var id: DayKey { day }
    }

    /// 오늘. 남은 일정이 없으면 rows 가 비어 있다.
    let today: Section
    /// 내일이나 그 뒤 가장 가까운 날. 자리가 없거나 일정이 없으면 nil
    let next: Section?

    var rowCount: Int { max(today.rows.count, 1) + (next?.rows.count ?? 0) }

    /// 다음 날 일정을 찾는 범위 (일). "5일"이라고만 적으므로 같은 숫자가 두 번 나오지 않게 네 주를 넘기지 않는다
    static let searchDays = 27

    /// - Parameter limit: 모두 몇 줄까지 적을지 (오늘 일정이 없다는 줄도 한 줄로 센다)
    init(events: [CalendarEvent], now: Date, limit: Int, calendar: Calendar = .app) {
        let todayKey = DayKey(date: now, calendar: calendar)
        let todays = EventExpander.occurrences(events: events, on: todayKey, calendar: calendar)
            .filter { $0.isAllDay || $0.end > now }
        let shownToday = min(todays.count, max(limit, 1))
        today = AgendaList.section(
            day: todayKey,
            label: "오늘",
            occurrences: todays,
            limit: shownToday,
            startsWithContinued: true,
            calendar: calendar
        )

        let room = limit - max(shownToday, 1)
        guard room > 0 else {
            next = nil
            return
        }
        let tomorrow = todayKey.adding(days: 1, calendar: calendar)
        let from = tomorrow.date(calendar: calendar)
        let to = todayKey.adding(days: AgendaList.searchDays + 1, calendar: calendar).date(calendar: calendar)
        // 내일에 걸친 일정이 있으면 내일, 없으면 그 뒤에 처음 시작하는 날
        let upcoming = EventExpander.occurrences(events: events, from: from, to: to, calendar: calendar)
        guard let first = upcoming.first else {
            next = nil
            return
        }
        let day = max(EventExpander.firstDay(of: first, calendar: calendar), tomorrow)
        next = AgendaList.section(
            day: day,
            label: day == tomorrow ? "내일" : "\(day.day)일",
            occurrences: EventExpander.occurrences(events: events, on: day, calendar: calendar),
            limit: room,
            startsWithContinued: false,
            calendar: calendar
        )
    }

    /// - Parameter startsWithContinued: 전날부터 이어지는 일정을 먼저 적을지. 오늘은 지금 하고 있는 일이라 먼저 적고,
    ///   다음 날은 오늘 칸에 이미 있으므로 그날 새로 시작하는 일정 뒤에 적는다.
    private static func section(
        day: DayKey,
        label: String,
        occurrences: [EventOccurrence],
        limit: Int,
        startsWithContinued: Bool,
        calendar: Calendar
    ) -> Section {
        let items = occurrences.map { Item(occurrence: $0, day: day, calendar: calendar) }
        let timed = items.filter { !$0.isWholeDay }.sorted { $0.occurrence.start < $1.occurrence.start }
        var ordered = timed
        if !startsWithContinued {
            ordered = timed.filter { !$0.isContinued } + timed.filter(\.isContinued)
        }
        ordered += items.filter(\.isWholeDay)
        let rows = ordered.prefix(limit).map { item in
            Row(id: item.occurrence.id, time: time(item, calendar: calendar), title: title(item.occurrence))
        }
        return Section(day: day, label: label, rows: rows, hiddenCount: ordered.count - rows.count)
    }

    /// 그날에서 본 일정 하나
    private struct Item {
        let occurrence: EventOccurrence
        /// 전날부터 이어지는지
        let isContinued: Bool
        /// 그날을 다 쓰는지 (하루 종일이거나, 전날부터 다음 날까지 이어진다)
        let isWholeDay: Bool

        init(occurrence: EventOccurrence, day: DayKey, calendar: Calendar) {
            self.occurrence = occurrence
            let dayEnd = day.adding(days: 1, calendar: calendar).date(calendar: calendar)
            isContinued = EventExpander.firstDay(of: occurrence, calendar: calendar) < day
            isWholeDay = occurrence.isAllDay || (isContinued && occurrence.end >= dayEnd)
        }
    }

    private static func title(_ occurrence: EventOccurrence) -> String {
        let trimmed = occurrence.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "제목 없는 일정" : trimmed
    }

    private static func time(_ item: Item, calendar: Calendar) -> String {
        if item.isWholeDay { return "종일" }
        // 전날부터 이어지는 일정은 끝나는 시각을 적는다
        return item.isContinued
            ? "~" + clock(item.occurrence.end, calendar: calendar)
            : clock(item.occurrence.start, calendar: calendar)
    }

    /// "16:00"
    private static func clock(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }
}
