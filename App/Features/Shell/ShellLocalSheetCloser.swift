import SwiftUI
import UIKit

extension View {
    /// 위젯·알림 딥링크로 다른 화면을 열기 전에, 이 화면이 스스로 띄운 시트를 닫는다.
    /// 탭 화면이 띄운 시트 위로는 전역 시트(`router.sheet`)가 올라올 수 없기 때문이다.
    ///
    ///     .sheet(isPresented: $showsMonthPicker) { ... }
    ///     .shellClosesLocalSheets { showsMonthPicker = false }
    func shellClosesLocalSheets(_ close: @escaping () -> Void) -> some View {
        modifier(ShellLocalSheetCloserModifier(close: close))
    }
}

private struct ShellLocalSheetCloserModifier: ViewModifier {
    @Environment(AppRouter.self) private var router

    let close: () -> Void

    func body(content: Content) -> some View {
        content
            .onChange(of: router.localSheetCloseRequests) { _, _ in
                close()
            }
    }
}

/// 딥링크를 받았을 때 화면 위에 무엇이 떠 있는지 살핀다.
@MainActor
enum ShellPresentationProbe {
    /// 앱 창(잠금 가림막 창 제외)에서 시트·확인 창 같은 화면이 떠 있는지
    static var hasPresentedScreen: Bool {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        return windows.contains { window in
            !window.isHidden
                && window.windowLevel == .normal
                && window.rootViewController?.presentedViewController != nil
        }
    }
}
