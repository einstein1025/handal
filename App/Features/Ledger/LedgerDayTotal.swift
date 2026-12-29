import Foundation

/// 내역 목록과 달력 아래 하루 내용에서 날짜 오른쪽에 적는 그 날의 합계 (사용자가 만든 그림, 2026-12-29).
/// - 지출이 둘 이상이면 지출만 더한다. 하나뿐이면 바로 아래 줄에 금액이 있으니 적지 않는다.
/// - 지출이 없고 수입이 둘 이상이면 수입을 더한다.
/// - 지출과 수입은 섞지 않고, 예정은 아직 오가지 않은 돈이라 세지 않는다. 달력에서는 예정도 바로 아래에 줄로 보이므로
///   함께 센다 (`includesPending`). 그래야 달력 칸의 금액과도 같다.
/// - 받은 줄만 더하므로 지출·수입·결제수단으로 골라 보면 합계도 따라간다.
struct LedgerDayTotal: Equatable {
    let kind: TransactionKind
    let amount: Won

    /// 합계를 적을 것이 없으면 nil
    /// - Parameters:
    ///   - entries: 그 날 목록에 보이는 줄
    ///   - includesPending: 예정도 셀지
    init?(of entries: [LedgerEntry], includesPending: Bool = false) {
        let recorded = includesPending ? entries : entries.filter { !$0.isPending }
        let expenses = recorded.filter { $0.kind == .expense }
        // 지출이 하나라도 있으면 지출만 본다
        let counted: [LedgerEntry] = expenses.isEmpty ? recorded : expenses
        guard counted.count > 1 else { return nil }
        kind = expenses.isEmpty ? .income : .expense
        amount = counted.reduce(0) { $0 + $1.amount }
    }

    /// VoiceOver 가 읽는 말: "지출 합계 13,900원"
    var spokenText: String {
        kind.displayName + " 합계 " + WonFormat.full(amount)
    }
}
