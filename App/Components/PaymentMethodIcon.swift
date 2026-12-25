import SwiftUI

/// 결제수단 아이콘: 카드 그림을 그대로 줄인 작은 카드. 신용·체크카드는 금색 칩이 있고, 현금은 지폐 모양.
/// 결제수단이 없으면 회색 빈 카드.
///
///     PaymentMethodIcon(method: method)                         // 가로 28pt 카드
///     PaymentMethodIcon(method: method, size: 40, framed: true) // 목록 줄 (정사각형 자리 40pt 가운데에 카드)
struct PaymentMethodIcon: View {
    private let method: PaymentMethod?
    private let size: CGFloat
    private let framed: Bool

    /// - Parameters:
    ///   - size: 카드의 가로 길이
    ///   - framed: 카테고리 아이콘과 나란히 놓이게 세로도 size 만큼 자리를 차지할지
    init(method: PaymentMethod?, size: CGFloat = 28, framed: Bool = false) {
        self.method = method
        self.size = size
        self.framed = framed
    }

    var body: some View {
        miniCard
            .frame(width: size, height: framed ? size : cardHeight)
            .accessibilityHidden(true)
    }

    private var cardHeight: CGFloat { (size * 0.66).rounded() }

    private var isCash: Bool { method?.isCash ?? false }

    /// 지폐는 모서리가 덜 둥글다
    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: max(2, size * (isCash ? 0.08 : 0.16)), style: .continuous)
    }

    private var miniCard: some View {
        cardFill
            .frame(width: size, height: cardHeight)
            .overlay(alignment: .topLeading) {
                if let method, method.kind.isCard {
                    CardChip()
                        .frame(width: size * 0.22, height: size * 0.16)
                        .padding(.leading, size * 0.12)
                        .padding(.top, size * 0.14)
                }
            }
            .clipShape(shape)
            .overlay {
                shape
                    .strokeBorder(Color.black.opacity(0.08), lineWidth: 0.5)
            }
    }

    /// 단색 카드의 큰 원 장식은 작은 카드에서 색만 흐리게 만들어서 뺀다
    @ViewBuilder
    private var cardFill: some View {
        if let method, method.shownArt == .plain {
            method.color.solidFill
        } else if let method {
            CardArtView(method: method)
        } else {
            Theme.track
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
