import SwiftUI
import UIKit

/// 설정 탭에서 고른 화면 모드(밝게·어둡게·아이폰 설정대로)를 앱 창에 입힌다.
///
/// SwiftUI 의 `preferredColorScheme` 대신 창에 직접 정한다. 그래야 시트·확인 창·메뉴까지 한꺼번에 바뀌고,
/// "아이폰 설정대로"로 되돌릴 때도 바로 따라온다. 위젯은 앱 창이 아니라서 늘 아이폰 설정을 따른다.
@MainActor
final class ShellAppearance {
    static let shared = ShellAppearance()

    private(set) var style: UIUserInterfaceStyle = .unspecified
    private weak var window: UIWindow?

    private init() {}

    /// 화면 모드가 바뀌었을 때 (RootView). 창이 아직 없으면 `attach` 때 입힌다.
    func set(_ appearance: AppAppearance) {
        switch appearance {
        case .light: style = .light
        case .dark: style = .dark
        case .system: style = .unspecified
        }
        window?.overrideUserInterfaceStyle = style
        ShellSecurityWindow.shared.updateInterfaceStyle(style)
    }

    fileprivate func attach(to window: UIWindow) {
        self.window = window
        window.overrideUserInterfaceStyle = style
    }
}

extension View {
    /// 앱의 맨 바깥 화면(RootView)에 한 번만 붙인다.
    func shellAppearance(_ appearance: AppAppearance) -> some View {
        background {
            ShellWindowReader()
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
        .onChange(of: appearance, initial: true) { _, newValue in
            ShellAppearance.shared.set(newValue)
        }
    }
}

/// 자기가 놓인 창을 `ShellAppearance` 에 알려 주는 보이지 않는 뷰
private struct ShellWindowReader: UIViewRepresentable {
    func makeUIView(context: Context) -> ShellWindowReaderView {
        let view = ShellWindowReaderView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: ShellWindowReaderView, context: Context) {}
}

private final class ShellWindowReaderView: UIView {
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if let window {
            ShellAppearance.shared.attach(to: window)
        }
    }
}
