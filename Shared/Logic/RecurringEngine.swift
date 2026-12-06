import Foundation

/// 어떤 달에 고정 지출·수입 하나가 어떤 상태인지 (가계부 "고정 지출·수입" 카드, 설정 화면용)
struct RecurringMonthItem: Identifiable, Hashable, Sendable {
    enum Status: String, Hashable, Sendable {
        /// 내역으로 기록됨
        case recorded
        /// 날짜는 지났지만 아직 저장 전 (실제 지출/수입으로 계산된다. 앱이 곧 기록한다)
        case due
        /// 아직 날짜가 안 됨 (예정). 날짜를 미리 적어 둔 기록이 있어도 그날까지는 예정이다.
        case upcoming
        /// 사용자가 이 달만 건너뜀
        case skipped
        /// 반복이 일시 중지됨
        case paused

        var title: String {
            switch self {
            case .recorded: return "기록됨"
            case .due: return "기록됨"
            case .upcoming: return "예정"
            case .skipped: return "건너뜀"
            case .paused: return "일시정지"
            }
        }
    }

    var ruleID: UUID
    var kind: TransactionKind
    var title: String
    var month: MonthKey
    /// 기록된 내역이 있으면 그 날짜, 없으면 이 달의 예정일
    var day: DayKey
    var amount: Won
    var categoryID: UUID?
    var paymentMethodID: UUID?
    var status: Status
    /// 기록된 내역 ID (recorded, 또는 앞날로 미리 기록된 upcoming 일 때)
    var transactionID: UUID?

    /// LedgerEntry 와 같은 형식의 ID: "r-<규칙uuid>-<yyyy-MM>"
    var id: String { "r-\(ruleID.uuidString)-\(month.description)" }

    /// 이번 달 합계에 반영됐는지 (기록됨 또는 날짜가 지남)
    var isApplied: Bool { status == .recorded || status == .due }
}

/// (규칙, 달) 쌍. 같은 달에 같은 규칙으로 두 번 기록하지 않기 위한 키.
private struct RecurrenceKey: Hashable {
    let ruleID: UUID
    let month: MonthKey
}

/// 반복 내역(고정지출·고정수입) 계산.
enum RecurringEngine {
    /// 시작 월이 아주 오래전이어도 이보다 많은 달은 소급 기록하지 않는다 (안전 상한).
    static let maxBackfillMonths = 240
    /// 자동 기록되는 내역의 시각 (오전 9시)
    static let recordHour = 9

    /// 그 달의 예정일. 31일처럼 그 달에 없는 날이면 말일.
    static func dueDay(for rule: RecurringRule, in month: MonthKey, calendar: Calendar = .app) -> DayKey {
        month.day(rule.dayOfMonth, calendar: calendar)
    }

    /// 그 달의 예정 시각 (예정일 오전 9시)
    static func dueDate(for rule: RecurringRule, in month: MonthKey, calendar: Calendar = .app) -> Date {
        CalendarMath.date(on: dueDay(for: rule, in: month, calendar: calendar), hour: recordHour, calendar: calendar)
    }

    /// 시작 월 ~ 종료 월 안에 있는지 (일시 중지·건너뜀은 보지 않는다)
    static func isInRange(_ rule: RecurringRule, month: MonthKey) -> Bool {
        guard rule.startMonth <= month else { return false }
        if let end = rule.endMonth, month > end { return false }
        return true
    }

    /// 그 달에 반영해야 하는지: 사용 중 + 기간 안 + 건너뛰지 않음
    static func isScheduled(_ rule: RecurringRule, in month: MonthKey) -> Bool {
        rule.isActive && isInRange(rule, month: month) && !rule.skippedMonths.contains(month)
    }

    /// 규칙으로 그 달의 내역을 만든다. 날짜는 예정일 오전 9시.
    static func makeTransaction(for rule: RecurringRule, month: MonthKey, now: Date = Date(), calendar: Calendar = .app) -> TransactionRecord {
        TransactionRecord(
            kind: rule.kind,
            amount: rule.amount,
            title: rule.title,
            date: dueDate(for: rule, in: month, calendar: calendar),
            categoryID: rule.categoryID,
            paymentMethodID: rule.paymentMethodID,
            recurringRuleID: rule.id,
            recurringMonth: month,
            note: rule.note,
            createdAt: now,
            updatedAt: now
        )
    }

    /// 저장해야 하는데 아직 없는 반복 내역.
    /// 각 규칙의 시작 월부터 이번 달까지, 반영 대상이고 예정일이 오늘 이전(오늘 포함)인데
    /// (recurringRuleID, recurringMonth) 가 같은 내역이 없는 달마다 하나씩 만든다.
    /// 여러 번 불러도 결과가 같다 (이미 있는 달은 다시 만들지 않는다).
    static func missingTransactions(
        rules: [RecurringRule],
        existing: [TransactionRecord],
        today: Date = Date(),
        calendar: Calendar = .app
    ) -> [TransactionRecord] {
        let todayKey = DayKey(date: today, calendar: calendar)
        let currentMonth = todayKey.monthKey
        let earliest = currentMonth.adding(months: -maxBackfillMonths)
        var recorded = recordedKeys(in: existing)
        var result: [TransactionRecord] = []

        for rule in rules where rule.isActive {
            var first = rule.startMonth
            if first < earliest { first = earliest }
            var last = currentMonth
            if let end = rule.endMonth, end < last { last = end }
            guard first <= last else { continue }

            for month in MonthKey.range(from: first, through: last) {
                guard isScheduled(rule, in: month) else { continue }
                guard dueDay(for: rule, in: month, calendar: calendar) <= todayKey else { continue }
                let key = RecurrenceKey(ruleID: rule.id, month: month)
                guard !recorded.contains(key) else { continue }
                recorded.insert(key)
                result.append(makeTransaction(for: rule, month: month, now: today, calendar: calendar))
            }
        }
        return result
    }

    /// 아직 저장되지 않은 반복 내역을 그 달의 가계부 줄로 만든다.
    /// - 예정일이 오늘 이전(오늘 포함): 실제 지출/수입으로 계산 (isPending = false)
    /// - 예정일이 오늘 이후: 예정 (isPending = true)
    /// 다음 달 이후는 모든 반영 대상 규칙이 예정으로 나온다.
    static func virtualEntries(
        rules: [RecurringRule],
        existing: [TransactionRecord],
        month: MonthKey,
        today: Date = Date(),
        calendar: Calendar = .app
    ) -> [LedgerEntry] {
        let todayKey = DayKey(date: today, calendar: calendar)
        let recorded = recordedKeys(in: existing, month: month)
        var entries: [LedgerEntry] = []
        for rule in rules where isScheduled(rule, in: month) {
            guard !recorded.contains(RecurrenceKey(ruleID: rule.id, month: month)) else { continue }
            let day = dueDay(for: rule, in: month, calendar: calendar)
            let date = dueDate(for: rule, in: month, calendar: calendar)
            entries.append(LedgerEntry(
                id: "r-\(rule.id.uuidString)-\(month.description)",
                origin: .recurring,
                kind: rule.kind,
                amount: rule.amount,
                title: rule.title,
                date: date,
                day: day,
                categoryID: rule.categoryID,
                paymentMethodID: rule.paymentMethodID,
                note: rule.note,
                transactionID: nil,
                recurringRuleID: rule.id,
                installmentRound: nil,
                installmentTotal: nil,
                isPending: day > todayKey,
                isVirtual: true
            ))
        }
        return entries
    }

    /// 그 달의 반복 내역 상태 목록 (예정일 순).
    /// 기간 안에 있는 규칙과, 기간 밖이어도 그 달에 기록된 내역이 있는 규칙을 모두 보여준다.
    static func monthItems(
        rules: [RecurringRule],
        transactions: [TransactionRecord],
        month: MonthKey,
        today: Date = Date(),
        calendar: Calendar = .app
    ) -> [RecurringMonthItem] {
        let todayKey = DayKey(date: today, calendar: calendar)
        var recordedByRule: [UUID: TransactionRecord] = [:]
        for tx in transactions {
            guard let ruleID = tx.recurringRuleID, let recordedMonth = tx.recurringMonth, recordedMonth == month else { continue }
            recordedByRule[ruleID] = tx
        }

        var items: [RecurringMonthItem] = []
        for rule in rules {
            if let tx = recordedByRule[rule.id] {
                let recordDay = DayKey(date: tx.date, calendar: calendar)
                items.append(RecurringMonthItem(
                    ruleID: rule.id,
                    kind: tx.kind,
                    title: tx.title.isEmpty ? rule.title : tx.title,
                    month: month,
                    day: recordDay,
                    amount: tx.amount,
                    categoryID: tx.categoryID,
                    paymentMethodID: tx.paymentMethodID,
                    // 앞날로 적어 둔 기록은 가계부에서도 그날까지 '예정'이라 같은 상태로 보여 준다
                    status: recordDay > todayKey ? .upcoming : .recorded,
                    transactionID: tx.id
                ))
                continue
            }
            guard isInRange(rule, month: month) else { continue }
            let day = dueDay(for: rule, in: month, calendar: calendar)
            let status: RecurringMonthItem.Status
            if rule.skippedMonths.contains(month) {
                status = .skipped
            } else if !rule.isActive {
                status = .paused
            } else if day <= todayKey {
                status = .due
            } else {
                status = .upcoming
            }
            items.append(RecurringMonthItem(
                ruleID: rule.id,
                kind: rule.kind,
                title: rule.title,
                month: month,
                day: day,
                amount: rule.amount,
                categoryID: rule.categoryID,
                paymentMethodID: rule.paymentMethodID,
                status: status,
                transactionID: nil
            ))
        }
        items.sort { lhs, rhs in
            if lhs.day != rhs.day { return lhs.day < rhs.day }
            if lhs.title != rhs.title { return lhs.title < rhs.title }
            return lhs.ruleID.uuidString < rhs.ruleID.uuidString
        }
        return items
    }

    // MARK: - 규칙 날짜를 따라가는 기록

    /// 만든 뒤 손으로 고친 적이 없는 내역인지 (만든 시각과 고친 시각이 몇 초 안쪽)
    static func isUntouched(_ record: TransactionRecord) -> Bool {
        abs(record.updatedAt.timeIntervalSince(record.createdAt)) < 5
    }

    /// 규칙의 날짜(매달 N일)를 바꾸면 함께 옮겨야 하는 기록인지.
    /// 날짜를 손으로 옮기지 않은 기록이다: 만든 뒤 한 번도 고치지 않았거나,
    /// 바꾸기 전 규칙(previous)의 예정일에 그대로 있는 기록 (금액·메모만 고친 경우).
    static func followsRuleDay(_ record: TransactionRecord, previous: RecurringRule?, calendar: Calendar = .app) -> Bool {
        if isUntouched(record) { return true }
        guard let previous, let month = record.recurringMonth else { return false }
        return DayKey(date: record.date, calendar: calendar) == dueDay(for: previous, in: month, calendar: calendar)
    }

    /// 이번 달과 그 뒤의 고정 지출·수입 기록을 지금 규칙의 예정일로 옮긴다.
    /// 예: 12월 7일에 "매달 7일"을 "매달 10일"로 바꾸면 이미 들어간 12월 7일 기록이 12월 10일로 옮겨져
    /// 그날까지 '예정'으로 보인다 (두 화면의 날짜가 어긋나지 않게).
    /// 지난 달 기록, 날짜를 손으로 옮긴 기록, 일시 중지·건너뛴 달은 그대로 둔다. 시각은 그대로 둔다.
    /// - Parameters:
    ///   - rules: 지금 규칙들
    ///   - previous: 방금 바꾼 규칙의 바꾸기 전 모습 (규칙 ID → 규칙). 그 예정일에 있던 기록도 옮긴다
    /// - Returns: 옮긴 기록이 있으면 true
    @discardableResult
    static func alignRecords(
        _ transactions: inout [TransactionRecord],
        with rules: [RecurringRule],
        previous: [UUID: RecurringRule] = [:],
        today: Date = Date(),
        calendar: Calendar = .app
    ) -> Bool {
        let currentMonth = DayKey(date: today, calendar: calendar).monthKey
        var ruleByID: [UUID: RecurringRule] = [:]
        for rule in rules {
            ruleByID[rule.id] = rule
        }
        var changed = false
        for index in transactions.indices {
            let record = transactions[index]
            guard let ruleID = record.recurringRuleID,
                  let month = record.recurringMonth,
                  month >= currentMonth,
                  let rule = ruleByID[ruleID],
                  isScheduled(rule, in: month) else { continue }
            let target = dueDay(for: rule, in: month, calendar: calendar)
            guard DayKey(date: record.date, calendar: calendar) != target,
                  followsRuleDay(record, previous: previous[ruleID], calendar: calendar) else { continue }
            transactions[index].date = CalendarMath.combine(day: target, timeOf: record.date, calendar: calendar)
            changed = true
        }
        return changed
    }

    /// 그 달에 반영되는 규칙들의 금액 합계 (설정 화면의 "매달 고정 지출 합계" 등)
    static func monthlyAmount(of rules: [RecurringRule], kind: TransactionKind, in month: MonthKey) -> Won {
        rules
            .filter { $0.kind == kind && isScheduled($0, in: month) }
            .reduce(0) { $0 + $1.amount }
    }

    /// 오늘 이후(오늘 포함) 다음 예정일. 2년 안에 없으면 nil.
    static func nextDueDay(for rule: RecurringRule, today: Date = Date(), calendar: Calendar = .app) -> DayKey? {
        let todayKey = DayKey(date: today, calendar: calendar)
        var month = todayKey.monthKey
        for _ in 0..<24 {
            if isScheduled(rule, in: month) {
                let day = dueDay(for: rule, in: month, calendar: calendar)
                if day >= todayKey { return day }
            }
            if let end = rule.endMonth, month >= end { return nil }
            month = month.next
        }
        return nil
    }

    // MARK: - Private

    private static func recordedKeys(in transactions: [TransactionRecord], month: MonthKey? = nil) -> Set<RecurrenceKey> {
        var keys = Set<RecurrenceKey>()
        for tx in transactions {
            guard let ruleID = tx.recurringRuleID, let recordedMonth = tx.recurringMonth else { continue }
            if let month, recordedMonth != month { continue }
            keys.insert(RecurrenceKey(ruleID: ruleID, month: recordedMonth))
        }
        return keys
    }
}
