import SwiftUI
import UIKit

#if DEBUG
/// 화면 캡처 모드 (Debug 빌드에서만 있다. 아이폰에 설치하는 Release 빌드에는 들어가지 않는다).
///
/// GitHub Actions 의 `screenshots.yml` 이 시뮬레이터에서 앱을 아래 실행 인자로 켜고 화면을 찍는다.
/// - `-HandalScreenshot <장면>`: `Scene` 의 이름 (calendar, ledger, manage …)
/// - `-HandalScreenshotPage <n>`: 화면 높이만큼 n 번 아래로 내린 모습 (0 = 맨 위)
///
/// 예시 데이터를 쓰고, 디스크·위젯·알림은 건드리지 않는다 (`AppStore.screenshot`).
/// 이름이 틀리면 캡처 모드가 꺼진 채로 평소처럼 켜진다.
enum ScreenshotMode {
    enum Scene: String, CaseIterable {
        case onboarding
        case calendar
        case day
        case ledger
        case manage
        case budget
        case payments
        case recurring
        case categories
        case search
        case expense
        case event

        /// 이 장면이 보여 줄 탭
        var tab: AppTab {
            switch self {
            case .onboarding, .calendar, .day, .event:
                return .calendar
            case .ledger, .search, .expense:
                return .ledger
            case .manage, .budget, .payments, .recurring, .categories:
                return .manage
            }
        }

        /// 탭 위에 띄울 시트 (없으면 nil)
        @MainActor
        func sheet(store: AppStore) -> AppSheet? {
            switch self {
            case .day:
                return .day(store.today)
            case .search:
                return .search
            case .expense:
                return .transaction(.create(kind: .expense, date: store.now))
            case .event:
                return .event(.create(date: store.now))
            case .onboarding, .calendar, .ledger, .manage, .budget, .payments, .recurring, .categories:
                return nil
            }
        }
    }

    static let scene: Scene? = UserDefaults.standard.string(forKey: "HandalScreenshot").flatMap(Scene.init(rawValue:))
    static let page: Int = max(0, UserDefaults.standard.integer(forKey: "HandalScreenshotPage"))

    /// 탭·시트·스크롤을 장면에 맞춘다. 화면이 그려진 뒤 조금씩 기다렸다가 바꾼다.
    @MainActor
    static func stage(_ scene: Scene, store: AppStore, router: AppRouter) async {
        router.tab = scene.tab
        try? await Task.sleep(nanoseconds: 600_000_000)
        if let sheet = scene.sheet(store: store) {
            router.present(sheet)
            return
        }
        guard page > 0 else { return }
        try? await Task.sleep(nanoseconds: 900_000_000)
        scrollMainContent(page: page)
    }

    /// 화면에서 가장 큰 세로 스크롤 영역을 page 번째 화면까지 내린다 (앞 화면과 조금 겹치게).
    /// 끝을 넘으면 맨 아래에서 멈춘다. 캡처 쪽은 앞 장과 똑같은 사진이 나오면 버린다.
    @MainActor
    private static func scrollMainContent(page: Int) {
        var best: UIScrollView? = nil
        var bestArea: CGFloat = 0

        func visit(_ view: UIView) {
            // 위아래 막대(내비게이션·탭 바)에 가린 만큼도 스크롤할 수 있으니 여백까지 더해서 본다
            if let scroll = view as? UIScrollView,
               !(scroll is UITextView),
               !scroll.isHidden, scroll.alpha > 0,
               scroll.contentSize.height + scroll.adjustedContentInset.top + scroll.adjustedContentInset.bottom
                > scroll.bounds.height + 1,
               scroll.contentSize.width <= scroll.bounds.width + 1 {
                let area = scroll.bounds.width * scroll.bounds.height
                if area > bestArea {
                    best = scroll
                    bestArea = area
                }
            }
            for child in view.subviews {
                visit(child)
            }
        }

        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .filter { !$0.isHidden && $0.alpha > 0 }
        for window in windows {
            visit(window)
        }

        guard let scroll = best else { return }
        let inset = scroll.adjustedContentInset
        let visibleHeight = scroll.bounds.height - inset.top - inset.bottom
        let step = max(visibleHeight - 80, visibleHeight * 0.8)
        let top = -inset.top
        let bottom = max(top, scroll.contentSize.height - scroll.bounds.height + inset.bottom)
        let target = min(top + step * CGFloat(page), bottom)
        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: target), animated: false)
    }
}
#endif

extension View {
    /// 화면 캡처 모드일 때 탭·시트·스크롤을 맞춘다. Release 빌드와 평소 실행에서는 아무것도 하지 않는다.
    @ViewBuilder
    func handalScreenshotStage(store: AppStore, router: AppRouter) -> some View {
        #if DEBUG
        if let scene = ScreenshotMode.scene {
            self.task {
                await ScreenshotMode.stage(scene, store: store, router: router)
            }
        } else {
            self
        }
        #else
        self
        #endif
    }
}
