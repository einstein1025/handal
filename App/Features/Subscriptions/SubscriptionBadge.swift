import SwiftUI

/// 구독 아이콘: 테두리 없는 연한 색 동그라미에 서비스 로고 (사용자가 보내 준 그림처럼, 2026-12-27).
/// 아직 안 나간 것은 색 대신 점선 동그라미로 그려서 한눈에 갈린다.
/// 아는 서비스가 아니면 카테고리 아이콘을 카테고리 색 동그라미에 넣는다.
///
///     SubscriptionBadge(title: "넷플릭스", category: category, isUpcoming: false, size: 30)
struct SubscriptionBadge: View {
    private let title: String
    private let category: LedgerCategory?
    private let isUpcoming: Bool
    private let size: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    init(title: String, category: LedgerCategory?, isUpcoming: Bool, size: CGFloat) {
        self.title = title
        self.category = category
        self.isUpcoming = isUpcoming
        self.size = size
    }

    var body: some View {
        let mark = Brand.named(in: title).flatMap { BrandIconStore.shared.mark(for: $0.id) }
        ZStack {
            if isUpcoming {
                dashes
            } else {
                Circle().fill(fill(mark))
            }
            if let mark {
                logo(mark)
            } else {
                Image(systemName: CategoryIcon.plainSymbol(category?.symbol ?? "repeat"))
                    .font(.system(size: size * 0.42, weight: .medium))
                    .foregroundStyle((category?.color ?? .gray).glyph)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func logo(_ mark: BrandMark) -> some View {
        if mark.isCutOut {
            Image(uiImage: mark.image)
                .renderingMode(mark.isBlack && colorScheme == .dark ? .template : .original)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .foregroundStyle(Theme.textPrimary)
                .frame(width: size * 0.58, height: size * 0.58)
        } else {
            Image(uiImage: mark.image)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: size * 0.66, height: size * 0.66)
                .clipShape(Circle())
        }
    }

    private func fill(_ mark: BrandMark?) -> Color {
        let isDark = colorScheme == .dark
        guard let mark else {
            return (category?.color ?? .gray).glyph.opacity(isDark ? 0.24 : 0.13)
        }
        if mark.isBlack {
            return Color.primary.opacity(isDark ? 0.14 : 0.07)
        }
        return mark.tint.opacity(isDark ? 0.26 : 0.13)
    }

    /// 끊긴 자리가 고르게 한 바퀴를 똑같이 나눈 점선
    private var dashes: some View {
        let line = max(1.25, size * 0.042)
        let step = CGFloat.pi * (size - line) / 15
        return Circle()
            .strokeBorder(Theme.textTertiary, style: StrokeStyle(lineWidth: line, dash: [step * 0.58, step * 0.42]))
    }
}

extension RecurringMonthItem {
    /// 아직 나가지 않았는지 (오늘 나갈 것 포함)
    func isUpcoming(today: DayKey) -> Bool {
        !isApplied && day >= today
    }
}
