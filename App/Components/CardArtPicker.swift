import SwiftUI

/// 카드 그림 고르기: 작은 카드들을 옆으로 넘기며 고른다. 맨 끝은 단색(카드 색 그대로).
///
///     CardArtPicker(selection: $art, palette: color, inset: 20)
struct CardArtPicker: View {
    @Binding private var selection: CardArt
    private let palette: PaletteColor
    private let inset: CGFloat

    private let options: [CardArt] = CardArt.pictures + [.plain]

    /// - Parameters:
    ///   - selection: 고른 그림
    ///   - palette: 단색을 골랐을 때의 색
    ///   - inset: 양 끝 여백 (목록은 화면 끝까지 넘어간다)
    init(selection: Binding<CardArt>, palette: PaletteColor, inset: CGFloat = 0) {
        self._selection = selection
        self.palette = palette
        self.inset = inset
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(options, id: \.self) { art in
                        cell(art)
                            .id(art)
                    }
                }
                .padding(.vertical, 5)
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, inset, for: .scrollContent)
            .onAppear {
                proxy.scrollTo(selection, anchor: .center)
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func cell(_ art: CardArt) -> some View {
        let isSelected = art == selection
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return Button {
            selection = art
        } label: {
            VStack(spacing: 7) {
                CardArtView(art: art, palette: palette)
                    .frame(width: 76, height: 48)
                    .clipShape(shape)
                    .overlay {
                        shape.strokeBorder(Color.black.opacity(0.06), lineWidth: 0.5)
                    }
                    .overlay {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Theme.accentStrong, lineWidth: 2.5)
                                .padding(-4)
                        }
                    }
                Text(art.displayName)
                    .font(.caption.weight(isSelected ? .bold : .medium))
                    .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.94))
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityLabel(art.displayName)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
