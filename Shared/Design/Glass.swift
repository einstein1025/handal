import SwiftUI

// MARK: - Floating surface (Liquid Glass with fallback)

extension View {
    /// 화면 위에 떠 있는 요소(토스트, + 버튼, 하단 버튼 바, 떠 있는 칩)의 배경.
    ///
    /// - iOS 26 + Xcode 26 툴체인: Liquid Glass. 터치에 반응한다(`interactive`).
    ///   `tint`를 주면 그 색이 비치는 유리가 된다 (예: 강조색 + 버튼).
    /// - 그 밖의 환경: `tint`가 없으면 `.regularMaterial` + 머리카락 테두리 + 아주 옅은 그림자,
    ///   `tint`가 있으면 그 색의 단색 면 + 같은 색의 옅은 그림자.
    ///
    /// 배경만 그린다. 안쪽 여백과 크기는 호출하는 쪽에서 먼저 정한다.
    /// 이 프로젝트에서 `glassEffect`는 이 함수 안에서만 쓴다.
    ///
    ///     Text("저장했어요")
    ///         .padding(.horizontal, 20)
    ///         .padding(.vertical, 14)
    ///         .floatingSurface(in: Capsule())
    ///
    ///     Image(systemName: "plus")
    ///         .frame(width: 58, height: 58)
    ///         .floatingSurface(in: Circle(), tint: Theme.accent)
    func floatingSurface<S: Shape>(in shape: S, tint: Color? = nil) -> some View {
        modifier(FloatingSurfaceModifier(shape: shape, tint: tint))
    }
}

private struct FloatingSurfaceModifier<S: Shape>: ViewModifier {
    let shape: S
    let tint: Color?

    // 위젯 확장(WIDGET_EXTENSION)에서는 Liquid Glass 를 쓰지 않는다 (확장에서의 가용성이 불확실해서).
    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2) && !WIDGET_EXTENSION
        if #available(iOS 26.0, *) {
            liquidGlass(content)
        } else {
            fallback(content)
        }
        #else
        fallback(content)
        #endif
    }

    #if compiler(>=6.2) && !WIDGET_EXTENSION
    @available(iOS 26.0, *)
    @ViewBuilder
    private func liquidGlass(_ content: Content) -> some View {
        if let tint {
            content.glassEffect(.regular.tint(tint).interactive(), in: shape)
        } else {
            content.glassEffect(.regular.interactive(), in: shape)
        }
    }
    #endif

    @ViewBuilder
    private func fallback(_ content: Content) -> some View {
        if let tint {
            content
                .background {
                    shape
                        .fill(tint)
                        .shadow(color: tint.opacity(0.30), radius: 10, x: 0, y: 5)
                }
                .contentShape(shape)
        } else {
            content
                .background {
                    shape
                        .fill(.regularMaterial)
                        .shadow(color: Theme.floatingShadow, radius: 16, x: 0, y: 6)
                }
                .overlay {
                    shape
                        .stroke(Theme.floatingStroke, lineWidth: 0.5)
                        .allowsHitTesting(false)
                }
                .contentShape(shape)
        }
    }
}
