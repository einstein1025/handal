import SwiftUI

extension View {
    /// `store.toast` 를 화면 아래에 띄운다 ("저장했어요", "삭제했어요 · 되돌리기").
    ///
    /// - RootView 는 탭 화면마다 + 버튼 위로 올려서 쓴다.
    /// - 그 자리에서 저장·삭제하는 시트(하루 상세, 검색, 편집 시트를 다시 띄우는 화면)도 붙인다.
    ///   RootView 의 토스트는 시트 뒤에 가려지기 때문.
    /// - 토스트가 없을 때는 아무것도 그리지 않아 아래 화면의 터치를 막지 않는다.
    /// - 아래로 밀면 닫히고, 되돌리기가 없는 토스트는 눌러도 닫힌다. 자동으로 닫는 것은 저장소가 한다.
    ///
    ///     DayDetailContent(...)
    ///         .toastOverlay()
    func toastOverlay(bottomPadding: CGFloat = 12) -> some View {
        modifier(ShellToastOverlayModifier(bottomPadding: bottomPadding))
    }
}

private struct ShellToastOverlayModifier: ViewModifier {
    let bottomPadding: CGFloat

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                ShellToastHost(bottomPadding: bottomPadding)
            }
    }
}

private struct ShellToastHost: View {
    @Environment(AppStore.self) private var store

    let bottomPadding: CGFloat

    /// 아래로 미는 동안의 이동 거리
    @State private var dragOffset: CGFloat = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            if let toast = store.toast {
                toastCard(toast)
                    .id(toast.id)
                    .transition(ToastView.transition)
            }
        }
        .padding(.bottom, bottomPadding)
        .animation(Theme.snappy, value: store.toast)
        .onChange(of: store.toast?.id) { _, _ in
            dragOffset = 0
        }
    }

    private func toastCard(_ toast: Toast) -> some View {
        ToastView(
            message: toast.message,
            systemImage: toast.systemImage,
            onUndo: undoAction(for: toast)
        )
        .offset(y: dragOffset)
        .gesture(dismissGesture(for: toast))
        .onTapGesture {
            // 되돌리기가 있는 토스트는 실수로 닫히지 않게 둔다.
            if !toast.hasUndo {
                store.dismissToast(id: toast.id)
            }
        }
    }

    private func undoAction(for toast: Toast) -> (() -> Void)? {
        guard toast.hasUndo else { return nil }
        return {
            Haptics.lightImpact()
            store.performUndo(of: toast)
        }
    }

    /// 아래로 밀어서 닫기 (위로는 살짝만 끌려 온다)
    private func dismissGesture(for toast: Toast) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                let distance = value.translation.height
                dragOffset = distance > 0 ? distance : distance * 0.25
            }
            .onEnded { value in
                let distance = value.translation.height
                let predicted = value.predictedEndTranslation.height
                if distance > 24 || predicted > 90 {
                    store.dismissToast(id: toast.id)
                } else {
                    withAnimation(Theme.snappy) {
                        dragOffset = 0
                    }
                }
            }
    }
}
