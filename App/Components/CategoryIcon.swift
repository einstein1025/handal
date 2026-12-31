import SwiftUI

/// 카테고리 아이콘: 카테고리 색의 선 아이콘. 바탕 동그라미는 고른 칸에만 깐다 (사용자가 준 시안 v4.3, 2026-12-29).
/// 가계부 내역의 `LedgerIcon` 과 그림 크기가 똑같다.
///
///     CategoryIcon(category: category, kind: entry.kind)          // 30pt 자리에 20pt 그림
///     CategoryIcon(symbol: "cup.and.saucer.fill", color: .brown, size: 52)
///     CategoryIcon(category: category, style: .selected)          // 옅은 동그라미 위 (고른 칸)
struct CategoryIcon: View {
    enum Style {
        /// 선 아이콘만 (기본)
        case line
        /// 옅은 카테고리 색 동그라미 + 선 아이콘
        case selected
    }

    private let symbol: String
    private let palette: PaletteColor
    private let size: CGFloat
    private let style: Style

    /// - Parameter size: 아이콘이 차지하는 자리의 한 변. 그림은 그 2/3 크기다
    init(symbol: String, color: PaletteColor, size: CGFloat = Theme.rowIconSize, style: Style = .line) {
        self.symbol = symbol
        self.palette = color
        self.size = size
        self.style = style
    }

    /// 카테고리가 없으면 회색 기본 아이콘 (지출: 점 세 개, 수입: 지폐)
    init(category: LedgerCategory?, kind: TransactionKind = .expense, size: CGFloat = Theme.rowIconSize, style: Style = .line) {
        self.init(
            symbol: CategoryIcon.symbol(of: category, kind: kind),
            color: category?.color ?? .gray,
            size: size,
            style: style
        )
    }

    /// 그림 크기 (자리 크기에 대한 비율). 30pt 자리에 20pt
    static let glyphRatio: CGFloat = 2.0 / 3.0

    var body: some View {
        LineIcon(symbol, color: palette.line, size: size * CategoryIcon.glyphRatio * (style == .selected ? 0.9 : 1))
            .frame(width: size, height: size)
            .background(palette.slice.opacity(style == .selected ? 0.5 : 0), in: Circle())
            .accessibilityHidden(true)
    }

    /// 카테고리의 심볼. 카테고리가 없으면 기본 심볼 (지출: 점 세 개, 수입: 지폐)
    static func symbol(of category: LedgerCategory?, kind: TransactionKind) -> String {
        category?.symbol ?? (kind == .income ? "banknote.fill" : "ellipsis.circle.fill")
    }
}
