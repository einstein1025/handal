import SwiftUI

/// 결제수단 아이콘: 카드 앞면을 그대로 줄인 작은 세로 카드 (현금은 지폐). 결제수단이 없으면 회색 빈 카드.
///
///     PaymentMethodIcon(method: method)            // 높이 28pt 카드
///     PaymentMethodIcon(method: method, size: 42)
struct PaymentMethodIcon: View {
    private let method: PaymentMethod?
    private let size: CGFloat

    /// - Parameter size: 카드의 세로 길이
    init(method: PaymentMethod?, size: CGFloat = 28) {
        self.method = method
        self.size = size
    }

    private var cardWidth: CGFloat { (size * CardPrint.aspectRatio).rounded() }

    var body: some View {
        card
            .frame(width: cardWidth, height: size)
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
