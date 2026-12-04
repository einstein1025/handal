import SwiftUI

/// 색 고르기: 한 줄에 7개씩 동그란 색 견본. 선택된 색은 바깥 링 + 체크 표시.
/// 13가지 PaletteColor 가 375pt 화면의 카드 안에도 두 줄(7 + 6)로 들어간다.
///
///     ColorSwatchPicker(selection: $color)
struct ColorSwatchPicker: View {
    @Binding private var selection: PaletteColor
    private let colors: [PaletteColor]

    private let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    /// - Parameter colors: 보여 줄 색 (기본: 전부)
    init(selection: Binding<PaletteColor>, colors: [PaletteColor] = PaletteColor.allCases) {
        self._selection = selection
        self.colors = colors
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(colors) { color in
                swatch(color)
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func swatch(_ color: PaletteColor) -> some View {
        let isSelected = color == selection
        return Button {
            withAnimation(Theme.quick) {
                selection = color
            }
        } label: {
            ZStack {
                Circle()
                    .strokeBorder(color.color, lineWidth: isSelected ? 2.5 : 0)
                    .frame(width: 36, height: 36)
                Circle()
                    .fill(color.color)
                    .frame(width: isSelected ? 26 : 32, height: isSelected ? 26 : 32)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(color.onColor)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(color.displayName)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
