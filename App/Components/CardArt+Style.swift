import SwiftUI

extension CardArt {
    /// 그림 파일 이름 (단색은 nil)
    var assetName: String? {
        switch self {
        case .sunset: return "CardSunset"
        case .moon: return "CardMoon"
        case .blossom: return "CardBlossom"
        case .sea: return "CardSea"
        case .meadow: return "CardMeadow"
        case .aurora: return "CardAurora"
        case .snow: return "CardSnow"
        case .cash: return "CardCash"
        case .plain: return nil
        }
    }

    var displayName: String {
        switch self {
        case .sunset: return "노을"
        case .moon: return "달밤"
        case .blossom: return "벚꽃"
        case .sea: return "바다"
        case .meadow: return "들판"
        case .aurora: return "오로라"
        case .snow: return "눈마을"
        case .cash: return "지폐"
        case .plain: return "단색"
        }
    }

    /// 내역 줄의 작은 표시, 비율 막대, 작은 그래프에 쓰는 그림의 대표 색 (단색은 nil)
    var markColor: Color? {
        switch self {
        case .sunset: return Color.dynamic(light: "#E0703A", dark: "#F08A55")
        case .moon: return Color.dynamic(light: "#4A57A8", dark: "#8390E2")
        case .blossom: return Color.dynamic(light: "#D76D9C", dark: "#EE8DB6")
        case .sea: return Color.dynamic(light: "#2A9AA3", dark: "#4DBBC3")
        case .meadow: return Color.dynamic(light: "#6F9F45", dark: "#94C468")
        case .aurora: return Color.dynamic(light: "#7A5BC0", dark: "#A88BEA")
        case .snow: return Color.dynamic(light: "#4F8FCC", dark: "#76B0E8")
        case .cash: return Color.dynamic(light: "#3F9A70", dark: "#62BE93")
        case .plain: return nil
        }
    }

    /// 카드 아래쪽 흰 글자가 읽히게 까는 어두운 막의 진하기. 아래가 밝은 그림일수록 진하다.
    fileprivate var bottomShade: Double {
        switch self {
        case .sunset, .moon, .aurora: return 0.28
        case .blossom, .meadow, .cash: return 0.5
        case .sea: return 0.62
        case .snow: return 0.66
        case .plain: return 0
        }
    }
}

extension PaymentMethod {
    /// 이 결제수단을 나타내는 색 (그림의 대표 색, 단색 카드는 카드 색)
    var markColor: Color { shownArt.markColor ?? color.color }
}

/// 카드 앞면 그림 한 장. 주어진 자리를 가로로 꽉 채우고, 남는 아래쪽은 잘린다.
/// 모서리는 쓰는 쪽에서 둥글게 자른다.
struct CardArtView: View {
    private let art: CardArt
    private let palette: PaletteColor
    private let showsBottomShade: Bool

    /// - Parameters:
    ///   - art: 그림
    ///   - palette: 단색 카드의 색
    ///   - showsBottomShade: 아래쪽에 흰 글자를 올릴 때 어두운 막을 깐다
    init(art: CardArt, palette: PaletteColor, showsBottomShade: Bool = false) {
        self.art = art
        self.palette = palette
        self.showsBottomShade = showsBottomShade
    }

    init(method: PaymentMethod?, showsBottomShade: Bool = false) {
        self.init(
            art: method?.shownArt ?? .plain,
            palette: method?.color ?? .gray,
            showsBottomShade: showsBottomShade
        )
    }

    var body: some View {
        Color.clear
            .overlay(alignment: .top) {
                picture
            }
            .overlay {
                if showsBottomShade && art.bottomShade > 0 {
                    LinearGradient(
                        stops: [
                            Gradient.Stop(color: Color.black.opacity(0), location: 0.42),
                            Gradient.Stop(color: Color.black.opacity(art.bottomShade), location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var picture: some View {
        if let name = art.assetName {
            Image(name)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
        } else {
            palette.solidFill
                .overlay(alignment: .topTrailing) {
                    Circle()
                        .fill(Color.white.opacity(0.12))
                        .frame(width: 200, height: 200)
                        .offset(x: 70, y: -110)
                }
                .overlay(alignment: .topTrailing) {
                    Circle()
                        .fill(Color.white.opacity(0.08))
                        .frame(width: 140, height: 140)
                        .offset(x: 30, y: 60)
                }
        }
    }

    /// 그림 위 글자색. 그림은 모두 위쪽이 진해서 흰색, 단색은 카드 색에 맞춘다.
    static func ink(for art: CardArt, palette: PaletteColor) -> Color {
        art == .plain ? palette.onSolid : Color.white
    }
}
