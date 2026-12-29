import SwiftUI
import UIKit

/// 토스트와 탭 막대 사이의 여백
private let shellToastPaddingPlain: CGFloat = 12
/// 앱이 활성화된 뒤 Face ID 창을 띄우기까지 기다리는 시간 (실행 직후 바로 부르면 실패할 수 있다)
private let shellAutoUnlockDelay: UInt64 = 400_000_000

/// 앱의 뼈대: 탭(캘린더·가계부·관리), 전역 시트, 토스트, 잠금 화면·가림막, 첫 실행 안내.
struct RootView: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase

    @State private var isOnboardingPresented = false
    /// 백그라운드에서 돌아왔을 때 한 번만 자동으로 Face ID 를 띄운다 (취소하면 다시 띄우지 않는다).
    @State private var canAutoUnlock = true
    /// 화면 아래의 안전 영역 (홈 표시선 자리). 탭 막대를 놓을 곳을 여기서 잰다
    @State private var bottomSafeArea: CGFloat = 34

    init() {}

    var body: some View {
        tabView(selection: ShellTabSelection.binding(store: store, router: router))
            .environment(\.shellTabBarClearance, tabBarClearance)
            .overlay {
                ShellTabBarOverlay(bottomGap: ShellTabBarLayout.bottomGap(safeArea: bottomSafeArea))
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.safeAreaInsets.bottom
            } action: { inset in
                // 자판이 올라온 동안에는 화면을 다시 재지 않는다
                guard inset <= ShellTabBarLayout.largestSafeArea else { return }
                bottomSafeArea = inset
            }
            .modifier(ShellGlobalSheet())
            .overlay {
                onboardingBackdrop
            }
            .shellSecurityCurtain()
            .shellAppearance(store.settings.appearance)
            .fullScreenCover(isPresented: $isOnboardingPresented) {
                OnboardingView()
                    .shellSecurityCurtain()
                    .environment(store)
                    .environment(router)
            }
            .onAppear(perform: presentOnboardingIfNeeded)
            .onChange(of: store.settings.hasCompletedOnboarding) { _, completed in
                isOnboardingPresented = !completed
            }
            .onChange(of: scenePhase, initial: true) { _, phase in
                handleScenePhase(phase)
                ShellSecurityWindow.shared.sceneDidChange(
                    isActive: phase == .active,
                    isLocked: store.isLocked,
                    isLockEnabled: store.settings.appLockEnabled,
                    store: store
                )
            }
            .onChange(of: store.isLocked) { _, locked in
                if locked {
                    dismissKeyboard()
                }
                updateSecurityWindowForLock()
            }
            .onChange(of: store.settings.appLockEnabled) { _, _ in
                updateSecurityWindowForLock()
            }
    }

    // MARK: - Tabs

    private var tabBarClearance: CGFloat {
        ShellTabBarLayout.clearance(safeArea: bottomSafeArea)
    }

    /// 아이폰의 탭 막대는 감추고 `ShellTabBar` 를 얹는다. 가계부와 설정은 안쪽 화면마다 `clearsTabBar` 를 붙인다
    private func tabView(selection: Binding<AppTab>) -> some View {
        let toastPadding = shellToastPaddingPlain + tabBarClearance
        return TabView(selection: selection) {
            CalendarScreen()
                .clearsTabBar()
                .toastOverlay(bottomPadding: toastPadding)
                .tabItem { tabLabel(.calendar) }
                .tag(AppTab.calendar)

            LedgerScreen()
                .toolbar(.hidden, for: .tabBar)
                .toastOverlay(bottomPadding: toastPadding)
                .tabItem { tabLabel(.ledger) }
                .tag(AppTab.ledger)

            ManageScreen()
                .toolbar(.hidden, for: .tabBar)
                .toastOverlay(bottomPadding: toastPadding)
                .tabItem { tabLabel(.manage) }
                .tag(AppTab.manage)
        }
    }

    private func tabLabel(_ tab: AppTab) -> some View {
        Label(tab.title, systemImage: tab.systemImage)
    }

    // MARK: - Onboarding

    /// 첫 실행 안내가 뜨기 전 한 프레임 동안 빈 달력이 비치지 않게 덮는다.
    @ViewBuilder
    private var onboardingBackdrop: some View {
        if !store.settings.hasCompletedOnboarding {
            // 온보딩 화면과 같은 바탕색
            Theme.background
                .ignoresSafeArea()
        }
    }

    private func presentOnboardingIfNeeded() {
        guard !store.settings.hasCompletedOnboarding, !isOnboardingPresented else { return }
        // 실행하자마자 아래에서 올라오는 애니메이션 없이 바로 보여 준다.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isOnboardingPresented = true
        }
    }

    // MARK: - App lock

    private func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .background:
            canAutoUnlock = true
        case .active:
            unlockAutomaticallyIfNeeded()
        case .inactive:
            break
        @unknown default:
            break
        }
    }

    /// 잠긴 채로 앱이 활성화되면 한 번만 자동으로 인증 창을 띄운다.
    /// 인증 창 자체가 앱을 inactive → active 로 만들기 때문에, 취소했을 때 다시 띄우지 않도록
    /// 백그라운드에 다녀오기 전까지는 버튼으로만 다시 시도한다.
    private func unlockAutomaticallyIfNeeded() {
        guard store.isLocked, canAutoUnlock else { return }
        canAutoUnlock = false
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: shellAutoUnlockDelay)
            guard store.isLocked else { return }
            guard UIApplication.shared.applicationState == .active else {
                // 아직 화면이 준비되지 않았다면 다음 활성화 때 다시 시도한다.
                canAutoUnlock = true
                return
            }
            await store.unlock()
        }
    }

    /// 잠금 화면·가림막 창을 잠금 상태에 맞춘다. 이 창은 다른 화면이 띄운 시트·확인 창·메뉴 위까지 덮는다.
    private func updateSecurityWindowForLock() {
        ShellSecurityWindow.shared.lockDidChange(
            isLocked: store.isLocked,
            isLockEnabled: store.settings.appLockEnabled,
            store: store
        )
    }

    /// 잠길 때 키보드를 내린다 (잠금 화면 위에 키보드가 남지 않게).
    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

// MARK: - Tab bar

/// 탭 막대. 탭을 바꿀 때 뼈대까지 다시 읽지 않게 `router.tab` 은 여기서 읽는다.
private struct ShellTabBarOverlay: View {
    let bottomGap: CGFloat

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        ShellTabBar(selection: router.tab, bottomGap: bottomGap) { tab in
            ShellTabSelection.select(tab, store: store, router: router)
        }
    }
}

// MARK: - Global sheet

/// 어느 탭에서나 뜨는 창. 창을 여닫을 때마다 뼈대(탭 세 개)까지 다시 읽지 않게 `router.sheet` 는 여기서만 읽는다.
private struct ShellGlobalSheet: ViewModifier {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router

    func body(content: Content) -> some View {
        @Bindable var router = router
        content
            .sheet(item: $router.sheet) { sheet in
                AppSheetView(sheet: sheet)
                    .environment(store)
                    .environment(router)
            }
    }
}
