import SwiftUI

/// 결제수단 한 장을 세로 카드로 그린다 (무늬 + 색 + IC칩). 이름과 금액은 카드 위가 아니라 옆이나 아래에 적는다.
/// 폭만 정하면 높이는 실제 카드 비율로 따라온다. 현금은 카드 대신 겹친 지폐(`CashMark`)로 그린다. VoiceOver 는 옆의 글자가 대신 읽는다.
///
///     PaymentCardFace(method: method)
///         .frame(width: 118)
///     PaymentCardFace(name: name, kind: kind, color: color, art: art)   // 편집 미리보기
struct PaymentCardFace: View {
    private let art: CardArt
    private let inks: CardInks
    private let letter: String
    private let isArchived: Bool
    private let isCash: Bool

    /// - Parameters:
    ///   - name: 카드 이름 ("글자" 무늬에 첫 글자를 쓴다. 비어 있으면 종류 이름)
    ///   - kind: 결제수단 종류 (현금은 늘 지폐)
    ///   - color: 카드 색
    ///   - art: 무늬 (nil 이면 단색)
    ///   - isArchived: 보관함 카드면 흐리게
    init(name: String, kind: PaymentKind, color: PaletteColor, art: CardArt? = nil, isArchived: Bool = false) {
        self.isCash = kind == .cash
        self.art = art ?? .plain
        self.inks = color.cardInks
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.letter = String((trimmed.isEmpty ? kind.displayName : trimmed).prefix(1))
        self.isArchived = isArchived
    }

    init(method: PaymentMethod) {
        self.init(
            name: method.name,
            kind: method.kind,
            color: method.color,
            art: method.shownArt,
            isArchived: method.isArchived
        )
    }

    var body: some View {
        face
            .saturation(isArchived ? 0.2 : 1)
            .opacity(isArchived ? 0.7 : 1)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var face: some View {
        if isCash {
            CashMark()
        } else {
            CardPrintView(art: art, inks: inks, letter: letter)
                .aspectRatio(CardPrint.aspectRatio, contentMode: .fit)
                .clipShape(CardOutline())
                .overlay {
                    // 어두운 화면에서 검은 카드, 흰 화면에서 밝은 카드의 가장자리가 묻히지 않게
                    CardOutline().stroke(Theme.textPrimary.opacity(0.12), lineWidth: 0.5)
                }
        }
    }
}
