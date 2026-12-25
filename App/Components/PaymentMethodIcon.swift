import SwiftUI

/// 결제수단 아이콘: 카드 앞면을 그대로 줄인 작은 세로 카드. 결제수단이 없으면 회색 빈 카드.
///
///     PaymentMethodIcon(method: method)                         // 높이 28pt 카드
///     PaymentMethodIcon(method: method, size: 44, framed: true) // 목록 줄 (정사각형 자리 44pt 가운데에 카드)
struct PaymentMethodIcon: View {
    private let method: PaymentMethod?
    private let size: CGFloat
    private let framed: Bool

    /// - Parameters:
    ///   - size: 카드의 세로 길이
    ///   - framed: 카테고리 아이콘과 나란히 놓이게 가로도 size 만큼 자리를 차지할지
    init(method: PaymentMethod?, size: CGFloat = 28, framed: Bool = false) {
        self.method = method
        self.size = size
        self.framed = framed
    }

    private var cardWidth: CGFloat { (size * CardPrint.aspectRatio).rounded() }

    var body: some View {
        card
            .frame(width: cardWidth, height: size)
            .frame(width: framed ? size : cardWidth, height: size)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var card: some View {
        if let method {
            PaymentCardFace(method: method)
        } else {
            CardOutline().fill(Theme.track)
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
