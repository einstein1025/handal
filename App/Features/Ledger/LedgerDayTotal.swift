import Foundation

/// 내역 목록, 달력 아래 하루 내용, 하루 창에서 날짜와 나란히 적는 그 날의 합계: 왼쪽에 "지출 2건", 오른쪽 끝에 "총 126,000원"
/// (사용자가 만든 그림, 2026-12-31).
/// - 지출이든 수입이든 한 가지가 둘 이상일 때만 적는다. 저마다 한 건뿐이면 바로 아래 줄에 같은 금액이 있다.
/// - 지출과 수입은 섞지 않는다. 둘 다 있는 날에는 금액을 따로 적는다.
/// - 예정은 아직 오가지 않은 돈이라 세지 않는다. 달력에서는 예정도 바로 아래에 줄로 보이므로
///   함께 센다 (`includesPending`). 그래야 달력 칸의 금액과도 같다.
/// - 받은 줄만 더하므로 지출·수입·결제수단으로 골라 보면 합계도 따라간다.
struct LedgerDayTotal: Equatable {
    /// 한 종류의 건수와 금액
    struct Part: Equatable, Identifiable {
        let kind: TransactionKind
        let count: Int
        let amount: Won

        var id: TransactionKind { kind }
    }

    /// 있는 것만: 수입, 지출 순서 (화면 맨 위의 월 합계, 달력 칸의 금액과 같은 순서)
    let parts: [Part]

    /// 합계를 적을 것이 없으면 nil
    /// - Parameters:
    ///   - entries: 그 날 목록에 보이는 줄
    ///   - includesPending: 예정도 셀지
    init?(of entries: [LedgerEntry], includesPending: Bool = false) {
        let recorded = includesPending ? entries : entries.filter { !$0.isPending }
        let kinds: [TransactionKind] = [.income, .expense]
        let parts: [Part] = kinds.compactMap { kind in
            let listed = recorded.filter { $0.kind == kind }
            guard !listed.isEmpty else { return nil }
            return Part(kind: kind, count: listed.count, amount: listed.reduce(0) { $0 + $1.amount })
        }
        guard parts.contains(where: { $0.count > 1 }) else { return nil }
        self.parts = parts
    }

    /// 날짜 뒤에 적는 말: "지출 2건", "수입 1건 · 지출 2건"
    var countText: String {
        parts.map { $0.kind.displayName + " " + String($0.count) + "건" }.joined(separator: " · ")
    }

    /// VoiceOver 가 읽는 말: "지출 2건 합계 13,900원"
    var spokenText: String {
        parts.map { part in
            part.kind.displayName + " " + String(part.count) + "건 합계 " + WonFormat.full(part.amount)
        }
        .joined(separator: ", ")
    }
}
