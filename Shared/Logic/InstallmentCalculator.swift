import Foundation

/// 할부 한 회차 (계산 결과)
struct InstallmentPortion: Identifiable, Hashable, Sendable {
    /// 할부 구매 건 (TransactionRecord.id)
    var transactionID: UUID
    /// 회차 (1부터)
    var round: Int
    /// 원래 할부 개월 수
    var totalRounds: Int
    /// 이 회차가 반영되는 달
    var month: MonthKey
    /// 이 회차의 날짜 (구매일과 같은 날, 그 달에 없으면 말일). 시각은 구매 시각.
    var date: Date
    var day: DayKey
    /// 원금 부분
    var principal: Won
    /// 할부 수수료 부분 (무이자면 0)
    var fee: Won
    /// 중도 상환으로 남은 금액을 이 회차에 한꺼번에 낸 경우
    var isPayoff: Bool

    /// 이 회차에 실제로 나가는 금액
    var amount: Won { principal + fee }

    /// LedgerEntry 와 같은 형식의 ID: "i-<uuid>-<회차>"
    var id: String { "i-\(transactionID.uuidString)-\(round)" }
}

/// 특정 달 기준으로 본 할부 진행 상황 (가계부 "할부" 카드용)
struct InstallmentSummary: Identifiable, Hashable, Sendable {
    var transactionID: UUID
    var title: String
    var categoryID: UUID?
    var paymentMethodID: UUID?
    var purchaseDate: Date
    /// 구매 원금 (TransactionRecord.amount)
    var principalTotal: Won
    /// 수수료 총액 (무이자면 0)
    var feeTotal: Won
    /// 기준 달
    var month: MonthKey
    /// 기준 달의 회차
    var portion: InstallmentPortion
    /// 기준 달까지(포함) 낸 금액
    var paidAmount: Won
    /// 기준 달 다음부터 남은 금액
    var remainingAmount: Won
    /// 기준 달 다음부터 남은 회차 수
    var remainingRounds: Int
    /// 마지막 회차가 있는 달
    var endMonth: MonthKey
    /// 중도 상환을 했는지
    var isPaidOff: Bool
    var isInterestFree: Bool

    var id: UUID { transactionID }
    var round: Int { portion.round }
    var totalRounds: Int { portion.totalRounds }
    /// 기준 달에 나가는 금액
    var monthAmount: Won { portion.amount }
    /// 원금 + 수수료
    var totalAmount: Won { principalTotal + feeTotal }
    /// 이번 회차로 끝나는지
    var isLastRound: Bool { remainingRounds == 0 }
    /// 진행률 0...1 (회차 기준)
    var progress: Double {
        if isLastRound { return 1 }
        guard totalRounds > 0 else { return 0 }
        return min(1, Double(round) / Double(totalRounds))
    }
}

/// 할부 계산.
/// - 원금을 개월 수로 나누고, 나누어떨어지지 않는 끝전은 1회차에 더한다.
/// - 수수료도 같은 방식으로 나눠 회차마다 더한다.
/// - k회차는 구매한 달에서 k-1개월 뒤, 구매일과 같은 날(그 달에 없으면 말일)이다.
/// - `paidOffMonth` 가 있으면 그 달 회차가 남은 원금·수수료를 모두 가져가고 이후 회차는 없다.
enum InstallmentCalculator {
    /// 계산 안전 상한 (UI 는 2...36 개월)
    private static let maxRounds = 120

    /// total 을 n 개로 똑같이 나눈다. 끝전은 첫 번째 값에 더한다.
    /// 예) 359,000 / 3 → [119,668, 119,666, 119,666]. n < 2 이면 [total].
    static func split(_ total: Won, into n: Int) -> [Won] {
        guard n >= 2 else { return [total] }
        let base = total / n
        let remainder = total - base * n
        var result = Array(repeating: base, count: n)
        result[0] = base + remainder
        return result
    }

    /// 할부 수수료 총액 (무이자면 0)
    static func feeTotal(of installment: Installment) -> Won {
        installment.isInterestFree ? 0 : max(0, installment.totalFee)
    }

    /// 할부 회차 수 (할부가 아니면 1)
    static func rounds(of tx: TransactionRecord) -> Int {
        guard tx.isInstallment, let installment = tx.installment else { return 1 }
        return min(max(installment.months, 2), maxRounds)
    }

    /// 할부 전체 일정. 할부가 아니면 빈 배열.
    static func schedule(for tx: TransactionRecord, calendar: Calendar = .app) -> [InstallmentPortion] {
        guard tx.isInstallment, let installment = tx.installment else { return [] }
        let count = rounds(of: tx)
        let principals = split(tx.amount, into: count)
        let fees = split(feeTotal(of: installment), into: count)
        let purchaseMonth = MonthKey(date: tx.date, calendar: calendar)
        let purchaseDayOfMonth = calendar.component(.day, from: tx.date)

        // 중도 상환 회차 (구매 달보다 앞이면 1회차, 마지막 회차 이후면 의미 없음)
        var payoffRound: Int? = nil
        if let paidOff = installment.paidOffMonth {
            let offset = purchaseMonth.months(to: paidOff)
            if offset < count {
                payoffRound = max(0, offset) + 1
            }
        }

        var portions: [InstallmentPortion] = []
        portions.reserveCapacity(count)
        for index in 0..<count {
            let round = index + 1
            let month = purchaseMonth.adding(months: index)
            // 달을 더하면 Calendar 가 말일로 맞춰 준다 (1/31 + 1개월 = 2/28). 시각은 구매 시각 그대로.
            let date = calendar.date(byAdding: .month, value: index, to: tx.date)
                ?? month.date(day: purchaseDayOfMonth, calendar: calendar)
            let day = DayKey(date: date, calendar: calendar)

            if let payoff = payoffRound, round == payoff {
                let principal = principals[index...].reduce(0, +)
                let fee = fees[index...].reduce(0, +)
                portions.append(InstallmentPortion(
                    transactionID: tx.id,
                    round: round,
                    totalRounds: count,
                    month: month,
                    date: date,
                    day: day,
                    principal: principal,
                    fee: fee,
                    isPayoff: true
                ))
                break
            }

            portions.append(InstallmentPortion(
                transactionID: tx.id,
                round: round,
                totalRounds: count,
                month: month,
                date: date,
                day: day,
                principal: principals[index],
                fee: fees[index],
                isPayoff: false
            ))
        }
        return portions
    }

    /// 그 달에 반영되는 회차. 없으면 nil.
    static func portion(for tx: TransactionRecord, in month: MonthKey, calendar: Calendar = .app) -> InstallmentPortion? {
        guard tx.isInstallment else { return nil }
        // 빠른 범위 확인: 구매 달 ~ 마지막 회차 달 밖이면 계산하지 않는다.
        let purchaseMonth = MonthKey(date: tx.date, calendar: calendar)
        let offset = purchaseMonth.months(to: month)
        guard offset >= 0, offset < rounds(of: tx) else { return nil }
        return schedule(for: tx, calendar: calendar).first { $0.month == month }
    }

    /// 마지막 회차가 있는 달. 할부가 아니면 nil.
    static func endMonth(for tx: TransactionRecord, calendar: Calendar = .app) -> MonthKey? {
        schedule(for: tx, calendar: calendar).last?.month
    }

    /// 원금 + 수수료 전체
    static func totalAmount(for tx: TransactionRecord) -> Won {
        guard tx.isInstallment, let installment = tx.installment else { return tx.amount }
        return tx.amount + feeTotal(of: installment)
    }

    /// month 까지(포함) 낸 금액
    static func paidAmount(for tx: TransactionRecord, through month: MonthKey, calendar: Calendar = .app) -> Won {
        schedule(for: tx, calendar: calendar)
            .filter { $0.month <= month }
            .reduce(0) { $0 + $1.amount }
    }

    /// month 다음 달부터 남은 금액
    static func remainingAmount(for tx: TransactionRecord, after month: MonthKey, calendar: Calendar = .app) -> Won {
        schedule(for: tx, calendar: calendar)
            .filter { $0.month > month }
            .reduce(0) { $0 + $1.amount }
    }

    /// month 다음 달부터 남은 회차 수
    static func remainingRounds(for tx: TransactionRecord, after month: MonthKey, calendar: Calendar = .app) -> Int {
        schedule(for: tx, calendar: calendar).filter { $0.month > month }.count
    }

    /// 그 달 기준 할부 요약. 그 달에 회차가 없으면 nil.
    static func summary(for tx: TransactionRecord, in month: MonthKey, calendar: Calendar = .app) -> InstallmentSummary? {
        guard tx.isInstallment, let installment = tx.installment else { return nil }
        let portions = schedule(for: tx, calendar: calendar)
        guard let current = portions.first(where: { $0.month == month }),
              let last = portions.last else { return nil }
        var paid: Won = 0
        var remaining: Won = 0
        var remainingCount = 0
        for portion in portions {
            if portion.month <= month {
                paid += portion.amount
            } else {
                remaining += portion.amount
                remainingCount += 1
            }
        }
        return InstallmentSummary(
            transactionID: tx.id,
            title: tx.title,
            categoryID: tx.categoryID,
            paymentMethodID: tx.paymentMethodID,
            purchaseDate: tx.date,
            principalTotal: tx.amount,
            feeTotal: feeTotal(of: installment),
            month: month,
            portion: current,
            paidAmount: paid,
            remainingAmount: remaining,
            remainingRounds: remainingCount,
            endMonth: last.month,
            // 마지막 회차 이후로 잡힌 상환 달은 효과가 없으므로 실제로 상환 회차가 있는지로 판단한다
            isPaidOff: portions.contains { $0.isPayoff },
            isInterestFree: installment.isInterestFree
        )
    }

    /// 그 달에 회차가 있는 모든 할부 (최근 구매 순)
    static func summaries(transactions: [TransactionRecord], in month: MonthKey, calendar: Calendar = .app) -> [InstallmentSummary] {
        var result: [InstallmentSummary] = []
        for tx in transactions where tx.isInstallment {
            if let summary = summary(for: tx, in: month, calendar: calendar) {
                result.append(summary)
            }
        }
        result.sort { lhs, rhs in
            if lhs.purchaseDate != rhs.purchaseDate { return lhs.purchaseDate > rhs.purchaseDate }
            return lhs.transactionID.uuidString < rhs.transactionID.uuidString
        }
        return result
    }
}
