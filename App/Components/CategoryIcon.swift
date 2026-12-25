import SwiftUI

/// 카테고리 아이콘: 옅은 색 둥근 사각형(또는 원) 안에 작은 그림(밥그릇, 커피, 버스 …).
/// 그림이 없는 아이콘은 같은 바탕 위에 SF Symbol 로 보여 준다.
///
///     CategoryIcon(category: category, kind: entry.kind)          // 목록 40pt
///     CategoryIcon(symbol: "cup.and.saucer.fill", color: .brown, size: 52, outline: .roundedSquare)
///     CategoryIcon(symbol: "fork.knife", color: .orange, style: .solid) // 꽉 찬 색 + 흰 아이콘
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

    init(symbol: String, color: PaletteColor, size: CGFloat = 40, outline: Outline = .roundedSquare, style: Style = .soft) {
        self.symbol = symbol
        self.palette = color
        self.size = size
        self.outline = outline
        self.style = style
    }

    /// 카테고리가 없으면 회색 기본 아이콘 (지출: 점 세 개, 수입: 지폐)
    init(category: LedgerCategory?, kind: TransactionKind = .expense, size: CGFloat = 40, outline: Outline = .roundedSquare, style: Style = .soft) {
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

    @ViewBuilder
    private var glyph: some View {
        if let picture = CategoryIcon.pictures[symbol] {
            Image(picture)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size * 0.76, height: size * 0.76)
        } else {
            Image(systemName: glyphName)
                .symbolRenderingMode(.monochrome)
                .font(.system(size: size * 0.44, weight: .semibold))
                // soft: 노랑·민트처럼 밝은 색도 옅은 바탕 위에서 또렷하게 보이는 glyph 색
                .foregroundStyle(style == .soft ? palette.glyph : palette.onColor)
        }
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

    /// SF Symbol 이름 → 그림 이름 (`Assets.xcassets/Pictures`).
    /// 아이콘 고르기에서 같은 그림이 두 번 나오지 않게 하나씩만 짝짓는다.
    static let pictures: [String: String] = [
        "fork.knife": "PicBowl",
        "cup.and.saucer.fill": "PicCoffee",
        "bag.fill": "PicBag",
        "cart.fill": "PicCart",
        "bus.fill": "PicBus",
        "airplane": "PicPlane",
        "house.fill": "PicHouse",
        "play.rectangle.fill": "PicPlay",
        "iphone": "PicPhone",
        "cross.case.fill": "PicClinic",
        "ticket.fill": "PicTicket",
        "book.fill": "PicBook",
        "gift.fill": "PicGift",
        "heart.fill": "PicHeart",
        "banknote.fill": "PicBill",
        "briefcase.fill": "PicCase",
        "sparkles": "PicSparkle",
        "creditcard.fill": "PicCard",
        "wonsign.circle.fill": "PicMoneyBag",
        "gamecontroller.fill": "PicGame",
        "leaf.fill": "PicLeaf",
    ]
}
