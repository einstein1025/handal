import Foundation

/// 예산 대비 소비 속도
enum PaceState: String, Hashable, Sendable {
    /// 예산이 없음
    case noBudget
    /// 여유 있음 (예상 속도보다 10%p 이상 덜 씀)
    case comfortable
    /// 예상 속도대로 쓰는 중
    case onTrack
    /// 지금 속도로는 예산을 넘을 것 같음 (또는 예정 지출까지 더하면 넘음).
    /// 화면에는 월말 예측 금액을 쓰지 않고, 쓴 비율·남은 날 기준 금액만 보여 준다 (사용자 결정).
    case fast
    /// 이미 예산을 넘음
    case over
}

/// 한 달 예산 상태
struct BudgetStatus: Hashable, Sendable {
    var month: MonthKey
    var phase: MonthPhase
    /// 그 달 예산 (0 = 예산 없음)
    var budget: Won
    /// 실제 지출 (예정 제외)
    var spent: Won
    /// 그 달 예정 지출
    var pendingExpense: Won
    /// budget - spent (넘었으면 음수)
    var remaining: Won
    /// budget - spent - pendingExpense
    var remainingAfterPending: Won
    /// spent / budget (예산이 없으면 0, 넘으면 1보다 큼)
    var progress: Double
    /// (spent + pendingExpense) / budget
    var progressIncludingPending: Double
    var daysInMonth: Int
    /// 지난 날 수 (이번 달은 오늘 포함, 지난 달은 전체, 다음 달은 0)
    var daysElapsed: Int
    /// 남은 날 수 (이번 달은 오늘 포함, 지난 달은 0, 다음 달은 전체)
    var daysLeft: Int
    /// (예산 - 지출 - 예정 지출) / 남은 날. 이번 달만, 0 이상.
    var dailyAllowance: Won
    /// 예상 속도 = daysElapsed / daysInMonth (ProgressBar 의 마커 위치)
    var expectedPace: Double
    /// 이 속도로 쓰면 월말 예상 지출 (예정 지출 포함)
    var projectedTotal: Won
    var paceState: PaceState

    var hasBudget: Bool { budget > 0 }
    /// 예산을 넘은 금액 (안 넘었으면 0)
    var overAmount: Won { max(0, spent - budget) }
    /// 월말 예상으로 넘는 금액 (안 넘으면 0)
    var projectedOverAmount: Won { max(0, projectedTotal - budget) }
    /// 사용률(%) 반올림
    var percentUsed: Int {
        guard hasBudget else { return 0 }
        return Int((progress * 100).rounded())
    }
    /// 예정 지출까지 더한 사용률(%) 반올림
    var percentIncludingPending: Int {
        guard hasBudget, progressIncludingPending.isFinite else { return 0 }
        return Int((progressIncludingPending * 100).rounded())
    }
}

/// 예산 계산
enum BudgetCalculator {
    /// 그 달 예산 상태. 예산은 설정의 그 달 값(따로 정한 값 → 없으면 기본 예산).
    static func status(for month: MonthKey, data: AppData, today: Date = Date(), calendar: Calendar = .app) -> BudgetStatus {
        let ledger = LedgerCalculator.ledger(for: month, data: data, today: today, calendar: calendar)
        return status(budget: data.settings.budget(for: month), ledger: ledger, calendar: calendar)
    }

    /// 이미 계산한 가계부로 예산 상태를 만든다.
    static func status(settings: AppSettings, ledger: MonthLedger, calendar: Calendar = .app) -> BudgetStatus {
        status(budget: settings.budget(for: ledger.month), ledger: ledger, calendar: calendar)
    }

    static func status(budget rawBudget: Won, ledger: MonthLedger, calendar: Calendar = .app) -> BudgetStatus {
        let budget = max(0, rawBudget)
        let month = ledger.month
        let today = ledger.today
        let phase = MonthPhase(month: month, today: today)
        let daysInMonth = max(1, month.numberOfDays(calendar: calendar))
        let spent = ledger.expenseTotal
        let pending = ledger.pendingExpenseTotal

        let daysElapsed: Int
        let daysLeft: Int
        switch phase {
        case .past:
            daysElapsed = daysInMonth
            daysLeft = 0
        case .current:
            daysElapsed = min(max(today.day, 1), daysInMonth)
            daysLeft = daysInMonth - daysElapsed + 1
        case .future:
            daysElapsed = 0
            daysLeft = daysInMonth
        }

        let expectedPace = Double(daysElapsed) / Double(daysInMonth)
        let progress = budget > 0 ? Double(spent) / Double(budget) : 0
        let spentWithPending = spent + pending
        let progressIncludingPending = budget > 0 ? Double(spentWithPending) / Double(budget) : 0
        let remaining = budget - spent
        let remainingAfterPending = remaining - pending

        var dailyAllowance: Won = 0
        if phase == .current && budget > 0 && daysLeft > 0 {
            dailyAllowance = max(0, remainingAfterPending / daysLeft)
        }

        let projected: Won
        switch phase {
        case .past:
            projected = spent
        case .future:
            projected = pending
        case .current:
            if daysElapsed > 0 {
                let perDay = Double(spent) / Double(daysElapsed)
                let restDays = Double(daysInMonth - daysElapsed)
                let extrapolated = Int((perDay * restDays).rounded())
                projected = spentWithPending + extrapolated
            } else {
                projected = spentWithPending
            }
        }

        let pace = paceState(
            phase: phase,
            budget: budget,
            spent: spent,
            pending: pending,
            projected: projected,
            progress: progress,
            expectedPace: expectedPace,
            daysElapsed: daysElapsed
        )

        return BudgetStatus(
            month: month,
            phase: phase,
            budget: budget,
            spent: spent,
            pendingExpense: pending,
            remaining: remaining,
            remainingAfterPending: remainingAfterPending,
            progress: progress,
            progressIncludingPending: progressIncludingPending,
            daysInMonth: daysInMonth,
            daysElapsed: daysElapsed,
            daysLeft: daysLeft,
            dailyAllowance: dailyAllowance,
            expectedPace: expectedPace,
            projectedTotal: projected,
            paceState: pace
        )
    }

    /// 소비 속도 판단.
    /// - 이미 넘음 → .over
    /// - 이번 달: 예정 지출까지 더해 넘거나, 3일 이상 지났는데 이 속도면 월말에 넘음 → .fast
    ///   사용률이 예상 속도보다 10%p 이상 낮음 → .comfortable, 그 밖 → .onTrack
    /// - 지난 달: 90% 이상 썼으면 .onTrack, 아니면 .comfortable
    /// - 다음 달: 예정 지출이 예산을 넘으면 .fast, 아니면 .comfortable
    static func paceState(
        phase: MonthPhase,
        budget: Won,
        spent: Won,
        pending: Won,
        projected: Won,
        progress: Double,
        expectedPace: Double,
        daysElapsed: Int
    ) -> PaceState {
        guard budget > 0 else { return .noBudget }
        if spent > budget { return .over }
        switch phase {
        case .past:
            return progress >= 0.9 ? .onTrack : .comfortable
        case .future:
            return pending > budget ? .fast : .comfortable
        case .current:
            if spent + pending > budget { return .fast }
            if daysElapsed >= 3 && projected > budget { return .fast }
            if progress < expectedPace - 0.1 { return .comfortable }
            return .onTrack
        }
    }
}
