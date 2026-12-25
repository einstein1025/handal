import SwiftUI

/// 카테고리 아이콘 고르기: 한 줄에 6개씩 격자. 그림이 있는 아이콘(`CategoryIcon.pictures`)은 그림으로 보여 준다.
/// 그림은 옅은 tint 바탕 + 테두리로 고른 표시를 하고, 나머지 선택된 칸은 tint 로 꽉 차고 아이콘이 `glyphColor`(기본 흰색)로 바뀐다.
/// 지금 고른 심볼이 목록에 없으면(예전 데이터) 맨 앞에 함께 보여 준다.
/// VoiceOver 는 아이콘마다 한국어 이름("커피", "버스")을 읽는다.
///
///     SymbolPicker(selection: $symbol, palette: color)          // 팔레트 색 (권장)
///     SymbolPicker(selection: $symbol, tint: color.color, glyphColor: color.onColor)
struct SymbolPicker: View {
    @Binding private var selection: String
    private let tint: Color
    private let glyphColor: Color
    private let symbols: [String]

    private let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 8), count: 6)

    init(
        selection: Binding<String>,
        tint: Color = Theme.accentDeep,
        glyphColor: Color = .white,
        symbols: [String] = SymbolPicker.defaultSymbols
    ) {
        self._selection = selection
        self.tint = tint
        self.glyphColor = glyphColor
        self.symbols = symbols
    }

    /// 팔레트 색 버전: 선택된 칸은 그 색으로 꽉 차고, 아이콘은 그 위에서 잘 보이는 색(노랑·민트는 어둡게)
    init(selection: Binding<String>, palette: PaletteColor, symbols: [String] = SymbolPicker.defaultSymbols) {
        self.init(selection: selection, tint: palette.color, glyphColor: palette.onColor, symbols: symbols)
    }

    /// iOS 17 에 모두 있는 SF Symbol 54개 (기본 카테고리 심볼 19개 포함). 6열 × 9줄.
    static let defaultSymbols: [String] = [
        // 식비·카페
        "fork.knife",
        "cup.and.saucer.fill",
        "takeoutbag.and.cup.and.straw.fill",
        "mug.fill",
        "birthday.cake.fill",
        // 쇼핑
        "cart.fill",
        "bag.fill",
        "basket.fill",
        "shippingbox.fill",
        "tshirt.fill",
        // 교통·여행
        "bus.fill",
        "tram.fill",
        "car.fill",
        "fuelpump.fill",
        "bicycle",
        "airplane",
        "globe.asia.australia.fill",
        // 생활·주거·공과금
        "house.fill",
        "bed.double.fill",
        "lightbulb.fill",
        "bolt.fill",
        "drop.fill",
        "flame.fill",
        "wrench.and.screwdriver.fill",
        // 구독·통신·디지털
        "play.rectangle.fill",
        "tv.fill",
        "music.note",
        "iphone",
        "laptopcomputer",
        "wifi",
        "gamecontroller.fill",
        // 의료·미용·운동
        "cross.case.fill",
        "pills.fill",
        "scissors",
        "sparkles",
        "figure.run",
        "dumbbell.fill",
        // 문화·교육
        "ticket.fill",
        "film.fill",
        "book.fill",
        "graduationcap.fill",
        // 선물·사람·반려동물·자연
        "gift.fill",
        "heart.fill",
        "person.2.fill",
        "pawprint.fill",
        "leaf.fill",
        // 돈
        "banknote.fill",
        "creditcard.fill",
        "wonsign.circle.fill",
        "building.columns.fill",
        "briefcase.fill",
        "percent",
        "arrow.uturn.backward.circle.fill",
        // 기타
        "ellipsis.circle.fill",
    ]

    /// VoiceOver 용 한국어 이름
    private static let spokenNames: [String: String] = [
        "fork.knife": "식사",
        "cup.and.saucer.fill": "커피",
        "takeoutbag.and.cup.and.straw.fill": "포장 음식",
        "mug.fill": "머그컵",
        "birthday.cake.fill": "케이크",
        "cart.fill": "장보기",
        "bag.fill": "쇼핑백",
        "basket.fill": "바구니",
        "shippingbox.fill": "택배",
        "tshirt.fill": "옷",
        "bus.fill": "버스",
        "tram.fill": "지하철",
        "car.fill": "자동차",
        "fuelpump.fill": "주유",
        "bicycle": "자전거",
        "airplane": "비행기",
        "globe.asia.australia.fill": "지구본",
        "house.fill": "집",
        "bed.double.fill": "침대",
        "lightbulb.fill": "전구",
        "bolt.fill": "전기",
        "drop.fill": "물방울",
        "flame.fill": "불꽃",
        "wrench.and.screwdriver.fill": "공구",
        "play.rectangle.fill": "동영상",
        "tv.fill": "텔레비전",
        "music.note": "음악",
        "iphone": "휴대폰",
        "laptopcomputer": "노트북",
        "wifi": "와이파이",
        "gamecontroller.fill": "게임",
        "cross.case.fill": "구급상자",
        "pills.fill": "약",
        "scissors": "가위",
        "sparkles": "반짝임",
        "figure.run": "달리기",
        "dumbbell.fill": "운동",
        "ticket.fill": "티켓",
        "film.fill": "영화",
        "book.fill": "책",
        "graduationcap.fill": "학사모",
        "gift.fill": "선물",
        "heart.fill": "하트",
        "person.2.fill": "사람들",
        "pawprint.fill": "반려동물",
        "leaf.fill": "나뭇잎",
        "banknote.fill": "지폐",
        "creditcard.fill": "카드",
        "wonsign.circle.fill": "원화",
        "building.columns.fill": "은행",
        "briefcase.fill": "서류 가방",
        "percent": "퍼센트",
        "arrow.uturn.backward.circle.fill": "환급",
        "ellipsis.circle.fill": "기타",
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(displayedSymbols, id: \.self) { symbol in
                cell(symbol)
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }

    private var displayedSymbols: [String] {
        if selection.isEmpty || symbols.contains(selection) {
            return symbols
        }
        return [selection] + symbols
    }

    private func cell(_ symbol: String) -> some View {
        let isSelected = symbol == selection
        return Button {
            withAnimation(Theme.quick) {
                selection = symbol
            }
        } label: {
            glyph(symbol, isSelected: isSelected)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(
                    cellFill(symbol, isSelected: isSelected),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .overlay {
                    if isSelected && CategoryIcon.pictures[symbol] != nil {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(tint, lineWidth: 2.5)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Self.spokenNames[symbol] ?? "아이콘")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func glyph(_ symbol: String, isSelected: Bool) -> some View {
        if let picture = CategoryIcon.pictures[symbol] {
            Image(picture)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 34, height: 34)
        } else {
            Image(systemName: symbol)
                .symbolRenderingMode(.monochrome)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(isSelected ? glyphColor : Theme.textSecondary)
        }
    }

    private func cellFill(_ symbol: String, isSelected: Bool) -> Color {
        guard isSelected else { return Theme.elevated }
        return CategoryIcon.pictures[symbol] == nil ? tint : tint.opacity(0.18)
    }
}
