import Foundation

/// 한 달 가계부 계산 결과.
/// - `entries` 는 최신순(날짜 내림차순).
/// - 합계(`expenseTotal`, `incomeTotal`)는 예정 항목을 뺀 실제 금액. 예정은 `pending…Total` 로 따로.
struct MonthLedger: Hashable, Sendable {
    /// 하루 합계
    struct DayTotal: Hashable, Sendable {
        var expense: Won = 0
        var income: Won = 0
        var pendingExpense: Won = 0
        var pendingIncome: Won = 0
        /// 이 날의 항목 수 (예정 포함)
        var count: Int = 0

        /// 실제 수입 - 실제 지출
        var net: Won { income - expense }
        var hasEntries: Bool { count > 0 }
        var hasPending: Bool { pendingExpense > 0 || pendingIncome > 0 }
    }

    /// 카테고리별 합계
    struct CategoryTotal: Identifiable, Hashable, Sendable {
        /// nil = 카테고리 없음
        var categoryID: UUID?
        var kind: TransactionKind
        var amount: Won
        var count: Int
        /// 같은 종류(지출/수입) 합계 대비 비율 0...1
        var share: Double

        var id: String { categoryID?.uuidString ?? "none-\(kind.rawValue)" }
    }

    /// 결제수단별 지출 합계
    struct PaymentMethodTotal: Identifiable, Hashable, Sendable {
        /// nil = 결제수단 없음
        var paymentMethodID: UUID?
        var amount: Won
        var count: Int
        /// 지출 합계 대비 비율 0...1
        var share: Double

        var id: String { paymentMethodID?.uuidString ?? "none" }
    }

    /// 날짜별 금액 (누적 차트용)
    struct DailyAmount: Identifiable, Hashable, Sendable {
        var day: DayKey
        var amount: Won

        var id: String { day.description }
    }

    /// 날짜별로 묶은 항목 (내역 목록용)
    struct DayGroup: Identifiable, Hashable, Sendable {
        var day: DayKey
        /// 최신순
        var entries: [LedgerEntry]

        var id: String { day.description }
        /// 예정 제외 지출
        var expense: Won { entries.filter { $0.kind == .expense && !$0.isPending }.reduce(0) { $0 + $1.amount } }
        /// 예정 제외 수입
        var income: Won { entries.filter { $0.kind == .income && !$0.isPending }.reduce(0) { $0 + $1.amount } }
        /// 예정 포함 수입 - 지출
        var netIncludingPending: Won {
            var net: Won = 0
            for entry in entries {
                if entry.kind == .income {
                    net += entry.amount
                } else {
                    net -= entry.amount
                }
            }
            return net
        }
        /// 이 날의 모든 항목이 예정인지
        var isAllPending: Bool { !entries.isEmpty && entries.allSatisfy { $0.isPending } }
    }

    var month: MonthKey
    /// 계산 기준일
    var today: DayKey
    /// 최신순
    var entries: [LedgerEntry]
    /// 실제 지출 합계 (예정 제외)
    var expenseTotal: Won
    /// 실제 수입 합계 (예정 제외)
    var incomeTotal: Won
    /// 예정 지출 합계
    var pendingExpenseTotal: Won
    /// 예정 수입 합계
    var pendingIncomeTotal: Won
    /// 항목이 있는 날만 들어 있다
    var dailyTotals: [DayKey: DayTotal]
    /// 실제 지출의 카테고리별 합계 (큰 순)
    var expenseByCategory: [CategoryTotal]
    /// 실제 수입의 카테고리별 합계 (큰 순)
    var incomeByCategory: [CategoryTotal]
    /// 실제 지출의 결제수단별 합계 (큰 순)
    var expenseByPaymentMethod: [PaymentMethodTotal]
    /// 1일부터 누적 실제 지출. 지난 달은 말일까지, 이번 달은 오늘까지, 다음 달 이후는 빈 배열.
    var cumulativeExpense: [DailyAmount]

    var phase: MonthPhase { MonthPhase(month: month, today: today) }
    var isEmpty: Bool { entries.isEmpty }
    /// 실제 수입 - 실제 지출
    var net: Won { incomeTotal - expenseTotal }
    var expenseTotalIncludingPending: Won { expenseTotal + pendingExpenseTotal }
    var incomeTotalIncludingPending: Won { incomeTotal + pendingIncomeTotal }
    var pendingEntries: [LedgerEntry] { entries.filter { $0.isPending } }
    var actualEntries: [LedgerEntry] { entries.filter { !$0.isPending } }

    /// 그 날의 항목 (최신순)
    func dayEntries(_ day: DayKey) -> [LedgerEntry] {
        entries.filter { $0.day == day }
    }

    /// 그 날의 합계 (항목이 없으면 0)
    func dayTotal(on day: DayKey) -> DayTotal {
        dailyTotals[day] ?? DayTotal()
    }

    /// 1일부터 day 일까지(포함) 실제 지출 합계
    func spentThrough(day: Int) -> Won {
        entries
            .filter { $0.kind == .expense && !$0.isPending && $0.day.day <= day }
            .reduce(0) { $0 + $1.amount }
    }

    /// 카테고리별 합계. includePending 이면 예정도 포함.
    func categoryTotals(kind: TransactionKind, includePending: Bool = false) -> [CategoryTotal] {
        LedgerCalculator.categoryTotals(of: entries, kind: kind, includePending: includePending)
    }

    /// 결제수단별 지출 합계. includePending 이면 예정도 포함.
    func paymentMethodTotals(includePending: Bool = false) -> [PaymentMethodTotal] {
        LedgerCalculator.paymentMethodTotals(of: entries, includePending: includePending)
    }

    /// 날짜별 묶음 (최신 날짜 먼저). kind 가 nil 이면 전체.
    func dayGroups(kind: TransactionKind? = nil) -> [DayGroup] {
        var groups: [DayGroup] = []
        var indexByDay: [DayKey: Int] = [:]
        for entry in entries {
            if let kind, entry.kind != kind { continue }
            if let index = indexByDay[entry.day] {
                groups[index].entries.append(entry)
            } else {
                indexByDay[entry.day] = groups.count
                groups.append(DayGroup(day: entry.day, entries: [entry]))
            }
        }
        return groups
    }

    /// 특정 카테고리의 항목 (예정 포함, 최신순)
    func categoryEntries(_ categoryID: UUID?, kind: TransactionKind) -> [LedgerEntry] {
        entries.filter { $0.kind == kind && $0.categoryID == categoryID }
    }

    /// 특정 결제수단의 지출 항목 (예정 포함, 최신순)
    func paymentMethodEntries(_ paymentMethodID: UUID?) -> [LedgerEntry] {
        entries.filter { $0.kind == .expense && $0.paymentMethodID == paymentMethodID }
    }
}

/// 가계부 계산.
/// 한 달의 항목 = 그 달 날짜의 일반 내역(할부 제외) + 그 달에 걸친 할부 회차 + 반복 내역(기록된 것은 내역으로,
/// 아직 기록되지 않은 것은 계산된 항목으로). 날짜가 오늘 이후인 항목은 예정(isPending)이다.
enum LedgerCalculator {
    /// 그 달의 모든 항목 (최신순)
    static func entries(
        for month: MonthKey,
        transactions: [TransactionRecord],
        rules: [RecurringRule],
        today: Date = Date(),
        calendar: Calendar = .app
    ) -> [LedgerEntry] {
        let todayKey = DayKey(date: today, calendar: calendar)
        var result: [LedgerEntry] = []
        for tx in transactions {
            if tx.isInstallment {
                guard let portion = InstallmentCalculator.portion(for: tx, in: month, calendar: calendar) else { continue }
                result.append(installmentEntry(for: tx, portion: portion, today: todayKey))
            } else {
                let day = DayKey(date: tx.date, calendar: calendar)
                guard month.contains(day) else { continue }
                result.append(entry(for: tx, day: day, today: todayKey))
            }
        }
        result.append(contentsOf: RecurringEngine.virtualEntries(
            rules: rules,
            existing: transactions,
            month: month,
            today: today,
            calendar: calendar
        ))
        // 내역은 적은 차례대로 쌓이므로, 같은 시각이면 나중에 적은 것이 위로 온다 (빠른 입력으로 한 번에 적은 여러 건)
        let ordered = result.enumerated().sorted { lhs, rhs in
            if lhs.element.date != rhs.element.date { return lhs.element.date > rhs.element.date }
            return lhs.offset > rhs.offset
        }
        return ordered.map { $0.element }
    }

    static func entries(for month: MonthKey, data: AppData, today: Date = Date(), calendar: Calendar = .app) -> [LedgerEntry] {
        entries(for: month, transactions: data.transactions, rules: data.recurringRules, today: today, calendar: calendar)
    }

    /// 한 달 가계부
    static func ledger(
        for month: MonthKey,
        transactions: [TransactionRecord],
        rules: [RecurringRule],
        today: Date = Date(),
        calendar: Calendar = .app
    ) -> MonthLedger {
        let todayKey = DayKey(date: today, calendar: calendar)
        let monthEntries = entries(for: month, transactions: transactions, rules: rules, today: today, calendar: calendar)
        return makeLedger(month: month, today: todayKey, entries: monthEntries, calendar: calendar)
    }

    static func ledger(for month: MonthKey, data: AppData, today: Date = Date(), calendar: Calendar = .app) -> MonthLedger {
        ledger(for: month, transactions: data.transactions, rules: data.recurringRules, today: today, calendar: calendar)
    }

    /// 이미 만든 항목으로 합계를 계산한다. entries 는 그 달의 항목이어야 한다.
    static func makeLedger(month: MonthKey, today: DayKey, entries: [LedgerEntry], calendar: Calendar = .app) -> MonthLedger {
        var expense: Won = 0
        var income: Won = 0
        var pendingExpense: Won = 0
        var pendingIncome: Won = 0
        var daily: [DayKey: MonthLedger.DayTotal] = [:]

        for entry in entries {
            var total = daily[entry.day] ?? MonthLedger.DayTotal()
            total.count += 1
            switch (entry.kind, entry.isPending) {
            case (.expense, false):
                expense += entry.amount
                total.expense += entry.amount
            case (.expense, true):
                pendingExpense += entry.amount
                total.pendingExpense += entry.amount
            case (.income, false):
                income += entry.amount
                total.income += entry.amount
            case (.income, true):
                pendingIncome += entry.amount
                total.pendingIncome += entry.amount
            }
            daily[entry.day] = total
        }

        // 누적 지출 (차트)
        let daysInMonth = month.numberOfDays(calendar: calendar)
        let lastDay: Int
        switch MonthPhase(month: month, today: today) {
        case .past:
            lastDay = daysInMonth
        case .current:
            lastDay = min(max(today.day, 1), daysInMonth)
        case .future:
            lastDay = 0
        }
        var cumulative: [MonthLedger.DailyAmount] = []
        if lastDay >= 1 {
            var running: Won = 0
            for dayNumber in 1...lastDay {
                let key = DayKey(year: month.year, month: month.month, day: dayNumber)
                running += daily[key]?.expense ?? 0
                cumulative.append(MonthLedger.DailyAmount(day: key, amount: running))
            }
        }

        return MonthLedger(
            month: month,
            today: today,
            entries: entries,
            expenseTotal: expense,
            incomeTotal: income,
            pendingExpenseTotal: pendingExpense,
            pendingIncomeTotal: pendingIncome,
            dailyTotals: daily,
            expenseByCategory: categoryTotals(of: entries, kind: .expense, includePending: false),
            incomeByCategory: categoryTotals(of: entries, kind: .income, includePending: false),
            expenseByPaymentMethod: paymentMethodTotals(of: entries, includePending: false),
            cumulativeExpense: cumulative
        )
    }

    /// 일반 내역(할부 아님)의 가계부 줄. 반복 내역에서 자동 기록된 건이면 origin 이 .recurring.
    static func entry(for tx: TransactionRecord, day: DayKey, today: DayKey) -> LedgerEntry {
        LedgerEntry(
            id: "t-\(tx.id.uuidString)",
            origin: tx.recurringRuleID == nil ? .manual : .recurring,
            kind: tx.kind,
            amount: tx.amount,
            title: tx.title,
            date: tx.date,
            day: day,
            categoryID: tx.categoryID,
            paymentMethodID: tx.paymentMethodID,
            note: tx.note,
            transactionID: tx.id,
            recurringRuleID: tx.recurringRuleID,
            installmentRound: nil,
            installmentTotal: nil,
            isPending: day > today,
            isVirtual: false
        )
    }

    /// 할부 회차의 가계부 줄. 제목·카테고리·결제수단은 구매 건 그대로.
    static func installmentEntry(for tx: TransactionRecord, portion: InstallmentPortion, today: DayKey) -> LedgerEntry {
        LedgerEntry(
            id: portion.id,
            origin: .installment,
            kind: tx.kind,
            amount: portion.amount,
            title: tx.title,
            date: portion.date,
            day: portion.day,
            categoryID: tx.categoryID,
            paymentMethodID: tx.paymentMethodID,
            note: tx.note,
            transactionID: tx.id,
            recurringRuleID: tx.recurringRuleID,
            installmentRound: portion.round,
            installmentTotal: portion.totalRounds,
            isPending: portion.day > today,
            isVirtual: false
        )
    }

    /// 카테고리별 합계 (금액 큰 순)
    static func categoryTotals(of entries: [LedgerEntry], kind: TransactionKind, includePending: Bool) -> [MonthLedger.CategoryTotal] {
        var amountByKey: [UUID?: Won] = [:]
        var countByKey: [UUID?: Int] = [:]
        var total: Won = 0
        for entry in entries where entry.kind == kind {
            if entry.isPending && !includePending { continue }
            amountByKey[entry.categoryID, default: 0] += entry.amount
            countByKey[entry.categoryID, default: 0] += 1
            total += entry.amount
        }
        var result: [MonthLedger.CategoryTotal] = []
        for (key, amount) in amountByKey {
            let share = total > 0 ? Double(amount) / Double(total) : 0
            result.append(MonthLedger.CategoryTotal(
                categoryID: key,
                kind: kind,
                amount: amount,
                count: countByKey[key] ?? 0,
                share: share
            ))
        }
        result.sort { lhs, rhs in
            if lhs.amount != rhs.amount { return lhs.amount > rhs.amount }
            return lhs.id < rhs.id
        }
        return result
    }

    /// 결제수단별 지출 합계 (금액 큰 순)
    static func paymentMethodTotals(of entries: [LedgerEntry], includePending: Bool) -> [MonthLedger.PaymentMethodTotal] {
        var amountByKey: [UUID?: Won] = [:]
        var countByKey: [UUID?: Int] = [:]
        var total: Won = 0
        for entry in entries where entry.kind == .expense {
            if entry.isPending && !includePending { continue }
            amountByKey[entry.paymentMethodID, default: 0] += entry.amount
            countByKey[entry.paymentMethodID, default: 0] += 1
            total += entry.amount
        }
        var result: [MonthLedger.PaymentMethodTotal] = []
        for (key, amount) in amountByKey {
            let share = total > 0 ? Double(amount) / Double(total) : 0
            result.append(MonthLedger.PaymentMethodTotal(
                paymentMethodID: key,
                amount: amount,
                count: countByKey[key] ?? 0,
                share: share
            ))
        }
        result.sort { lhs, rhs in
            if lhs.amount != rhs.amount { return lhs.amount > rhs.amount }
            return lhs.id < rhs.id
        }
        return result
    }
}
