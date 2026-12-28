import SwiftUI

extension View {
    /// `store.toast` 를 화면 아래에 띄운다 ("저장했어요", "삭제했어요 · 되돌리기").
    ///
    /// - RootView 는 탭 화면마다 붙여서 탭 바 위에 띄운다.
    /// - 그 자리에서 저장·삭제하는 시트(하루 상세, 검색, 편집 시트를 다시 띄우는 화면)도 붙인다.
    ///   RootView 의 토스트는 시트 뒤에 가려지기 때문.
    /// - 토스트가 없을 때는 아무것도 그리지 않아 아래 화면의 터치를 막지 않는다.
    /// - 아래로 밀면 닫히고, 되돌리기가 없는 토스트는 눌러도 닫힌다. 자동으로 닫는 것은 저장소가 한다.
    ///
    /// - 저장하고 닫히는 중인 창은 `isHidden: true` 로 감춘다. 내려가는 창과 그 뒤 화면에 같은 토스트가
    ///   두 번 보이지 않게 하기 위해서다.
    ///
    ///     DayDetailContent(...)
    ///         .toastOverlay()
    func toastOverlay(bottomPadding: CGFloat = 12, isHidden: Bool = false) -> some View {
        modifier(ShellToastOverlayModifier(bottomPadding: bottomPadding, isHidden: isHidden))
    }
}

private struct ShellToastOverlayModifier: ViewModifier {
    let bottomPadding: CGFloat
    let isHidden: Bool

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                ShellToastHost(bottomPadding: bottomPadding, isHidden: isHidden)
            }
    }
}

private struct ShellToastHost: View {
    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let bottomPadding: CGFloat
    let isHidden: Bool

    /// 아래로 미는 동안의 이동 거리
    @State private var dragOffset: CGFloat = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            if !isHidden, let toast = store.toast {
                toastCard(toast)
                    .id(toast.id)
                    .transition(toastTransition)
            }
        }
        .padding(.bottom, bottomPadding)
        // 올라올 때는 살짝 튕기고, 사라질 때는 튕기지 않는다
        .animation(store.toast == nil ? Motion.settle : Motion.bounce, value: store.toast)
        .onChange(of: store.toast?.id) { _, _ in
            dragOffset = 0
        }
    }

    private var toastTransition: AnyTransition {
        if reduceMotion { return AnyTransition.opacity }
        return dragOffset > 0 ? ToastView.pushedDownTransition : ToastView.transition
    }

    private func toastCard(_ toast: Toast) -> some View {
        toastContent(toast)
            .offset(y: dragOffset)
            .gesture(dismissGesture(for: toast))
            .onTapGesture {
                // 되돌리기가 있는 토스트는 실수로 닫히지 않게 둔다.
                if !toast.hasUndo {
                    store.dismissToast(id: toast.id)
                }
            }
    }

    @ViewBuilder
    private func toastContent(_ toast: Toast) -> some View {
        if let receipt = toast.receipt, !toast.hasUndo {
            ReceiptToastView(message: toast.message, receipt: receipt)
        } else {
            ToastView(
                message: toast.message,
                systemImage: toast.systemImage,
                undoTitle: toast.undoTitle,
                onUndo: undoAction(for: toast)
            )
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
                    withAnimation(Motion.bounce) {
                        dragOffset = 0
                    }
                }
            }
    }
}
