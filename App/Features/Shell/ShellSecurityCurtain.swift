import SwiftUI
import UIKit

extension View {
    /// 앱 잠금 화면과 앱 전환기 가림막을 이 뷰 위에 덮는다.
    ///
    /// - 잠겨 있으면(`store.isLocked`) `LockScreenView` 를 덮는다. 풀리면 부드럽게 사라진다.
    /// - 앱 잠금이 켜져 있고 앱이 활성 상태가 아니면(앱 전환기, 알림 센터, Face ID 창) 가림막을 바로 덮는다.
    ///   앱 전환기 스냅숏에 내용이 찍히지 않도록 나타날 때는 애니메이션 없이, 돌아오면 서서히 사라진다.
    ///
    /// RootView 와 AppSheetView(모든 전역·중첩 시트)가 쓴다. 시트는 RootView 위에 뜨기 때문에
    /// 시트마다 따로 덮어야 내용이 보이지 않는다.
    /// 실제로는 `ShellSecurityWindow` 가 앱 맨 위 창에서 모든 것을 덮고, 이 오버레이는 그 창을
    /// 만들 수 없을 때를 위한 안전장치다 (두 겹이 같은 모양이라 함께 보여도 티가 나지 않는다).
    func shellSecurityCurtain() -> some View {
        modifier(ShellSecurityCurtainModifier())
    }
}

private struct ShellSecurityCurtainModifier: ViewModifier {
    @Environment(AppStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    /// 앱이 활성 상태가 아닌지 (가림막 표시용)
    @State private var isSceneHidden = false

    func body(content: Content) -> some View {
        content
            .overlay {
                lockLayer
            }
            .overlay {
                privacyLayer
            }
            .onChange(of: scenePhase, initial: true) { _, phase in
                updateCover(for: phase)
            }
    }

    private var lockLayer: some View {
        ZStack {
            if store.isLocked {
                LockScreenView()
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.35), value: store.isLocked)
    }

    /// 잠금 화면과 같은 자리에 같은 마크를 그려서, 잠금 화면 위에 덮여도 글자·버튼만 사라져 보인다.
    private var privacyLayer: some View {
        ZStack {
            if isSceneHidden && store.settings.appLockEnabled {
                LockScreenView(showsControls: false)
                    .transition(.opacity)
            }
        }
    }

    private func updateCover(for phase: ScenePhase) {
        if phase == .active {
            withAnimation(.easeOut(duration: 0.25)) {
                isSceneHidden = false
            }
        } else if store.settings.appLockEnabled {
            // 비활성이 된 순간 잠금이 켜져 있을 때만 덮는다.
            // (잠금을 켜는 Face ID 창이 떠 있는 동안 설정이 켜지면서 가림막이 깜빡이지 않게)
            isSceneHidden = true
        }
    }
}

// MARK: - Security window

/// 잠금 화면·앱 전환기 가림막을 띄우는, 앱 맨 위의 별도 창.
///
/// SwiftUI 오버레이는 그것을 붙인 화면 위에만 덮이므로 다른 화면이 띄운 시트(달 고르기, 예산 입력,
/// 카드 편집…), 확인 창, 메뉴, 공유 시트 위는 덮지 못한다. 이 창은 경고창보다 높은 층에 떠서
/// 앱이 띄운 모든 것 위를 덮는다.
///
/// - RootView 가 앱 활성 상태가 바뀌면 `sceneDidChange`, 잠금 상태·잠금 설정이 바뀌면 `lockDidChange` 를 부른다.
/// - 잠겨 있으면 잠금 화면(버튼 포함), 잠금이 켜져 있고 앱이 비활성이면 가림막(마크만), 그 밖에는 숨긴다.
/// - 나타날 때는 바로(앱 전환기 스냅숏에 내용이 찍히지 않게), 사라질 때는 서서히.
/// - 숨어 있을 때는 창을 감춰서 아래 화면의 터치를 막지 않는다.
/// - 창을 만들 수 없으면(장면을 찾지 못하면) 아무것도 하지 않는다. 그때는 오버레이가 대신 덮는다.
@MainActor
final class ShellSecurityWindow {
    static let shared = ShellSecurityWindow()

    private enum Mode: Equatable {
        case hidden
        case privacy
        case locked
    }

    private var window: UIWindow?
    private var hostingController: UIHostingController<AnyView>?
    private var mode: Mode = .hidden
    /// 앱이 비활성이 되는 순간 잠금이 켜져 있어서 가림막을 덮어야 하는지
    private var coversInactiveScene = false
    /// 잠금 화면을 키 창으로 만들기 전의 키 창 (잠금이 풀리면 되돌린다)
    private weak var previousKeyWindow: UIWindow?

    private init() {}

    /// 잠금 화면이나 가림막이 아직 덮고 있는지 (사라지는 동안도 포함)
    var isCovering: Bool {
        guard let window else { return false }
        return !window.isHidden
    }

    /// 앱 활성 상태가 바뀌었을 때 (RootView 의 scenePhase).
    /// 비활성이 되는 순간 잠금이 켜져 있을 때만 가림막을 덮는다.
    func sceneDidChange(isActive: Bool, isLocked: Bool, isLockEnabled: Bool, store: AppStore) {
        coversInactiveScene = !isActive && isLockEnabled
        apply(isLocked: isLocked, store: store)
    }

    /// 잠금 상태나 잠금 설정이 바뀌었을 때.
    /// 비활성 상태에서 잠금을 켠 경우(잠금을 켜는 Face ID 창)에는 가림막을 새로 덮지 않아 깜빡이지 않는다.
    func lockDidChange(isLocked: Bool, isLockEnabled: Bool, store: AppStore) {
        if !isLockEnabled {
            coversInactiveScene = false
        }
        apply(isLocked: isLocked, store: store)
    }

    /// 앱에서 고른 화면 모드 (ShellAppearance 가 부른다)
    func updateInterfaceStyle(_ style: UIUserInterfaceStyle) {
        window?.overrideUserInterfaceStyle = style
    }

    // MARK: State

    private func apply(isLocked: Bool, store: AppStore) {
        let target: Mode
        if isLocked {
            target = .locked
        } else if coversInactiveScene {
            target = .privacy
        } else {
            target = .hidden
        }
        if target == mode {
            // 같은 상태면 할 일이 없다. 다만 덮어야 하는데 창을 아직 못 만들었다면 다시 시도한다.
            if target == .hidden || window != nil { return }
        }
        mode = target
        switch target {
        case .hidden:
            hide()
        case .privacy:
            show(store: store, showsControls: false, makesKey: false)
        case .locked:
            show(store: store, showsControls: true, makesKey: true)
        }
    }

    // MARK: Show / hide

    private func show(store: AppStore, showsControls: Bool, makesKey: Bool) {
        guard let window = preparedWindow() else { return }
        hostingController?.rootView = AnyView(
            LockScreenView(showsControls: showsControls)
                .environment(store)
        )
        // 사라지는 중이었다면 멈추고 바로 다시 덮는다.
        window.layer.removeAllAnimations()
        window.alpha = 1
        window.isUserInteractionEnabled = true
        window.isHidden = false
        // 잠금 화면일 때만 키 창으로 (가림막일 때 키 창을 빼앗으면 입력 중이던 키보드가 내려간다)
        if makesKey && !window.isKeyWindow {
            if let current = window.windowScene?.keyWindow, current !== window {
                previousKeyWindow = current
            }
            window.makeKey()
        }
    }

    private func hide() {
        guard let window, !window.isHidden else { return }
        // 사라지는 동안에도 아래 화면을 바로 누를 수 있게
        window.isUserInteractionEnabled = false
        UIView.animate(
            withDuration: 0.3,
            delay: 0,
            options: [.beginFromCurrentState, .curveEaseOut],
            animations: {
                window.alpha = 0
            },
            completion: { _ in
                Task { @MainActor in
                    ShellSecurityWindow.shared.finishHiding(window)
                }
            }
        )
    }

    private func finishHiding(_ window: UIWindow) {
        // 사라지는 사이에 다시 덮어야 하는 상태가 됐으면 그대로 둔다.
        guard mode == .hidden else { return }
        let wasKey = window.isKeyWindow
        window.isHidden = true
        window.alpha = 1
        hostingController?.rootView = AnyView(EmptyView())
        if wasKey {
            restoreKeyWindow(excluding: window)
        }
    }

    private func restoreKeyWindow(excluding window: UIWindow) {
        if let previous = previousKeyWindow, previous !== window, !previous.isHidden {
            previous.makeKey()
        } else if let scene = window.windowScene,
                  let fallback = scene.windows.first(where: { $0 !== window && !$0.isHidden && $0.windowLevel == .normal }) {
            fallback.makeKey()
        }
        previousKeyWindow = nil
    }

    // MARK: Window

    private func preparedWindow() -> UIWindow? {
        if let window {
            return window
        }
        guard let scene = ShellSecurityWindow.foregroundScene() else { return nil }
        let hosting = UIHostingController(rootView: AnyView(EmptyView()))
        hosting.view.backgroundColor = .clear
        // VoiceOver 가 아래 화면으로 넘어가지 않게
        hosting.view.accessibilityViewIsModal = true
        let newWindow = UIWindow(windowScene: scene)
        newWindow.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.alert.rawValue + 1)
        newWindow.backgroundColor = .clear
        newWindow.overrideUserInterfaceStyle = ShellAppearance.shared.style
        newWindow.rootViewController = hosting
        newWindow.isHidden = true
        window = newWindow
        hostingController = hosting
        return newWindow
    }

    /// 화면에 떠 있는 장면 (활성 → 비활성 → 아무거나 순)
    private static func foregroundScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let active = scenes.first(where: { $0.activationState == .foregroundActive }) {
            return active
        }
        if let inactive = scenes.first(where: { $0.activationState == .foregroundInactive }) {
            return inactive
        }
        return scenes.first
    }
}
