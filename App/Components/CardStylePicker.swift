import SwiftUI

/// 카드 꾸미기: 무늬(작은 카드들을 옆으로 넘기며 고른다)와 색. 고르면 작은 카드들도 그 색으로 바뀐다.
///
///     CardStylePicker(art: $art, color: $color, name: name, inset: 20)
struct CardStylePicker: View {
    @Binding private var art: CardArt
    @Binding private var color: PaletteColor
    private let name: String
    private let inset: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - art: 고른 무늬
    ///   - color: 고른 색
    ///   - name: 카드 이름 ("글자" 무늬에 첫 글자를 쓴다)
    ///   - inset: 양 끝 여백 (무늬 줄은 화면 끝까지 넘어간다)
    init(art: Binding<CardArt>, color: Binding<PaletteColor>, name: String, inset: CGFloat) {
        self._art = art
        self._color = color
        self.name = name
        self.inset = inset
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            artStrip
            colorGrid
                .padding(.horizontal, inset)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    // MARK: Pattern

    private var artStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(CardArt.choices, id: \.self) { choice in
                        artCell(choice)
                            .id(choice)
                    }
                }
                .padding(.vertical, 5)
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, inset, for: .scrollContent)
            .onAppear {
                proxy.scrollTo(art, anchor: .center)
            }
        }
        .sensoryFeedback(.selection, trigger: art)
    }

    private func artCell(_ choice: CardArt) -> some View {
        let isSelected = choice == art
        return Button {
            art = choice
        } label: {
            VStack(spacing: 8) {
                PaymentCardFace(name: name, kind: .credit, color: color, art: choice)
                    .frame(width: 50)
                    .overlay {
                        // 고른 테두리가 바깥에서 좁혀 들며 자리를 잡는다
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Theme.textPrimary, lineWidth: 2)
                            .padding(-4)
                            .scaleEffect(isSelected || reduceMotion ? 1 : 1.14)
                            .opacity(isSelected ? 1 : 0)
                            .animation(Motion.bounce, value: isSelected)
                    }
                Text(choice.displayName)
                    .font(.caption.weight(isSelected ? .bold : .medium))
                    .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.94))
        .accessibilityLabel(choice.displayName + " 무늬")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: Color

    private let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    private var colorGrid: some View {
        LazyVGrid(columns: columns, spacing: 4) {
            ForEach(PaletteColor.allCases) { choice in
                colorCell(choice)
            }
        }
        .sensoryFeedback(.selection, trigger: color)
    }

    private func colorCell(_ choice: PaletteColor) -> some View {
        let isSelected = choice == color
        let inks = choice.cardInks
        return Button {
            color = choice
        } label: {
            Circle()
                .fill(Color(hex: inks.base))
                .overlay {
                    Circle().stroke(Theme.textPrimary.opacity(0.12), lineWidth: 0.5)
                }
                .overlay {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(inks.isLight ? Theme.textOnAccent : Color.white)
                        .scaleEffect(isSelected || reduceMotion ? 1 : 0.4)
                        .opacity(isSelected ? 1 : 0)
                        .animation(Motion.bounce, value: isSelected)
                }
                .frame(width: 28, height: 28)
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.9))
        .accessibilityLabel(choice.displayName)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
