import SwiftUI

/// 탭 막대(`ShellTabBar`)의 선택. 다른 탭을 누르면 그 탭으로 간다. 이미 열려 있는 탭을 또 누르면
/// 캘린더는 오늘로 돌아가고 (아이폰 기본 캘린더와 같다. 머리글의 "오늘" 버튼을 뺀 대신이다, 사용자 요청 2026-12-29),
/// 가계부와 설정은 들어가 있던 안쪽 화면을 닫고 첫 화면으로 돌아간다.
///
/// 코드에서 `router.tab` 을 바꾸는 딥링크는 이 길을 지나지 않는다.
///
///     TabView(selection: ShellTabSelection.binding(store: store, router: router)) { ... }
@MainActor
enum ShellTabSelection {
    static func binding(store: AppStore, router: AppRouter) -> Binding<AppTab> {
        Binding(
            get: { router.tab },
            set: { tab in ShellTabSelection.select(tab, store: store, router: router) }
        )
    }

    /// 탭 막대에서 `tab` 을 눌렀을 때
    static func select(_ tab: AppTab, store: AppStore, router: AppRouter) {
        guard tab == router.tab else {
            router.tab = tab
            return
        }
        // 창이 떠 있으면 탭 막대를 누를 수 없다. 창을 여닫는 사이에 고른 날이 바뀌지 않게 그때는 그냥 둔다
        guard router.sheet == nil else { return }
        switch tab {
        case .calendar:
            CalToday.show(store: store, router: router)
        case .ledger, .manage:
            router.returnToFirstScreen()
        }
    }
}
