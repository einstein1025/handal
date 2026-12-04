import SwiftUI

/// 머리카락처럼 얇은 구분선 (`Theme.separator`). 카드 안 목록 행 사이, 카드 안 구역 사이에 쓴다.
/// 시스템 `Divider()`보다 옅고, 화면 픽셀에 딱 맞는 두께라 흐릿하지 않다 (@3x 화면 2px, @2x 화면 1px).
///
///     VStack(spacing: 0) {
///         ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
///             if index > 0 { InsetHairline(leadingInset: Theme.rowTextInset) }
///             TransactionRow(entry: entry, category: …, paymentMethod: …)
///         }
///     }
struct InsetHairline: View {
    private let leadingInset: CGFloat
    private let trailingInset: CGFloat
    private let color: Color

    @Environment(\.displayScale) private var displayScale

    /// - Parameters:
    ///   - leadingInset: 왼쪽에서 비울 길이 (TransactionRow 글자에 맞추려면 `Theme.rowTextInset`)
    ///   - trailingInset: 오른쪽에서 비울 길이
    ///   - color: 선 색 (기본 `Theme.separator`)
    init(leadingInset: CGFloat = 0, trailingInset: CGFloat = 0, color: Color = Theme.separator) {
        self.leadingInset = leadingInset
        self.trailingInset = trailingInset
        self.color = color
    }

    private var thickness: CGFloat {
        let scale = max(displayScale, 1)
        return scale >= 3 ? 2 / scale : 1 / scale
    }

    var body: some View {
        Rectangle()
            .fill(color)
            .frame(height: thickness)
            .padding(.leading, leadingInset)
            .padding(.trailing, trailingInset)
            .accessibilityHidden(true)
    }
}
