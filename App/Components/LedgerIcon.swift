import SwiftUI

/// 가계부 한 줄의 아이콘: 내용에 아는 가게나 서비스 이름이 있으면 그곳의 진짜 아이콘(앱스토어에 올라온 것),
/// 없거나 아직 받지 못했으면 카테고리 아이콘 (사용자 요청 2026-12-26).
///
///     LedgerIcon(title: entry.title, category: category, kind: entry.kind)
struct LedgerIcon: View {
    private let title: String
    private let category: LedgerCategory?
    private let kind: TransactionKind
    private let size: CGFloat

    init(title: String, category: LedgerCategory?, kind: TransactionKind = .expense, size: CGFloat = 40) {
        self.title = title
        self.category = category
        self.kind = kind
        self.size = size
    }

    var body: some View {
        if let brand = Brand.named(in: title), let image = BrandIconStore.shared.images[brand.id] {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(shape)
                .overlay {
                    // 흰색·검은색 아이콘이 화면 바탕에 묻히지 않게. 색 있는 아이콘에는 거의 안 보이게 옅다
                    shape.strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
                }
                .accessibilityHidden(true)
        } else {
            CategoryIcon(category: category, kind: kind, size: size)
        }
    }

    /// `CategoryIcon` 과 같은 모서리 (목록에서 줄이 맞게)
    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: size * CategoryIcon.cornerRatio, style: .continuous)
    }
}
