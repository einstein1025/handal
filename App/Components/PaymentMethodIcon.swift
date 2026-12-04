import SwiftUI

/// 결제수단 아이콘: 카드 모양의 작은 색 사각형.
/// - 신용카드: IC칩이 있는 카드
/// - 체크카드: 마그네틱 띠가 있는 카드
/// - 현금: 지폐
///
/// `framed: true`면 옅은 색 원 안에 넣어서 CategoryIcon 과 나란히 써도 어울린다.
///
///     PaymentMethodIcon(method: method)                     // 칩 안 28pt 카드
///     PaymentMethodIcon(method: method, size: 40, framed: true) // 목록 40pt
struct PaymentMethodIcon: View {
    private let kind: PaymentKind
    private let palette: PaletteColor
    private let size: CGFloat
    private let framed: Bool

    /// - Parameters:
    ///   - size: framed 가 false 면 카드의 가로 길이, true 면 바깥 원의 지름
    ///   - framed: 옅은 색 원 안에 넣을지
    init(kind: PaymentKind, color: PaletteColor, size: CGFloat = 28, framed: Bool = false) {
        self.kind = kind
        self.palette = color
        self.size = size
        self.framed = framed
    }

    /// 결제수단이 없으면 회색 카드
    init(method: PaymentMethod?, size: CGFloat = 28, framed: Bool = false) {
        self.init(
            kind: method?.kind ?? .credit,
            color: method?.color ?? .gray,
            size: size,
            framed: framed
        )
    }

    var body: some View {
        Group {
            if framed {
                miniCard
                    .frame(width: size, height: size)
                    .background(palette.softFill, in: Circle())
            } else {
                miniCard
            }
        }
        .accessibilityHidden(true)
    }

    private var cardWidth: CGFloat { framed ? size * 0.58 : size }
    private var cardHeight: CGFloat { cardWidth * 0.66 }
    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: max(2, cardWidth * 0.14), style: .continuous)
    }

    @ViewBuilder
    private var miniCard: some View {
        switch kind {
        case .cash:
            Image(systemName: "banknote.fill")
                .resizable()
                .scaledToFit()
                // 옅은 원 안에서는 밝은 색(초록·노랑 등)도 또렷하게 보이는 glyph 색
                .foregroundStyle(framed ? palette.glyph : palette.color)
                .frame(width: cardWidth, height: cardHeight)
        case .credit:
            cardShape
                .fill(palette.color)
                .frame(width: cardWidth, height: cardHeight)
                .overlay(alignment: .topLeading) {
                    // IC칩
                    RoundedRectangle(cornerRadius: max(1, cardWidth * 0.04), style: .continuous)
                        .fill(palette.onColor.opacity(0.85))
                        .frame(width: cardWidth * 0.24, height: cardHeight * 0.26)
                        .padding(.leading, cardWidth * 0.14)
                        .padding(.top, cardHeight * 0.24)
                }
        case .debit:
            cardShape
                .fill(palette.color)
                .frame(width: cardWidth, height: cardHeight)
                .overlay(alignment: .top) {
                    // 마그네틱 띠
                    Rectangle()
                        .fill(palette.onColor.opacity(0.6))
                        .frame(height: max(1.5, cardHeight * 0.17))
                        .padding(.top, cardHeight * 0.2)
                }
                .clipShape(cardShape)
        }
    }
}

extension PaymentMethodIcon {
    /// 결제수단 이름을 읽어 주는 VoiceOver 문구가 필요할 때: "국민카드, 신용카드"
    static func accessibilityText(for method: PaymentMethod?) -> String {
        guard let method else { return "결제수단 없음" }
        let name = method.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty || name == method.kind.displayName {
            return method.kind.displayName
        }
        return name + ", " + method.kind.displayName
    }
}
