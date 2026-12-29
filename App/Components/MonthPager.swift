import SwiftUI

// MARK: - MonthPager

/// 좌우로 넘기는 달 화면 (이번 달 ±120개월). 캘린더가 쓴다.
/// 가계부도 썼지만, 거기서 옆으로 밀면 이제 달이 아니라 요약·내역·분석을 오간다 (`LedgerPagePager`, 사용자 요청 2026-12-29).
/// 그쪽도 아래와 같은 방법으로 넘기니, 여기서 배운 것이 달라지면 함께 고친다.
///
/// 넘길 때 늦거나 끊기지 않게 (사용자 요청 2026-12-27):
/// - 화면이 손가락을 그대로 따라온다. 손을 뗀 뒤에 달을 바꾸는 방식이 아니다.
/// - 보고 있는 달의 앞뒤 달은 손이 쉬는 동안 하나씩 미리 그려 둔다. 넘기는 도중에는 새로 그리지 않는다.
/// - 내용이 바뀌면(저장·삭제) 보고 있는 달만 바로 고치고, 미리 그려 둔 달은 버렸다가 나중에 다시 그린다.
/// - 다른 탭에 가려져 있을 때는 달이 바뀌어도 따라 그리지 않고, 잠잠해지면 그 달 하나만 맞춰 둔다.
/// - 창(`router.sheet`)이 뜨면 옆 달을 내려놓고, 닫힌 뒤에 다시 그려 둔다. 창을 여닫을 때마다 뒤 화면 전체의 글자와
///   자리를 다시 재서, 그려 둔 달이 많을수록 창이 늦게 떴다 (가계부에서 잰 값: 창 하나를 여는 일의 절반이 넘었다).
///
/// `router.month` 와 맞추기:
/// - 손으로 넘기면 절반을 넘는 순간 `router.goTo(month:)`.
/// - ‹ › 버튼처럼 한 달만 옮기면 넘기듯 밀려 간다. 멀리 건너뛰면(달 고르기, 오늘) 그 달이 옅게 피어난다.
///
/// `page` 는 같은 달이면 다시 그리지 않도록 `Equatable` 뷰에 `.equatable()` 을 붙여 넘긴다.
///
///     MonthPager(tab: .calendar, initialMonth: router.month, currentMonth: store.currentMonth) { month in
///         CalMonthPage(month: month, …).equatable()
///     }
struct MonthPager<Page: View>: View {
    private let tab: AppTab
    private let reach: Int
    private let contentKey: Int
    private let page: (MonthKey) -> Page

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 페이지 번호 radius 에 해당하는 달
    @State private var anchor: MonthKey
    /// 보이는 페이지 번호
    @State private var position: Int?
    /// 그려 둔 페이지 번호들. `readyFor` 가 지금 내용과 같을 때만 쓴다
    @State private var ready: Set<Int> = []
    @State private var readyFor: MonthPagerFreshness? = nil
    /// 처음 나타난 직후 잠깐은 스크롤 위치 보고를 무시한다 (첫 배치 중의 보고로 달이 바뀌지 않게)
    @State private var isSyncEnabled = false
    @State private var didSetUp = false
    /// 버튼으로 밀려 가는 중인 페이지. 가는 동안의 위치 보고는 무시한다
    @State private var slideTarget: Int? = nil
    /// 건너뛴 달이 피어나듯 나타나게 하는 투명도
    @State private var jumpOpacity: Double = 1
    /// 바뀔 때마다 가벼운 햅틱
    @State private var stepFeedback = 0
    @State private var motion = MonthPagerMotion()

    /// - Parameters:
    ///   - tab: 이 화면이 있는 탭. 다른 탭을 보고 있을 때는 따라 그리지 않는다
    ///   - initialMonth: 처음 보여 줄 달
    ///   - currentMonth: 이번 달 (범위의 가운데)
    ///   - reach: 앞뒤로 미리 그려 둘 달 수
    ///   - contentKey: 달마다 보여 주는 내용의 종류 (캘린더의 보기 방식). 바뀌면 보고 있는 달만 바로 그리고 옆 달은 나중에 그린다
    ///   - page: 한 달 화면
    init(
        tab: AppTab,
        initialMonth: MonthKey,
        currentMonth: MonthKey,
        reach: Int = 2,
        contentKey: Int = 0,
        @ViewBuilder page: @escaping (MonthKey) -> Page
    ) {
        self.tab = tab
        self.reach = max(1, reach)
        self.contentKey = contentKey
        self.page = page
        let offset = currentMonth.months(to: initialMonth)
        if abs(offset) <= MonthPagerRange.radius {
            _anchor = State(initialValue: currentMonth)
            _position = State(initialValue: MonthPagerRange.radius + offset)
        } else {
            _anchor = State(initialValue: initialMonth)
            _position = State(initialValue: MonthPagerRange.radius)
        }
    }

    var body: some View {
        let month = router.month
        let isActive = router.tab == tab
        let isCovered = isActive && router.sheet != nil
        let freshness = MonthPagerFreshness(version: store.version, now: store.now, contentKey: contentKey)
        return GeometryReader { geometry in
            let size = geometry.size
            // 크기를 아직 모르는 첫 배치에서는 그리지 않는다
            if size.width > 1, size.height > 1 {
                pager(size: size, month: month, isActive: isActive, isCovered: isCovered, freshness: freshness)
            }
        }
        .environment(\.monthPagerMotion, motion)
        .sensoryFeedback(.selection, trigger: stepFeedback)
    }

    private func pager(
        size: CGSize,
        month: MonthKey,
        isActive: Bool,
        isCovered: Bool,
        freshness: MonthPagerFreshness
    ) -> some View {
        // 창이 뜨는 바로 그 순간에 옆 달을 뺀다. 한 박자 늦으면 창이 옆 달까지 다 잰 뒤에 올라온다
        let showsNeighbors = readyFor == freshness && !isCovered
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(0..<MonthPagerRange.pageCount, id: \.self) { index in
                        slot(index, showsNeighbors: showsNeighbors)
                            // 페이지 = 잰 자리 크기 그대로 (안전 영역 계산에 맡기지 않는다)
                            .frame(width: size.width, height: size.height)
                    }
                }
                .scrollTargetLayout()
            }
            .frame(width: size.width, height: size.height)
            .scrollTargetBehavior(.paging)
            .scrollBounceBehavior(.basedOnSize, axes: .vertical)
            // 가운데 기준: 앞뒤 어느 쪽이든 절반을 넘겼을 때 달이 바뀐다
            .scrollPosition(id: $position, anchor: .center)
            .scrollIndicators(.hidden)
            .monthPagerTracksScrolling("pager", motion: motion)
            .opacity(jumpOpacity)
            .onAppear {
                setUp(proxy: proxy, freshness: freshness)
            }
            .onChange(of: position) { _, newValue in
                handleScroll(to: newValue)
            }
            .onChange(of: month) { _, newMonth in
                handleRouterMonth(newMonth, proxy: proxy)
            }
            .onChange(of: isActive) { _, active in
                if active {
                    becomeActive(proxy: proxy)
                }
            }
            .onChange(of: isCovered) { _, covered in
                if covered {
                    dropNeighbors()
                } else {
                    // 버튼으로 닫으면 창이 다 내려간 다음에 그린다. 손으로 끌어내렸으면 이미 내려가 있으니 바로 그린다
                    prepareNeighbors(after: ShellPresentationProbe.hasPresentedScreen ? 650 : 50)
                }
            }
            .onChange(of: freshness) { _, newValue in
                resetReady(for: newValue)
            }
            // 자리 크기가 바뀌면(실행 직후, 금액 줄 켜고 끄기, 글자 크기) 페이지를 다시 맞춘다
            .onChange(of: size) { _, _ in
                align(to: router.month, proxy: proxy, force: true)
            }
        }
    }

    @ViewBuilder
    private func slot(_ index: Int, showsNeighbors: Bool) -> some View {
        let isShown = index == position
        Group {
            if isShown || (showsNeighbors && ready.contains(index)) {
                page(month(at: index))
                    // 버리는 옆 달은 옅어지기를 기다리지 않고 바로 지운다. 움직이는 동안 그릴 것이 줄어든다
                    .transition(.identity)
            } else {
                Color.clear
            }
        }
        // 미리 그려 둔 옆 달을 VoiceOver 가 읽지 않게
        .accessibilityHidden(!isShown)
    }

    // MARK: Index math

    private func month(at index: Int) -> MonthKey {
        anchor.adding(months: index - MonthPagerRange.radius)
    }

    /// 범위를 벗어나도 그대로 돌려준다
    private func index(of month: MonthKey) -> Int {
        MonthPagerRange.radius + anchor.months(to: month)
    }

    // MARK: Preparing neighbours

    /// 내용이 바뀌었다: 보고 있는 달만 남기고, 옆 달은 잠잠해진 뒤 다시 그린다.
    private func resetReady(for freshness: MonthPagerFreshness) {
        dropNeighbors()
        readyFor = freshness
        // 저장한 뒤 숫자가 굴러가거나 보기 방식이 바뀌는 움직임(약 0.6초)이 다 끝난 다음에 그린다
        prepareNeighbors(after: 850)
    }

    /// 보고 있는 달만 남긴다
    private func dropNeighbors() {
        motion.buildTask?.cancel()
        ready = Set([position].compactMap { $0 })
    }

    /// 앞뒤 달을 하나씩 미리 그려 둔다. 바로 옆 달을 먼저, 그다음 달은 손이 쉴 때만.
    /// 창이 떠 있으면 그리지 않는다. 닫힐 때 다시 불린다.
    private func prepareNeighbors(after milliseconds: UInt64) {
        motion.buildTask?.cancel()
        motion.buildTask = Task { @MainActor in
            await MonthPagerMotion.pause(milliseconds)
            guard !Task.isCancelled, router.tab == tab, router.sheet == nil, let center = position else { return }
            for distance in 1...reach {
                for index in [center + distance, center - distance]
                where MonthPagerRange.indices.contains(index) && !ready.contains(index) {
                    var waits = 0
                    while distance > 1, motion.isScrolling, waits < 60 {
                        await MonthPagerMotion.pause(100)
                        if Task.isCancelled { return }
                        waits += 1
                    }
                    ready.insert(index)
                    await MonthPagerMotion.pause(70)
                    if Task.isCancelled { return }
                }
            }
            let kept = ready.filter { abs($0 - center) <= reach + 1 }
            if kept.count != ready.count {
                ready = kept
            }
        }
    }

    // MARK: Sync

    private func setUp(proxy: ScrollViewProxy, freshness: MonthPagerFreshness) {
        // 다른 탭에 있는 동안 달이 바뀌었을 수 있다 → 나타날 때마다 그 달 페이지로 다시 맞춘다
        align(to: router.month, proxy: proxy, force: true)
        if readyFor != freshness {
            ready = Set([position].compactMap { $0 })
            readyFor = freshness
        }
        guard !didSetUp else {
            prepareNeighbors(after: 350)
            return
        }
        didSetUp = true
        Task { @MainActor in
            await MonthPagerMotion.pause(300)
            isSyncEnabled = true
            // 그동안 위치가 어긋났다면 router 쪽에 맞춘다
            align(to: router.month, proxy: proxy, force: false)
            prepareNeighbors(after: 100)
        }
    }

    /// 스크롤 위치가 새 페이지로 넘어갔을 때
    private func handleScroll(to newValue: Int?) {
        guard let newValue else { return }
        ready.insert(newValue)
        guard isSyncEnabled, slideTarget == nil, router.tab == tab else { return }
        let target = month(at: newValue)
        guard target != router.month else { return }
        router.goTo(month: target, now: store.now)
        prepareNeighbors(after: 130)
    }

    /// router.month 가 바뀌었을 때 (넘긴 결과이든 다른 곳에서 바꾼 것이든)
    private func handleRouterMonth(_ newMonth: MonthKey, proxy: ScrollViewProxy) {
        guard router.tab == tab else {
            followWhileHidden(proxy: proxy)
            return
        }
        if router.sheet == nil {
            stepFeedback += 1
        }
        let target = index(of: newMonth)
        // 손으로 넘긴 경우에는 위치가 이미 그 달이다
        guard position != target else { return }
        // 창이 떠 있는 동안에는 옆 달을 내려놓아서 밀 수 없다. 건너뛸 때처럼 그 달이 피어난다
        if isSyncEnabled, !reduceMotion, router.sheet == nil, MonthPagerRange.indices.contains(target),
           let position, abs(target - position) == 1 {
            slide(to: target, proxy: proxy)
        } else {
            align(to: newMonth, proxy: proxy, force: false)
            // 떠나온 달이 남아 있으면 창이 닫히기 시작하는 순간에 그 달을 새로 그린다
            if router.sheet != nil { dropNeighbors() }
            fadeInAfterJump()
        }
        prepareNeighbors(after: 450)
    }

    /// 한 달만 옮길 때: 손으로 넘긴 것처럼 밀려 간다
    private func slide(to target: Int, proxy: ScrollViewProxy) {
        ready.insert(target)
        slideTarget = target
        withAnimation(.smooth(duration: 0.34)) {
            position = target
        }
        motion.slideTask?.cancel()
        motion.slideTask = Task { @MainActor in
            await MonthPagerMotion.pause(420)
            guard !Task.isCancelled else { return }
            slideTarget = nil
            align(to: router.month, proxy: proxy, force: false)
        }
    }

    /// 다른 탭을 보는 동안에는 달을 넘기는 데 끼어들지 않게, 잠잠해진 뒤 그 달 하나만 맞춰 둔다
    private func followWhileHidden(proxy: ScrollViewProxy) {
        motion.hiddenTask?.cancel()
        motion.hiddenTask = Task { @MainActor in
            await MonthPagerMotion.pause(900)
            guard !Task.isCancelled, router.tab != tab else { return }
            align(to: router.month, proxy: proxy, force: true)
        }
    }

    private func becomeActive(proxy: ScrollViewProxy) {
        motion.hiddenTask?.cancel()
        align(to: router.month, proxy: proxy, force: true)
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

    /// 그 달 페이지로 애니메이션 없이 옮긴다. 범위(±120개월)를 벗어나면 그 달을 새 기준으로 삼는다.
    /// force 면 위치 값이 같아도 스크롤 뷰를 그 페이지에 다시 맞춘다 (화면에 다시 나타날 때).
    private func align(to target: MonthKey, proxy: ScrollViewProxy, force: Bool) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            var targetIndex = index(of: target)
            if !MonthPagerRange.indices.contains(targetIndex) {
                anchor = target
                targetIndex = MonthPagerRange.radius
                ready = []
            }
            let changed = position != targetIndex
            if changed {
                position = targetIndex
            }
            ready.insert(targetIndex)
            if changed || force {
                // 세로는 페이지 위 끝에 맞춘다. 높이가 잠깐 어긋나도 첫 줄이 위로 밀려 가려지지 않는다
                proxy.scrollTo(targetIndex, anchor: .top)
            }
        }
    }
}

// MARK: - Pieces

private enum MonthPagerRange {
    static let radius = 120
    static let pageCount = radius * 2 + 1
    static let indices = 0..<pageCount
}

/// 미리 그려 둔 달이 아직 쓸 만한지 가르는 값 (내용이 바뀐 횟수, 기준 시각, 내용의 종류)
private struct MonthPagerFreshness: Equatable {
    var version: Int
    var now: Date
    var contentKey: Int
}

/// 넘기는 중인지와 진행 중인 일들. 바뀌어도 화면을 다시 그리지 않도록 상태가 아닌 참조로 둔다.
final class MonthPagerMotion {
    private var scrolling: Set<String> = []
    fileprivate var buildTask: Task<Void, Never>?
    fileprivate var slideTask: Task<Void, Never>?
    fileprivate var hiddenTask: Task<Void, Never>?

    var isScrolling: Bool { !scrolling.isEmpty }

    func set(_ isScrolling: Bool, for name: String) {
        if isScrolling {
            scrolling.insert(name)
        } else {
            scrolling.remove(name)
        }
    }

    fileprivate static func pause(_ milliseconds: UInt64) async {
        try? await Task.sleep(nanoseconds: milliseconds * 1_000_000)
    }
}

private struct MonthPagerMotionKey: EnvironmentKey {
    static let defaultValue: MonthPagerMotion? = nil
}

extension EnvironmentValues {
    /// 이 화면을 담고 있는 `MonthPager` 나 `LedgerPagePager` 의 움직임 (안쪽 세로 스크롤도 알려 주려고 쓴다)
    var monthPagerMotion: MonthPagerMotion? {
        get { self[MonthPagerMotionKey.self] }
        set { self[MonthPagerMotionKey.self] = newValue }
    }
}

extension View {
    /// 이 스크롤 뷰가 움직이는 동안에는 `MonthPager` 가 먼 달을(`LedgerPagePager` 는 옆 화면을) 미리 그리지 않게 알린다 (iOS 18 이상)
    @ViewBuilder
    func monthPagerTracksScrolling(_ name: String, motion: MonthPagerMotion?) -> some View {
        if #available(iOS 18.0, *) {
            onScrollPhaseChange { _, phase in
                motion?.set(phase != .idle, for: name)
            }
        } else {
            self
        }
    }
}
