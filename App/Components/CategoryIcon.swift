import SwiftUI

/// 카테고리 아이콘: 옅은 원 안에 카테고리 색의 또렷한 SF Symbol.
/// 색깔 원보다 무엇인지 알려 주는 아이콘이 먼저 보여야 한다 (사용자 요청 2026-12-26).
///
///     CategoryIcon(category: category, kind: entry.kind)          // 목록 40pt 원
///     CategoryIcon(symbol: "cup.and.saucer.fill", color: .brown, size: 52, outline: .roundedSquare)
///     CategoryIcon(symbol: "fork.knife", color: .orange, style: .solid) // 꽉 찬 색 + 흰 아이콘 (고른 칸)
struct CategoryIcon: View {
    enum Outline {
        /// 원
        case circle
        /// 둥근 사각형 (모서리 = 크기의 34%)
        case roundedSquare
    }

    enum Style {
        /// 옅은 색 배경 + 색 아이콘 (기본)
        case soft
        /// 꽉 찬 색 배경 + 흰(밝은 색이면 어두운) 아이콘
        case solid
    }

    private let symbol: String
    private let palette: PaletteColor
    private let size: CGFloat
    private let outline: Outline
    private let style: Style

    init(symbol: String, color: PaletteColor, size: CGFloat = 40, outline: Outline = .circle, style: Style = .soft) {
        self.symbol = symbol
        self.palette = color
        self.size = size
        self.outline = outline
        self.style = style
    }

    /// 카테고리가 없으면 회색 기본 아이콘 (지출: 점 세 개, 수입: 지폐)
    init(category: LedgerCategory?, kind: TransactionKind = .expense, size: CGFloat = 40, outline: Outline = .circle, style: Style = .soft) {
        let fallbackSymbol = kind == .income ? "banknote.fill" : "ellipsis.circle.fill"
        self.init(
            symbol: category?.symbol ?? fallbackSymbol,
            color: category?.color ?? .gray,
            size: size,
            outline: outline,
            style: style
        )
    }

    var body: some View {
        glyph
            .frame(width: size, height: size)
            .background(style == .soft ? palette.softFill : palette.color, in: shape)
            .accessibilityHidden(true)
    }

    private var glyph: some View {
        Image(systemName: glyphName)
            .symbolRenderingMode(.monochrome)
            .font(.system(size: size * 0.48, weight: .semibold))
            // soft: 노랑·민트처럼 밝은 색도 옅은 바탕 위에서 또렷하게 보이는 glyph 색
            .foregroundStyle(style == .soft ? palette.glyph : palette.onColor)
    }

    private var shape: RoundedRectangle {
        switch outline {
        case .circle:
            return RoundedRectangle(cornerRadius: size / 2, style: .circular)
        case .roundedSquare:
            return RoundedRectangle(cornerRadius: size * 0.34, style: .continuous)
        }
    }

    /// 원 안에 "원 모양 심볼"이 겹쳐 보이지 않게, 알려진 몇 개는 원 없는 심볼로 바꾼다.
    private var glyphName: String {
        CategoryIcon.circleFreeSymbols[symbol] ?? symbol
    }

    private static let circleFreeSymbols: [String: String] = [
        "ellipsis.circle.fill": "ellipsis",
        "ellipsis.circle": "ellipsis",
        "arrow.uturn.backward.circle.fill": "arrow.uturn.backward",
        "wonsign.circle.fill": "wonsign",
        "dollarsign.circle.fill": "dollarsign",
        "bitcoinsign.circle.fill": "bitcoinsign",
    ]
}
