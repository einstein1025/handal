import Foundation

/// 카테고리 하나의 이번 달과 지난달 같은 기간 비교 (분석 화면)
struct CategoryComparison: Identifiable, Hashable, Sendable {
    /// nil = 카테고리 없음
    var categoryID: UUID?
    var amount: Won
    /// 그 달 지출에서 차지하는 비율 0...1
    var share: Double
    /// 지난달 같은 기간에 쓴 돈
    var previousAmount: Won

    var id: String { categoryID?.uuidString ?? "none" }
    /// 이번 - 지난 (양수 = 더 씀)
    var difference: Won { amount - previousAmount }
}

/// 카테고리별 비교 계산. 예정 지출은 넣지 않는다.
enum CategoryComparisonCalculator {
    /// 이번 달에 쓴 카테고리(큰 순) + 지난달에만 쓴 카테고리(지난달 큰 순).
    /// 이번 달 화면이면 지난달도 같은 날짜까지만, 지난 달 화면이면 한 달 전체를 견준다. 다음 달 이후는 빈 배열.
    static func rows(current: MonthLedger, previous: MonthLedger) -> [CategoryComparison] {
        let before = previousTotals(current: current, previous: previous)
        guard current.phase != .future else { return [] }
        var rows = current.expenseByCategory.map { total in
            CategoryComparison(
                categoryID: total.categoryID,
                amount: total.amount,
                share: total.share,
                previousAmount: before[total.categoryID] ?? 0
            )
        }
        let shown = Set(rows.map(\.categoryID))
        let gone = before
            .filter { !shown.contains($0.key) && $0.value > 0 }
            .map { CategoryComparison(categoryID: $0.key, amount: 0, share: 0, previousAmount: $0.value) }
            .sorted { $0.previousAmount != $1.previousAmount ? $0.previousAmount > $1.previousAmount : $0.id < $1.id }
        rows.append(contentsOf: gone)
        return rows
    }

    /// 견줄 만한 지난달 기록이 있는지. 없으면 "더 썼어요 / 덜 썼어요"를 말하지 않는다.
    static func hasBasis(current: MonthLedger, previous: MonthLedger) -> Bool {
        current.phase != .future && previous.expenseTotal > 0
    }

    private static func previousTotals(current: MonthLedger, previous: MonthLedger) -> [UUID?: Won] {
        let lastDay = current.phase == .current ? current.today.day : 31
        var totals: [UUID?: Won] = [:]
        for entry in previous.entries where entry.kind == .expense && !entry.isPending && entry.day.day <= lastDay {
            totals[entry.categoryID, default: 0] += entry.amount
        }
        return totals
    }
}
