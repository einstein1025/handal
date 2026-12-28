import Foundation

/// 앱을 열지 않고 적은 뒤 아이폰의 답하는 창에 그리는 것 (`QuickAddReceiptView`)
struct QuickAddReceipt: Equatable {
    enum Icon: Equatable {
        /// 아는 가게면 그곳의 아이콘, 아니면 카테고리 아이콘
        case ledger(LedgerCategory?)
        case event(PaletteColor)
    }

    struct Line: Equatable, Identifiable {
        let id: Int
        let icon: Icon
        let title: String
        /// 일정이면 nil
        let amount: Won?
        let kind: TransactionKind
        /// "오늘 · 식비 · 아빠카드"
        let detail: String
    }

    /// 한 번에 보여 줄 줄 수. 넘으면 "외 2건"
    static let maxLines = 3

    /// 적은 것. 비어 있으면 적지 않은 것이다
    let lines: [Line]
    /// 다 보여 주지 못한 줄 수
    let more: Int
    /// 적은 것과 다르게 저장된 것이나 예산 안내. 적지 않았으면 그 까닭
    let notes: [String]

    /// 적지 않았을 때 까닭을 알려 준다. 오류로 끝내면 아이폰의 창이 그냥 닫혀서 적힌 줄 알게 된다
    static func refused(_ reason: String) -> QuickAddReceipt {
        QuickAddReceipt(lines: [], more: 0, notes: [reason])
    }
}
