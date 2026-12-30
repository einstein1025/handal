import Foundation

/// 일정 한 회차에 연결한 지출의 합계
struct EventSpending: Hashable, Sendable {
    /// 카테고리별 몫
    struct Slice: Identifiable, Hashable, Sendable {
        /// nil = 카테고리 없음
        var categoryID: UUID?
        var amount: Won
        /// 0...1
        var share: Double

        var id: String { categoryID?.uuidString ?? "none" }
    }

    /// 최신순
    var records: [TransactionRecord]
    var total: Won
    /// 큰 순
    var slices: [Slice]

    var isEmpty: Bool { records.isEmpty }
    var count: Int { records.count }

    /// 연결한 지출이 하나뿐이고 그 줄이 같은 금액으로 바로 아래 목록에 보이는지.
    /// 그러면 같은 금액이 두 번 나오므로 일정 쪽에는 금액을 적지 않는다 (사용자 요청 2026-12-30).
    /// 다른 날에 쓴 것이나 할부(목록에는 한 달 몫)는 금액이 겹치지 않으니 그대로 적는다.
    func repeatsOnlyAmount(in entries: [LedgerEntry]) -> Bool {
        guard records.count == 1, let record = records.first else { return false }
        return entries.contains { $0.transactionID == record.id && $0.amount == record.amount }
    }

    static let empty = EventSpending(records: [], total: 0, slices: [])

    /// 할부로 산 것은 한 달 몫이 아니라 산 값 전체를 센다 (그 일정에 쓴 돈이므로)
    init(records: [TransactionRecord]) {
        let ordered = records.sorted { lhs, rhs in
            lhs.date != rhs.date ? lhs.date > rhs.date : lhs.id.uuidString < rhs.id.uuidString
        }
        let sum = ordered.reduce(0) { $0 + $1.amount }
        var amounts: [UUID?: Won] = [:]
        for record in ordered {
            amounts[record.categoryID, default: 0] += record.amount
        }
        self.records = ordered
        total = sum
        slices = amounts
            .map { Slice(categoryID: $0.key, amount: $0.value, share: sum > 0 ? Double($0.value) / Double(sum) : 0) }
            .sorted { $0.amount != $1.amount ? $0.amount > $1.amount : $0.id < $1.id }
    }

    private init(records: [TransactionRecord], total: Won, slices: [Slice]) {
        self.records = records
        self.total = total
        self.slices = slices
    }
}

/// 지출과 일정의 연결. 거래마다 `eventLink` 하나만 가지므로 같은 지출이 두 번 더해지지 않는다.
enum EventLinks {
    /// 이 회차를 가리키는 연결
    static func link(to occurrence: EventOccurrence, calendar: Calendar = .app) -> EventLink {
        EventLink(
            eventID: occurrence.eventID,
            day: occurrence.isRepeating ? EventExpander.firstDay(of: occurrence, calendar: calendar) : nil
        )
    }

    /// 연결이 이 회차의 것인지. 반복 일정은 회차의 시작일까지 같아야 한다.
    static func matches(_ link: EventLink?, _ occurrence: EventOccurrence, calendar: Calendar = .app) -> Bool {
        guard let link, link.eventID == occurrence.eventID else { return false }
        guard occurrence.isRepeating else { return true }
        return link.day == EventExpander.firstDay(of: occurrence, calendar: calendar)
    }

    /// 연결할 수 있는 지출 (최신순). 수입은 연결하지 않는다.
    static func candidates(in transactions: [TransactionRecord]) -> [TransactionRecord] {
        transactions
            .filter { $0.kind == .expense && $0.amount > 0 }
            .sorted { lhs, rhs in
                lhs.date != rhs.date ? lhs.date > rhs.date : lhs.id.uuidString < rhs.id.uuidString
            }
    }

    // MARK: - 일정이 바뀔 때 따라가기

    /// 일정을 고쳤을 때 연결도 맞춘다: 며칠 옮겼으면 회차도 그만큼, 반복이 생기거나 없어지면 회차 표시도 바꾼다.
    /// - Parameter movedDays: 회차가 며칠 옮겨졌는지. nil 이면 일정의 첫날이 옮겨진 만큼
    static func follow(
        from original: CalendarEvent,
        to updated: CalendarEvent,
        movedDays: Int? = nil,
        in transactions: inout [TransactionRecord],
        calendar: Calendar = .app
    ) {
        let originalDay = DayKey(date: original.start, calendar: calendar)
        let shift = movedDays ?? originalDay.days(to: DayKey(date: updated.start, calendar: calendar), calendar: calendar)
        for index in transactions.indices {
            guard var link = transactions[index].eventLink, link.eventID == original.id else { continue }
            if updated.isRepeating {
                let moved = (link.day ?? originalDay).adding(days: shift, calendar: calendar)
                link.day = existingDay(near: moved, of: updated, calendar: calendar)
            } else {
                link.day = nil
            }
            transactions[index].eventLink = link
        }
    }

    /// 반복 일정의 한 회차(`days` 에 드는 회차들)가 새 일정으로 떨어져 나갔을 때 그 연결을 새 일정으로 옮긴다.
    /// - Parameter shift: 새 일정이 원래 회차보다 며칠 뒤로 옮겨졌는지
    static func move(
        from eventID: UUID,
        days: (DayKey) -> Bool,
        to newEvent: CalendarEvent,
        shift: Int,
        in transactions: inout [TransactionRecord],
        calendar: Calendar = .app
    ) {
        for index in transactions.indices {
            guard let link = transactions[index].eventLink, link.eventID == eventID,
                  let day = link.day, days(day) else { continue }
            let moved = day.adding(days: shift, calendar: calendar)
            transactions[index].eventLink = EventLink(
                eventID: newEvent.id,
                day: newEvent.isRepeating ? existingDay(near: moved, of: newEvent, calendar: calendar) : nil
            )
        }
    }

    /// 지운 일정(회차)의 연결을 푼다. 지출은 그대로 두고, 되돌릴 때 쓰도록 푼 연결을 돌려준다.
    /// - Parameter days: 반복 일정에서 지운 회차인지. nil 이면 일정 전체
    static func clear(
        eventID: UUID,
        days: ((DayKey) -> Bool)? = nil,
        in transactions: inout [TransactionRecord]
    ) -> [UUID: EventLink] {
        var removed: [UUID: EventLink] = [:]
        for index in transactions.indices {
            guard let link = transactions[index].eventLink, link.eventID == eventID else { continue }
            if let days, let day = link.day, !days(day) { continue }
            removed[transactions[index].id] = link
            transactions[index].eventLink = nil
        }
        return removed
    }

    /// `day` 에 시작하는 회차가 없으면 바로 앞 회차, 앞에도 없으면 첫 회차의 날
    private static func existingDay(near day: DayKey, of event: CalendarEvent, calendar: Calendar) -> DayKey {
        let first = DayKey(date: event.start, calendar: calendar)
        guard day > first else { return first }
        let occurrences = EventExpander.occurrences(
            of: event,
            from: first.date(calendar: calendar),
            to: day.adding(days: 1, calendar: calendar).date(calendar: calendar),
            calendar: calendar
        )
        let days = occurrences.map { EventExpander.firstDay(of: $0, calendar: calendar) }
        return days.last { $0 <= day } ?? first
    }
}
