import SwiftUI

// MARK: - LedgerPagePager

/// 가계부의 요약 · 내역 · 분석. 옆으로 밀면 이 셋 사이만 오가고 달은 바뀌지 않는다 (사용자 요청 2026-12-29).
/// 달은 머리글의 ‹ ›, 달 고르기, "이번 달"로만 바꾼다. 양 끝(요약의 왼쪽, 분석의 오른쪽)에서는 튕겨 돌아온다.
///
/// 넘길 때 늦거나 끊기지 않게 하는 방법은 캘린더의 `MonthPager` 와 같다 (거기에 이유와 잰 값이 있다):
/// - 화면이 손가락을 그대로 따라온다. 손을 뗀 뒤에 바꾸는 방식이 아니다.
/// - 안 보이는 두 화면은 손이 쉬는 동안 하나씩 미리 그려 둔다. 넘기는 도중에는 새로 그리지 않는다.
/// - 내용이 바뀌거나(저장·삭제) 창(`router.sheet`)이 뜨면 안 보이는 화면을 내려놓았다가, 잠잠해지면 다시 그린다.
/// - 다른 탭에 가려져 있을 때는 따라 그리지 않고, 잠잠해지면 보고 있던 화면 하나만 맞춰 둔다.
/// - 미리 그려 둔 화면의 막대와 그래프는 비워 두었다가, 그 화면으로 넘어온 다음에 차오른다 (`isPageOnScreen`).
///
/// `router` 와 맞추기:
/// - 손으로 넘기면 절반을 넘는 순간 `router.showLedgerPage`. 가벼운 햅틱은 `LedgerTabs` 가 준다.
/// - 탭을 누르거나 "전체 내역"으로 가면 넘기듯 밀려 간다.
/// - 달이 바뀌면 보고 있는 화면 하나만 바로 그려서 가는 쪽에서 살짝 밀려 들어오게 하고, 나머지 둘은 나중에 그린다.
///
/// 화면마다 따로 위아래로 내려 본다. 같은 달에서는 오가도 보던 자리가 남고(`LedgerScrollMemory`), 달이 바뀌면 맨 위부터 보인다.
/// 요약의 "전체 내역"과 "N건 더 보기"로 갈 때만 내역이 맨 위부터 보인다.
/// `page` 는 같은 달, 같은 화면이면 다시 그리지 않도록 `Equatable` 뷰에 `.equatable()` 을 붙여 넘긴다.
///
///     LedgerPagePager(initialMonth: router.month, initialPage: router.ledgerPage) { month, page in
///         LedgerMonthPage(month: month, page: page, …).equatable()
///     }
struct LedgerPagePager<Page: View>: View {
    private let page: (MonthKey, LedgerPage) -> Page

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 지금 그려 둔 달. `router.month` 가 바뀌면 바로 따라간다
    @State private var shownMonth: MonthKey
    /// 뒤의 달로 가는 중인지 (밀려 들어오는 방향)
    @State private var stepsForward = true
    /// 보이는 화면
    @State private var position: LedgerPage?
    /// 그려 둔 화면들. `readyFor` 가 지금 내용과 같을 때만 쓴다
    @State private var ready: Set<LedgerPage>
    @State private var readyFor: LedgerPagerFreshness? = nil
    /// 처음 나타난 직후 잠깐은 스크롤 위치 보고를 무시한다 (첫 배치 중의 보고로 화면이 바뀌지 않게)
    @State private var isSyncEnabled = false
    @State private var didSetUp = false
    /// 탭을 눌러 밀려 가는 중인 화면. 가는 동안의 위치 보고는 무시한다 (요약에서 분석으로 갈 때 내역을 지나간다)
    @State private var slideTarget: LedgerPage? = nil
    /// 밀지 않고 바로 바꾼 화면이 피어나듯 나타나게 하는 투명도
    @State private var jumpOpacity: Double = 1
    /// 달이 바뀔 때마다 가벼운 햅틱
    @State private var stepFeedback = 0
    /// 옆으로 넘기는 중인지
    @State private var swipe = MonthPagerMotion()
    /// 화면 안의 목록을 위아래로 내리는 중인지
    @State private var lists = MonthPagerMotion()
    @State private var memory: LedgerScrollMemory
    @State private var tasks = LedgerPagerTasks()

    /// - Parameters:
    ///   - initialMonth: 처음 보여 줄 달
    ///   - initialPage: 처음 보여 줄 화면
    ///   - page: 한 달의 한 화면
    init(
        initialMonth: MonthKey,
        initialPage: LedgerPage,
        @ViewBuilder page: @escaping (MonthKey, LedgerPage) -> Page
    ) {
        self.page = page
        _shownMonth = State(initialValue: initialMonth)
        _position = State(initialValue: initialPage)
        _ready = State(initialValue: [initialPage])
        _memory = State(initialValue: LedgerScrollMemory(month: initialMonth))
    }

    var body: some View {
        let spot = routerSpot
        let isCovered = spot.isActive && router.sheet != nil
        let freshness = LedgerPagerFreshness(version: store.version, now: store.now)
        return GeometryReader { geometry in
            let size = geometry.size
            // 크기를 아직 모르는 첫 배치에서는 그리지 않는다
            if size.width > 1, size.height > 1 {
                pager(size: size, spot: spot, isCovered: isCovered, freshness: freshness)
            }
        }
        .environment(\.monthPagerMotion, lists)
        .environment(\.ledgerScrollMemory, memory)
        .sensoryFeedback(.selection, trigger: stepFeedback)
    }

    private func pager(
        size: CGSize,
        spot: LedgerSpot,
        isCovered: Bool,
        freshness: LedgerPagerFreshness
    ) -> some View {
        // 창이 뜨는 바로 그 순간에 안 보이는 화면을 뺀다. 한 박자 늦으면 창이 셋을 다 잰 뒤에 올라온다
        let showsNeighbors = readyFor == freshness && !isCovered
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    // 번호(Int)가 아니라 LedgerPage 로 찾는다. 분석의 구역들이 0, 1, 2 를 id 로 써서 헷갈릴 수 있다
                    ForEach(LedgerPage.allCases, id: \.self) { item in
                        slot(item, showsNeighbors: showsNeighbors)
                            // 화면 하나 = 잰 자리 크기 그대로 (안전 영역 계산에 맡기지 않는다)
                            .frame(width: size.width, height: size.height)
                    }
                }
                .scrollTargetLayout()
            }
            .frame(width: size.width, height: size.height)
            .scrollTargetBehavior(.paging)
            .scrollBounceBehavior(.basedOnSize, axes: .vertical)
            // 가운데 기준: 어느 쪽이든 절반을 넘겼을 때 화면이 바뀐다
            .scrollPosition(id: $position, anchor: .center)
            .scrollIndicators(.hidden)
            .monthPagerTracksScrolling("pager", motion: swipe)
            .opacity(jumpOpacity)
            .onAppear {
                setUp(proxy: proxy, freshness: freshness)
            }
            .onChange(of: position) { _, newValue in
                handleScroll(to: newValue)
            }
            .onChange(of: spot) { oldSpot, newSpot in
                if !newSpot.isActive {
                    followWhileHidden(proxy: proxy)
                } else if !oldSpot.isActive {
                    // 위젯에서 열면 탭과 달과 화면이 한꺼번에 바뀐다. 나타나면서 밀리지 않게 바로 맞춘다
                    becomeActive(proxy: proxy)
                } else {
                    follow(newSpot, proxy: proxy)
                }
            }
            .onChange(of: isCovered) { _, covered in
                if covered {
                    dropNeighbors()
                } else {
                    prepareNeighbors(after: 50)
                }
            }
            .onChange(of: freshness) { _, newValue in
                resetReady(for: newValue)
            }
            // 자리 크기가 바뀌면(실행 직후, 글자 크기) 화면을 다시 맞춘다
            .onChange(of: size) { _, _ in
                align(to: routerSpot, proxy: proxy, force: true)
            }
        }
    }

    @ViewBuilder
    private func slot(_ item: LedgerPage, showsNeighbors: Bool) -> some View {
        let isShown = item == shownPage
        Group {
            if isShown || (showsNeighbors && ready.contains(item)) {
                // 밀려 들어오는 움직임은 달이 바뀔 때만. 화면을 미리 그리거나 버릴 때는 아무 움직임 없이 바로 한다
                ZStack {
                    page(shownMonth, item)
                        .id(shownMonth)
                        .transition(stepTransition)
                }
                .transition(.identity)
            } else {
                Color.clear
            }
        }
        // 막대와 그래프가 안 보이는 데서 혼자 차오르지 않게
        .environment(\.isPageOnScreen, isShown)
        // 미리 그려 둔 옆 화면을 VoiceOver 가 읽지 않게
        .accessibilityHidden(!isShown)
    }

    private var stepTransition: AnyTransition {
        reduceMotion ? AnyTransition.opacity : AnyTransition.sideStep(forward: stepsForward)
    }

    private var shownPage: LedgerPage { position ?? router.ledgerPage }

    private var routerSpot: LedgerSpot {
        LedgerSpot(month: router.month, page: router.ledgerPage, isActive: router.tab == .ledger)
    }

    // MARK: Preparing neighbours

    /// 내용이 바뀌었다: 보고 있는 화면만 남기고, 나머지는 잠잠해진 뒤 다시 그린다.
    private func resetReady(for freshness: LedgerPagerFreshness) {
        dropNeighbors()
        readyFor = freshness
        // 저장한 뒤 숫자가 굴러가고 줄이 들어오는 움직임(약 0.6초)이 다 끝난 다음에 그린다
        prepareNeighbors(after: 850)
    }

    /// 보고 있는 화면만 남긴다
    private func dropNeighbors() {
        tasks.build?.cancel()
        ready = [shownPage]
    }

    /// 안 보이는 화면을 하나씩 미리 그려 둔다. 바로 옆 화면을 먼저, 두 칸 떨어진 화면은 손이 쉴 때만.
    /// 창이 떠 있으면 그리지 않는다. 닫힐 때 다시 불린다.
    /// 버튼으로 닫아 창이 아직 내려가는 중이면 다 내려간 다음에 그린다. 손으로 끌어내렸으면 이미 내려가 있으니 바로 그린다.
    private func prepareNeighbors(after milliseconds: UInt64) {
        let delay = ShellPresentationProbe.hasPresentedScreen ? max(milliseconds, 650) : milliseconds
        tasks.build?.cancel()
        tasks.build = Task { @MainActor in
            await LedgerPagerTasks.pause(delay)
            guard !Task.isCancelled, router.tab == .ledger, router.sheet == nil else { return }
            let center = shownPage
            for item in neighbors(of: center) where !ready.contains(item) {
                await waitWhileBusy(isNextDoor: steps(from: center, to: item) == 1)
                if Task.isCancelled { return }
                ready.insert(item)
                await LedgerPagerTasks.pause(70)
                if Task.isCancelled { return }
            }
        }
    }

    /// 목록을 내려 보는 중에 화면 하나를 그리면 멈칫한다. 손이 쉴 때까지 기다리되 끝없이 기다리지는 않는다 (길어야 6초).
    /// 바로 옆 화면은 옆으로 넘기는 중이면 빈 화면이 보이지 않게 바로 그린다.
    private func waitWhileBusy(isNextDoor: Bool) async {
        for _ in 0..<60 {
            let isBusy: Bool
            if isNextDoor {
                isBusy = lists.isScrolling && !swipe.isScrolling
            } else {
                isBusy = lists.isScrolling || swipe.isScrolling
            }
            if !isBusy || Task.isCancelled { return }
            await LedgerPagerTasks.pause(100)
        }
    }

    private func neighbors(of center: LedgerPage) -> [LedgerPage] {
        let others = LedgerPage.allCases.filter { $0 != center }
        return others.sorted { steps(from: center, to: $0) < steps(from: center, to: $1) }
    }

    private func steps(from first: LedgerPage, to second: LedgerPage) -> Int {
        abs(first.rawValue - second.rawValue)
    }

    // MARK: Sync

    private func setUp(proxy: ScrollViewProxy, freshness: LedgerPagerFreshness) {
        // 다른 탭에 있는 동안 달이나 화면이 바뀌었을 수 있다 → 나타날 때마다 다시 맞춘다
        align(to: routerSpot, proxy: proxy, force: true)
        if readyFor != freshness {
            ready = [shownPage]
            readyFor = freshness
        }
        guard !didSetUp else {
            prepareNeighbors(after: 350)
            return
        }
        didSetUp = true
        Task { @MainActor in
            await LedgerPagerTasks.pause(300)
            isSyncEnabled = true
            // 그동안 위치가 어긋났다면 router 쪽에 맞춘다
            align(to: routerSpot, proxy: proxy, force: false)
            prepareNeighbors(after: 100)
        }
    }

    /// 스크롤 위치가 새 화면으로 넘어갔을 때
    private func handleScroll(to newValue: LedgerPage?) {
        guard let newValue else { return }
        ready.insert(newValue)
        guard isSyncEnabled, slideTarget == nil, router.tab == .ledger, newValue != router.ledgerPage else { return }
        router.showLedgerPage(newValue)
        prepareNeighbors(after: 130)
    }

    /// 가계부를 보는 동안 router 의 달이나 화면이 바뀌었을 때 (손으로 넘긴 결과이든 다른 곳에서 바꾼 것이든)
    private func follow(_ spot: LedgerSpot, proxy: ScrollViewProxy) {
        let isNewMonth = spot.month != shownMonth
        let isNewPage = spot.page != position
        // 손으로 넘긴 경우에는 위치가 이미 그 화면이다
        guard isNewMonth || isNewPage else { return }
        if isNewMonth, router.sheet == nil {
            stepFeedback += 1
        }
        if !isSyncEnabled {
            // 처음 나타나는 중이다. 움직임 없이 맞춘다
            align(to: spot, proxy: proxy, force: false)
        } else if isNewMonth, !isNewPage {
            step(to: spot.month)
        } else if !isNewMonth, !reduceMotion, router.sheet == nil {
            slide(to: spot.page)
        } else {
            // 달과 화면이 함께 바뀌었거나(위젯에서 열 때), 창에 가려 있거나, "동작 줄이기"를 켰다. 밀지 않고 바로 바꾼다
            align(to: spot, proxy: proxy, force: false)
            if router.sheet != nil { dropNeighbors() }
            fadeInAfterJump()
        }
        prepareNeighbors(after: 450)
    }

    /// 다른 달로: 보고 있는 화면만 그 달의 맨 위부터 새로 그려 가는 쪽에서 살짝 밀려 들어오게 한다
    private func step(to month: MonthKey) {
        let isLater = month > shownMonth
        let current = shownPage
        tasks.build?.cancel()
        memory.startOver(in: month)
        // 달을 바꾸는 것과 안 보이는 화면을 버리는 것이 한 번에 일어나야 셋을 다 그리지 않는다
        withAnimation(reduceMotion ? Theme.quick : Motion.settle) {
            stepsForward = isLater
            shownMonth = month
            ready = [current]
        }
    }

    /// 탭을 눌렀을 때: 손으로 넘긴 것처럼 밀려 간다
    private func slide(to target: LedgerPage) {
        ready.insert(target)
        slideTarget = target
        withAnimation(.smooth(duration: 0.34)) {
            position = target
        }
        tasks.slide?.cancel()
        tasks.slide = Task { @MainActor in
            await LedgerPagerTasks.pause(420)
            guard !Task.isCancelled else { return }
            slideTarget = nil
            // 밀려 가는 동안 손으로 붙잡아 다른 화면에 섰으면 보이는 화면을 따른다
            if router.tab == .ledger, let position, position != router.ledgerPage {
                router.showLedgerPage(position)
            }
        }
    }

    /// 다른 탭을 보는 동안에는 그 탭의 움직임에 끼어들지 않게, 잠잠해진 뒤 보고 있던 화면 하나만 맞춰 둔다
    private func followWhileHidden(proxy: ScrollViewProxy) {
        tasks.hidden?.cancel()
        tasks.hidden = Task { @MainActor in
            await LedgerPagerTasks.pause(900)
            let spot = routerSpot
            guard !Task.isCancelled, !spot.isActive else { return }
            guard spot.month != shownMonth || spot.page != position else { return }
            align(to: spot, proxy: proxy, force: true)
        }
    }

    private func becomeActive(proxy: ScrollViewProxy) {
        tasks.hidden?.cancel()
        align(to: routerSpot, proxy: proxy, force: true)
        prepareNeighbors(after: 400)
    }

    private func fadeInAfterJump() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            jumpOpacity = 0
        }
        Task { @MainActor in
            withAnimation(.easeOut(duration: 0.22)) {
                jumpOpacity = 1
            }
        }
    }

    /// 그 달, 그 화면으로 애니메이션 없이 옮긴다.
    /// force 면 위치 값이 같아도 스크롤 뷰를 그 화면에 다시 맞춘다 (탭이 다시 나타날 때).
    private func align(to spot: LedgerSpot, proxy: ScrollViewProxy, force: Bool) {
        let isNewMonth = spot.month != shownMonth
        let isNewPage = spot.page != position
        if isNewMonth {
            memory.startOver(in: spot.month)
        }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if isNewMonth {
                shownMonth = spot.month
                ready = [spot.page]
            } else {
                ready.insert(spot.page)
            }
            if isNewPage {
                position = spot.page
            }
            if isNewPage || force {
                proxy.scrollTo(spot.page, anchor: .top)
            }
        }
    }
}

// MARK: - Pieces

/// `router` 가 가리키는 곳: 어느 달의 어느 화면인지, 가계부 탭을 보고 있는지
private struct LedgerSpot: Equatable {
    var month: MonthKey
    var page: LedgerPage
    var isActive: Bool
}

/// 미리 그려 둔 화면이 아직 쓸 만한지 가르는 값 (내용이 바뀐 횟수, 기준 시각)
private struct LedgerPagerFreshness: Equatable {
    var version: Int
    var now: Date
}

/// 진행 중인 일들. 바뀌어도 화면을 다시 그리지 않도록 상태가 아닌 참조로 둔다.
private final class LedgerPagerTasks {
    var build: Task<Void, Never>?
    var slide: Task<Void, Never>?
    var hidden: Task<Void, Never>?

    static func pause(_ milliseconds: UInt64) async {
        try? await Task.sleep(nanoseconds: milliseconds * 1_000_000)
    }
}

// MARK: - LedgerScrollMemory

/// 요약·내역·분석을 저마다 어디까지 내려 봤는지. 창이 뜨거나 기록을 고치면 안 보이는 화면은 버렸다가 다시 그리는데,
/// 그 화면으로 넘겨 가면 보던 자리에서 이어지게 한다. 달이 바뀌면 잊고 맨 위부터 시작한다.
/// 길이가 조금 달라져도 끝을 넘지 않게 pt 가 아니라 비율로 적는다 (0 = 맨 위, 1 = 맨 아래).
/// 자리는 내려 보는 내내 바뀌므로 화면을 다시 그리게 하지 않는다. 다시 그리는 것은 `historyTopRequests` 뿐이다.
@Observable
final class LedgerScrollMemory {
    @ObservationIgnored private var month: MonthKey
    @ObservationIgnored private var shares: [LedgerPage: Double] = [:]
    /// 내역을 맨 위부터 보여 달라고 한 횟수. 이미 그려 둔 내역은 이 값이 바뀌면 맨 위로 올라간다
    private(set) var historyTopRequests = 0

    init(month: MonthKey) {
        self.month = month
    }

    func startOver(in month: MonthKey) {
        self.month = month
        shares = [:]
    }

    /// 요약의 "전체 내역"과 "N건 더 보기": 전에 내려 둔 자리가 아니라, 오늘 쓴 것이 있는 맨 위부터 보여 준다
    func startHistoryFromTop() {
        shares[.history] = nil
        historyTopRequests += 1
    }

    /// 사라지고 있는 지난번 달의 화면이 보낸 값은 받지 않는다
    func keep(_ share: Double, of page: LedgerPage, in month: MonthKey) {
        guard month == self.month else { return }
        shares[page] = share
    }

    func share(of page: LedgerPage, in month: MonthKey) -> Double {
        guard month == self.month else { return 0 }
        return shares[page] ?? 0
    }

    /// 세로 스크롤 안의 내용이 지금 얼마나 내려가 있는지
    static func share(in content: GeometryProxy) -> Double {
        guard let visible = content.bounds(of: .scrollView(axis: .vertical)) else { return 0 }
        let room = content.size.height - visible.height
        guard room > 1 else { return 0 }
        return Double(min(max(visible.minY / room, 0), 1))
    }
}

private struct LedgerScrollMemoryKey: EnvironmentKey {
    static let defaultValue: LedgerScrollMemory? = nil
}

extension EnvironmentValues {
    /// `LedgerPagePager` 안의 화면들이 내려 본 자리를 적어 두는 곳
    var ledgerScrollMemory: LedgerScrollMemory? {
        get { self[LedgerScrollMemoryKey.self] }
        set { self[LedgerScrollMemoryKey.self] = newValue }
    }
}
