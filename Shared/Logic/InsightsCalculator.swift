import Foundation

/// 한 달 인사이트 (가계부 "인사이트" 카드, 히어로의 지난달 비교)
struct MonthInsights: Hashable, Sendable {
    var month: MonthKey
    var phase: MonthPhase
    /// 지난 날 수 (이번 달은 오늘 포함, 지난 달은 전체, 다음 달은 0)
    var elapsedDays: Int
    /// 지난 날 중 실제 지출이 0원인 날 수
    var noSpendDays: Int
    /// 가장 많이 쓴 날 (지출이 없으면 nil)
    var biggestDay: DayKey?
    var biggestDayAmount: Won
    /// 지난 날 하루 평균 지출
    var averagePerDay: Won
    /// 가장 많이 쓴 카테고리 (nil 이면 카테고리 없음이거나 지출 없음. topCategoryAmount 로 구분)
    var topCategoryID: UUID?
    var topCategoryAmount: Won
    /// 전체 지출 대비 비율 0...1
    var topCategoryShare: Double
    /// 비교 기준일 (이번 달: 오늘 날짜, 지난 달: 말일, 다음 달: 0)
    var comparisonDay: Int
    /// 이 달 1일 ~ 비교 기준일 지출
    var thisMonthAmount: Won
    /// 지난달 1일 ~ 같은 날(지난달 말일을 넘지 않게) 지출. 지난 달 화면이면 지난달 전체.
    var lastMonthAmount: Won
    /// thisMonthAmount - lastMonthAmount (음수 = 덜 씀)
    var differenceVsLastMonth: Won
    /// 지난달 전체 지출
    var lastMonthTotal: Won

    var hasSpending: Bool { biggestDayAmount > 0 }
    var hasTopCategory: Bool { topCategoryAmount > 0 }
    /// 비교할 지난달 기록이 있는지
    var hasComparison: Bool { lastMonthAmount > 0 || thisMonthAmount > 0 }
}

/// 한 달의 지출·수입 합계 (최근 N개월 추이)
struct MonthTotals: Identifiable, Hashable, Sendable {
    var month: MonthKey
    /// 실제 지출
    var expense: Won
    /// 실제 수입
    var income: Won
    var pendingExpense: Won
    var pendingIncome: Won

    var id: String { month.description }
    var net: Won { income - expense }
    var expenseIncludingPending: Won { expense + pendingExpense }
    var incomeIncludingPending: Won { income + pendingIncome }
}

/// 인사이트 계산
enum InsightsCalculator {
    /// 이 달과 지난달 가계부로 인사이트를 만든다. previous 는 current.month.previous 의 가계부여야 한다.
    static func insights(current: MonthLedger, previous: MonthLedger, calendar: Calendar = .app) -> MonthInsights {
        let month = current.month
        let phase = current.phase
        let daysInMonth = month.numberOfDays(calendar: calendar)
        let elapsed: Int
        switch phase {
        case .past:
            elapsed = daysInMonth
        case .current:
            elapsed = min(max(current.today.day, 1), daysInMonth)
        case .future:
            elapsed = 0
        }

        var noSpend = 0
        var biggestDay: DayKey? = nil
        var biggestAmount: Won = 0
        if elapsed >= 1 {
            for dayNumber in 1...elapsed {
                let key = DayKey(year: month.year, month: month.month, day: dayNumber)
                let spent = current.dailyTotals[key]?.expense ?? 0
                if spent == 0 {
                    noSpend += 1
                } else if spent > biggestAmount {
                    biggestAmount = spent
                    biggestDay = key
                }
            }
        }

        let average: Won = elapsed > 0 ? current.expenseTotal / elapsed : 0
        let top = current.expenseByCategory.first

        // 지난달 비교
        let comparisonDay: Int
        let thisAmount: Won
        let lastAmount: Won
        switch phase {
        case .past:
            comparisonDay = daysInMonth
            thisAmount = current.expenseTotal
            lastAmount = previous.expenseTotal
        case .current:
            comparisonDay = elapsed
            thisAmount = current.spentThrough(day: elapsed)
            lastAmount = previous.spentThrough(day: elapsed)
        case .future:
            comparisonDay = 0
            thisAmount = 0
            lastAmount = 0
        }

        return MonthInsights(
            month: month,
            phase: phase,
            elapsedDays: elapsed,
            noSpendDays: noSpend,
            biggestDay: biggestDay,
            biggestDayAmount: biggestAmount,
            averagePerDay: average,
            topCategoryID: top?.categoryID,
            topCategoryAmount: top?.amount ?? 0,
            topCategoryShare: top?.share ?? 0,
            comparisonDay: comparisonDay,
            thisMonthAmount: thisAmount,
            lastMonthAmount: lastAmount,
            differenceVsLastMonth: thisAmount - lastAmount,
            lastMonthTotal: previous.expenseTotal
        )
    }

    static func insights(for month: MonthKey, data: AppData, today: Date = Date(), calendar: Calendar = .app) -> MonthInsights {
        let current = LedgerCalculator.ledger(for: month, data: data, today: today, calendar: calendar)
        let previous = LedgerCalculator.ledger(for: month.previous, data: data, today: today, calendar: calendar)
        return insights(current: current, previous: previous, calendar: calendar)
    }

    /// 가계부의 월 합계
    static func totals(of ledger: MonthLedger) -> MonthTotals {
        MonthTotals(
            month: ledger.month,
            expense: ledger.expenseTotal,
            income: ledger.incomeTotal,
            pendingExpense: ledger.pendingExpenseTotal,
            pendingIncome: ledger.pendingIncomeTotal
        )
    }

    /// month 를 마지막으로 하는 최근 count 개월 합계 (오래된 달 먼저)
    static func trend(endingAt month: MonthKey, count: Int, data: AppData, today: Date = Date(), calendar: Calendar = .app) -> [MonthTotals] {
        guard count > 0 else { return [] }
        let start = month.adding(months: -(count - 1))
        return MonthKey.range(from: start, through: month).map { key in
            totals(of: LedgerCalculator.ledger(for: key, data: data, today: today, calendar: calendar))
        }
    }
}

// MARK: - 카드 실적

/// 카드 실적 (전월 실적 목표 대비)
struct CardPerformance: Hashable, Sendable {
    var paymentMethodID: UUID
    var month: MonthKey
    /// 실적으로 잡히는 금액 (예정 제외). 할부는 구매한 달에 전체 금액.
    var amount: Won
    /// 예정 (아직 날짜가 안 된 반복 결제 등)
    var pendingAmount: Won
    /// 실적 목표 (없으면 nil)
    var target: Won?

    var hasTarget: Bool { (target ?? 0) > 0 }
    /// amount / target (목표가 없으면 0, 넘으면 1보다 큼)
    var progress: Double {
        guard let target, target > 0 else { return 0 }
        return Double(amount) / Double(target)
    }
    /// 목표까지 남은 금액 (목표가 없거나 채웠으면 0)
    var remainingToTarget: Won {
        guard let target, target > 0 else { return 0 }
        return max(0, target - amount)
    }
    var isAchieved: Bool {
        guard let target, target > 0 else { return false }
        return amount >= target
    }
}

/// 카드 실적 계산: 그 달의 일반 지출(할부 회차 제외) + 그 달에 구매한 할부의 전체 금액.
enum CardPerformanceCalculator {
    static func performance(
        for method: PaymentMethod,
        ledger: MonthLedger,
        transactions: [TransactionRecord],
        calendar: Calendar = .app
    ) -> CardPerformance {
        var amount: Won = 0
        var pending: Won = 0
        for entry in ledger.entries where entry.kind == .expense && entry.paymentMethodID == method.id {
            if entry.origin == .installment { continue }
            if entry.isPending {
                pending += entry.amount
            } else {
                amount += entry.amount
            }
        }
        for tx in transactions where tx.isInstallment && tx.paymentMethodID == method.id {
            let day = DayKey(date: tx.date, calendar: calendar)
            guard ledger.month.contains(day) else { continue }
            if day > ledger.today {
                pending += tx.amount
            } else {
                amount += tx.amount
            }
        }
        return CardPerformance(
            paymentMethodID: method.id,
            month: ledger.month,
            amount: amount,
            pendingAmount: pending,
            target: method.monthlyTarget
        )
    }

    static func performance(
        for method: PaymentMethod,
        in month: MonthKey,
        data: AppData,
        today: Date = Date(),
        calendar: Calendar = .app
    ) -> CardPerformance {
        let ledger = LedgerCalculator.ledger(for: month, data: data, today: today, calendar: calendar)
        return performance(for: method, ledger: ledger, transactions: data.transactions, calendar: calendar)
    }
}
