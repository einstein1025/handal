import SwiftUI

/// 가계부 한 줄의 아이콘.
/// 내용에 아는 가게나 서비스 이름이 있으면 그곳의 진짜 로고(앱스토어에 올라온 것)를 테두리 없는 동그라미에 (사용자 요청 2026-12-27),
/// 없거나 아직 받지 못했으면 카테고리 선 아이콘을 바탕 없이 놓는다. 아직 나가지 않은 것은 점선 동그라미를 두른다.
/// 로고는 색이 진하고 꽉 차서 같은 크기로 두면 선 아이콘보다 훨씬 커 보인다. 그래서 자리보다 조금 작게 그린다 (사용자 요청 2026-12-31).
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

    /// 로고 동그라미의 지름 (자리 크기에 대한 비율). 30pt 자리에 26pt
    static let logoShare: CGFloat = 0.87

    /// - Parameter size: 아이콘이 차지하는 자리의 한 변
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
                DashedCircle(size: disc, lineWidth: max(1.25, disc * 0.042))
            } else if let mark {
                Circle()
                    .fill(fill(mark))
                    .frame(width: disc, height: disc)
            }
            if let mark {
                if mark.style == .logo && !(isUpcoming && isDark && mark.needsPaper) {
                    logo(mark)
                } else {
                    picture(mark)
                }
            } else {
                LineIcon(
                    CategoryIcon.symbol(of: category, kind: kind),
                    color: palette.line,
                    // 점선 동그라미 안에서는 선에 닿지 않게 조금 작게
                    size: isUpcoming ? disc * 0.56 : size * CategoryIcon.glyphRatio
                )
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var isDark: Bool { colorScheme == .dark }

    private var disc: CGFloat { size * LedgerIcon.logoShare }

    private var palette: PaletteColor { category?.color ?? .gray }

    /// 바탕을 뗀 로고
    private func logo(_ mark: BrandMark) -> some View {
        let share = BrandMark.share(of: mark.image.size)
        // 작은 아이콘은 로고가 너무 작아지지 않게 (점선 동그라미 안에서는 선에 닿지 않게 그대로)
        let scale = disc < 30 && !isUpcoming ? disc * 1.15 : disc
        return Image(uiImage: mark.image)
            .renderingMode(mark.isBlack && isDark ? .template : .original)
            .resizable()
            .interpolation(.high)
            .foregroundStyle(Theme.textPrimary)
            .frame(width: scale * share.width, height: scale * share.height)
    }

    /// 동그라미에 꽉 차는 그림 (점선 동그라미 안에서는 조금 작게)
    private func picture(_ mark: BrandMark) -> some View {
        let width = isUpcoming ? disc * 0.7 : disc
        return Image(uiImage: isDark || isUpcoming ? mark.original : mark.image)
            .resizable()
            .interpolation(.high)
            .scaledToFill()
            .frame(width: width, height: width)
            .clipShape(Circle())
    }

    private func fill(_ mark: BrandMark) -> Color {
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
