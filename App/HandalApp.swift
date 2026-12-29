import Combine
import SwiftUI
import UIKit
import UserNotifications

/// 앱 시작점.
/// - 저장소(AppStore)·라우터(AppRouter)를 만들어 환경에 넣는다.
/// - 딥링크(handal://…)와 잠금 화면·제어 센터 버튼(`OpenRequest`) → `router.handle(url:)`
/// - 앱이 다시 활성화되면 기준 시각을 갱신하고, 백그라운드로 가면 (잠금이 켜져 있을 때) 잠근다.
/// - 자정·시간대 변경 때도 기준 시각을 갱신한다.
@main
struct HandalApp: App {
    @Environment(\.scenePhase) private var scenePhase

    @State private var store: AppStore
    @State private var router: AppRouter

    init() {
        Lab.watch()
        // 앱이 켜져 있을 때도 알림 배너를 보여 주고, 알림을 누르면 해당 화면으로 간다.
        UNUserNotificationCenter.current().delegate = NotificationService.shared.delegate
        let store = HandalApp.makeStore()
        let router = AppRouter()
        _store = State(initialValue: store)
        _router = State(initialValue: router)
        HandalApp.openQuickAddDesk(store: store, router: router)
    }

    /// 앱을 열지 않고 적는 단축어("바로 적기")가 화면과 같은 저장소에 적게 한다.
    /// 앱이 꺼져 있었으면 아이폰이 화면 없이 앱을 켠 다음 부른다.
    private static func openQuickAddDesk(store: AppStore, router: AppRouter) {
        QuickAddDesk.shared.add = { text, question in
            // 어제부터 멈춰 있던 앱이면 '오늘'부터 바로잡는다. 못 읽었던 파일도 여기서 다시 읽는다
            HandalApp.refreshForTimeChange(store: store, router: router)
            guard !store.hasUnseenCorruptionNotice else {
                return .refused("데이터 파일에 문제가 있었어요. 한달을 열어 확인해 주세요")
            }
            let saver = QuickEntrySaver(store: store)
            let answer: QuickAddAnswer
            if let question {
                let asked = question.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !QuickAddDesk.shared.resumedTexts.contains(asked) else {
                    return .refused("한달에서 이어 적기로 한 거예요. 한달을 열어 확인해 주세요")
                }
                answer = saver.add(answer: text, to: question)
            } else {
                answer = saver.add(text)
            }
            QuickAddLeftover.follow(answer, text: text, question: question)
            if case .needsMore(let next) = answer {
                // 같은 것을 새로 적기 시작했으면 이제 그 답을 받는다
                QuickAddDesk.shared.resumedTexts.remove(next.text.trimmingCharacters(in: .whitespacesAndNewlines))
                store.cancelNotificationRefresh()
                return answer
            }
            // 답하고 나면 앱이 곧 다시 멈춘다. 늦추지 않고 지금 한다. 앱을 보고 있으면 닫을 때 한다
            if case .saved = answer {
                switch UIApplication.shared.applicationState {
                case .background: store.showWidgets(behindCard: true)
                case .inactive: store.coverScreen(behindCard: true)
                default: break
                }
            }
            await store.rescheduleNotificationsNow()
            return answer
        }
        QuickAddDesk.shared.gaveUp = {
            // 앞에 없으면 다음에 열 때 알린다
            guard UIApplication.shared.applicationState == .active else { return }
            store.showWhatHappenedOffScreen()
        }
        QuickAddDesk.shared.resume = { leftovers in
            // 다른 편집 화면에 적던 것이 있으면 빠른 입력 창을 띄울 수 없다
            guard router.isShowingQuickEntry || !router.hasUnsavedEditor else {
                QuickAddLeftover.putBack(leftovers)
                store.showToast("적던 것을 먼저 저장해 주세요. 한달을 다시 열면 또 알려 드려요", systemImage: "square.and.pencil")
                return
            }
            QuickAddLeftover.forget(leftovers)
            QuickAddDesk.shared.resumedTexts.formUnion(leftovers.map(\.text))
            router.quickEntryDrafts = leftovers
            // 빠른 입력 창이 이미 떠 있으면 그 창이 이어받는다
            if !router.isShowingQuickEntry { OpenRequest.shared.open(.quickEntry) }
        }
    }

    /// 평소에는 디스크의 데이터를 쓴다. 화면 캡처 모드(Debug 빌드)에서는 예시 데이터를 쓴다.
    private static func makeStore() -> AppStore {
        #if DEBUG
        if let scene = ScreenshotMode.scene {
            return AppStore.screenshot(showsOnboarding: scene == .onboarding, longTitles: ScreenshotMode.longTitles)
        }
        #endif
        return AppStore()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(router)
                .tint(Theme.accentText)
                .onOpenURL { url in
                    handleDeepLink(url)
                }
                .modifier(OpenRequestReceiver { link in
                    handleDeepLink(link.url)
                })
                .onChange(of: scenePhase) { _, newPhase in
                    handleScenePhase(newPhase)
                }
                .onReceive(timeChangePublisher) { _ in
                    refreshForTimeChange()
                }
                .handalScreenshotStage(store: store, router: router)
        }
    }

    // MARK: - Deep links

    /// 위젯·알림에서 온 딥링크 (handal://…)
    private func handleDeepLink(_ url: URL) {
        // 첫 실행 안내(전체 화면) 중에는 시트를 띄울 수 없으므로 무시한다.
        // (안내를 마친 뒤 엉뚱한 시트가 뜨거나 router.sheet 가 띄워지지 않은 채 남지 않게)
        guard store.settings.hasCompletedOnboarding else { return }
        let serial = router.beginDeepLink()
        // 빠른 입력 창에 적던 글이 있으면 그 창에서 이어 적게 그대로 둔다
        if router.isShowingQuickEntry, router.hasUnsavedEditor, HandalDeepLink(url: url) == .quickEntry { return }
        // 작성 중인 편집 화면을 덮으면 입력한 내용이 사라진다. 그 화면을 그대로 두고 알려 준다.
        if keepsUnsavedEditor() { return }
        // 탭 화면이 스스로 띄운 시트(달 고르기, 예산 입력, 관리 시트 등) 위로는 전역 시트를 띄울 수 없다.
        // 먼저 닫고, 닫히는 애니메이션이 끝날 때까지 조금씩 기다렸다가 연다 (최대 약 1.5초).
        if isBlockedByLocalScreen {
            router.closeLocalSheets()
            Task { @MainActor in
                var waited: UInt64 = 0
                repeat {
                    try? await Task.sleep(nanoseconds: 50_000_000)
                    waited += 50_000_000
                } while isBlockedByLocalScreen && waited < 1_500_000_000
                // 기다리는 동안 더 새 링크가 왔거나 사용자가 직접 다른 시트를 열었으면 이 링크는 버린다
                guard router.deepLinkSerial == serial, router.sheet == nil else { return }
                // 기다리는 동안 다른 편집 화면을 열어 쓰기 시작했을 수 있다
                if keepsUnsavedEditor() { return }
                let stillBlocked = isBlockedByLocalScreen
                router.handle(url: url)
                // 그래도 닫히지 않은 창이 있으면 띄울 수 없는 시트를 남기지 않는다 (탭·달 이동만 한다)
                if stillBlocked {
                    router.dismissSheet()
                }
            }
            return
        }
        router.handle(url: url)
    }

    /// 전역 시트가 아닌 화면(탭 화면의 시트·확인 창)이 떠 있어 전역 시트를 띄울 수 없는지.
    /// 이미 전역 시트가 떠 있으면 값만 바꾸면 되므로 막힌 것으로 보지 않는다.
    private var isBlockedByLocalScreen: Bool {
        router.sheet == nil && ShellPresentationProbe.hasPresentedScreen
    }

    /// 작성 중인 편집 화면이 있으면 알려 주고 true
    private func keepsUnsavedEditor() -> Bool {
        guard router.hasUnsavedEditor else { return false }
        Haptics.warning()
        store.showToast("작성 중인 내용이 있어요. 저장하거나 취소한 뒤 다시 열어 주세요", systemImage: "square.and.pencil")
        return true
    }

    // MARK: - Scene phase

    private func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .active:
            store.hideWidgets()
            refreshForTimeChange()
            store.showWhatHappenedOffScreen()
            // 가게·서비스 아이콘 (이미 받아 두었으면 저장한 것을 읽기만 한다)
            let titles = store.data.transactions.map(\.title) + store.data.recurringRules.map(\.title)
            Task { await BrandIconStore.shared.load(for: titles) }
        case .background:
            store.lockIfNeeded()
            store.showWidgets()
        case .inactive:
            // Face ID 창이 떠도 inactive 가 되므로 여기서는 잠그지 않는다.
            store.coverScreen()
        @unknown default:
            break
        }
    }

    // MARK: - Date rollover

    /// 자정이 지났거나 시간대가 바뀌었을 때 (메인 스레드로 받는다)
    private var timeChangePublisher: AnyPublisher<Notification, Never> {
        let center = NotificationCenter.default
        return center.publisher(for: .NSCalendarDayChanged)
            .merge(with: center.publisher(for: UIApplication.significantTimeChangeNotification))
            .receive(on: DispatchQueue.main)
            .eraseToAnyPublisher()
    }

    /// 기준 시각을 갱신한다. 날짜가 바뀌었는데 '어제'를 오늘로 선택해 두고 있었다면 새 오늘로 옮긴다.
    private func refreshForTimeChange() {
        HandalApp.refreshForTimeChange(store: store, router: router)
    }

    private static func refreshForTimeChange(store: AppStore, router: AppRouter) {
        let previousToday = store.today
        store.refreshNow()
        let newToday = store.today
        guard newToday != previousToday else { return }
        if router.selectedDay == previousToday {
            router.goToToday(now: store.now)
        }
    }
}

/// 잠금 화면·제어 센터 버튼이 남긴 쪽지를 꺼내 연다. 앱이 꺼져 있었다면 첫 화면이 뜰 때 꺼낸다.
private struct OpenRequestReceiver: ViewModifier {
    let open: (HandalDeepLink) -> Void

    func body(content: Content) -> some View {
        content
            .onChange(of: OpenRequest.shared.link, initial: true) { _, link in
                guard link != nil, let request = OpenRequest.shared.take() else { return }
                open(request)
            }
    }
}
