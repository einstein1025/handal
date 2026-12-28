import SwiftUI

/// 색 고르기: 한 줄에 7개씩 동그란 색 견본. 선택된 색은 바깥 링 + 체크 표시.
/// 13가지 PaletteColor 가 375pt 화면의 카드 안에도 두 줄(7 + 6)로 들어간다.
///
///     ColorSwatchPicker(selection: $color)
///     ColorSwatchPicker(selection: $color, layout: .strip(inset: 20))   // 옆으로 넘기는 한 줄
struct ColorSwatchPicker: View {
    enum Layout {
        /// 한 줄에 7개씩 두 줄
        case grid
        /// 옆으로 넘기는 한 줄. 끝에 걸친 색이 반쯤 보여서 더 있다는 것을 알 수 있다. inset = 양 끝 여백
        case strip(inset: CGFloat)
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding private var selection: PaletteColor
    private let layout: Layout
    private let colors: [PaletteColor]

    private let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    /// - Parameter colors: 보여 줄 색 (기본: 전부)
    init(selection: Binding<PaletteColor>, layout: Layout = .grid, colors: [PaletteColor] = PaletteColor.allCases) {
        self._selection = selection
        self.layout = layout
        self.colors = colors
    }

    var body: some View {
        Group {
            switch layout {
            case .grid:
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(colors) { color in
                        swatch(color)
                    }
                }
            case .strip(let inset):
                strip(inset: inset)
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func strip(inset: CGFloat) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(colors) { color in
                        swatch(color)
                            .frame(width: 39)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, inset, for: .scrollContent)
            // 고른 색이 처음부터 보이게
            .onAppear {
                proxy.scrollTo(selection.id, anchor: .center)
            }
        }
    }

    private func swatch(_ color: PaletteColor) -> some View {
        let isSelected = color == selection
        return Button {
            // 바깥 링이 튕기며 자리를 잡는다
            withAnimation(reduceMotion ? nil : Motion.bounce) {
                selection = color
            }
        } label: {
            ZStack {
                Circle()
                    .strokeBorder(color.color, lineWidth: isSelected ? 2.5 : 0)
                    .frame(width: 33, height: 33)
                Circle()
                    .fill(color.color)
                    .frame(width: isSelected ? 24 : 28, height: isSelected ? 24 : 28)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(color.onColor)
                        .transition(.popIn())
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.86))
        .accessibilityLabel(color.displayName)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
