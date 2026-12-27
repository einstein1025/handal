import SwiftUI

/// 가계부 한 줄의 아이콘: 테두리 없는 동그라미 (사용자 요청 2026-12-27).
/// 내용에 아는 가게나 서비스 이름이 있으면 그곳의 진짜 로고(앱스토어에 올라온 것)를, 없거나 아직 받지 못했으면
/// 카테고리 심볼을 연한 카테고리 색 위에 놓는다. 아직 나가지 않은 것은 색 대신 점선 동그라미다.
///
///     LedgerIcon(title: entry.title, category: category, kind: entry.kind)
///     LedgerIcon(title: "넷플릭스", category: category, size: 32, isUpcoming: true)
struct LedgerIcon: View {
    private let title: String
    private let category: LedgerCategory?
    private let kind: TransactionKind
    private let size: CGFloat
    private let isUpcoming: Bool

    @Environment(\.colorScheme) private var colorScheme

    init(
        title: String,
        category: LedgerCategory?,
        kind: TransactionKind = .expense,
        size: CGFloat = Theme.rowIconSize,
        isUpcoming: Bool = false
    ) {
        self.title = title
        self.category = category
        self.kind = kind
        self.size = size
        self.isUpcoming = isUpcoming
    }

    var body: some View {
        let mark = Brand.named(in: title).flatMap { BrandIconStore.shared.mark(for: $0.id) }
        ZStack {
            if isUpcoming {
                DashedCircle(size: size, lineWidth: max(1.25, size * 0.042))
            } else {
                Circle().fill(fill(mark))
            }
            if let mark {
                if mark.style == .logo && !(isUpcoming && isDark && mark.needsPaper) {
                    logo(mark)
                } else {
                    picture(mark)
                }
            } else {
                Image(systemName: CategoryIcon.symbol(of: category, kind: kind))
                    .symbolRenderingMode(.monochrome)
                    .font(.system(size: size * CategoryIcon.symbolRatio, weight: .medium))
                    .foregroundStyle(palette.glyph)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var isDark: Bool { colorScheme == .dark }

    private var palette: PaletteColor { category?.color ?? .gray }

    /// 바탕을 뗀 로고
    private func logo(_ mark: BrandMark) -> some View {
        let share = BrandMark.share(of: mark.image.size)
        // 작은 아이콘은 로고가 너무 작아지지 않게 (점선 동그라미 안에서는 선에 닿지 않게 그대로)
        let scale = size < 30 && !isUpcoming ? size * 1.15 : size
        return Image(uiImage: mark.image)
            .renderingMode(mark.isBlack && isDark ? .template : .original)
            .resizable()
            .interpolation(.high)
            .foregroundStyle(Theme.textPrimary)
            .frame(width: scale * share.width, height: scale * share.height)
    }

    /// 동그라미에 꽉 차는 그림 (점선 동그라미 안에서는 조금 작게)
    private func picture(_ mark: BrandMark) -> some View {
        let width = isUpcoming ? size * 0.7 : size
        return Image(uiImage: isDark || isUpcoming ? mark.original : mark.image)
            .resizable()
            .interpolation(.high)
            .scaledToFill()
            .frame(width: width, height: width)
            .clipShape(Circle())
    }

    private func fill(_ mark: BrandMark?) -> Color {
        guard let mark else { return palette.iconFill }
        if isDark && mark.needsPaper { return .white }
        if mark.isBlack { return Color.primary.opacity(isDark ? 0.14 : 0.07) }
        return mark.tint.opacity(isDark ? 0.26 : 0.13)
    }
}

/// 점선 동그라미. 한 바퀴를 똑같이 나눠서 끊긴 자리가 고르다.
struct DashedCircle: View {
    let size: CGFloat
    let lineWidth: CGFloat
    var dashCount = 15

    var body: some View {
        let step = CGFloat.pi * (size - lineWidth) / CGFloat(dashCount)
        Circle()
            .strokeBorder(Theme.textTertiary, style: StrokeStyle(lineWidth: lineWidth, dash: [step * 0.58, step * 0.42]))
            .frame(width: size, height: size)
    }
}
