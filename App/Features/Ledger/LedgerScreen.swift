import SwiftUI

/// 가계부 탭.
/// 위쪽 고정 줄(2026년 12월 ‹ ›, 이번 달, 검색, +) 아래로 한 달의 카드가 이어진다.
/// 달은 캘린더 탭과 함께 쓰는 `router.month` 이고, 화살표·달 고르기·좌우로 밀기로 바꾼다.
struct LedgerScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router

    @State private var path: [LedgerDestination] = []
    @State private var showsMonthPicker = false
    @State private var budgetTarget: LedgerBudgetTarget? = nil
    @State private var historyFilter: LedgerHistoryFilter = .all
    /// 직전에 그린 달. 새 달이 어느 쪽에서 밀려 들어올지 정한다.
    @State private var renderedMonth: MonthKey? = nil

    init() {}

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                monthPages
                    .padding(.horizontal, Theme.screenPadding)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
            }
            .background(Theme.background)
            .safeAreaInset(edge: .top, spacing: 0) {
                topBar
            }
            .simultaneousGesture(monthSwipeGesture)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: LedgerDestination.self) { destination in
                destinationView(destination)
            }
            .sheet(isPresented: $showsMonthPicker) {
                MonthPickerSheet(month: monthBinding, currentMonth: store.currentMonth)
                    .shellSecurityCurtain()
            }
            .sheet(item: $budgetTarget) { target in
                budgetSheet(for: target)
                    .shellSecurityCurtain()
            }
            .shellClosesLocalSheets {
                showsMonthPicker = false
                budgetTarget = nil
            }
            .onAppear {
                renderedMonth = router.month
            }
            .onChange(of: router.month) { _, newValue in
                renderedMonth = newValue
            }
        }
    }

    // MARK: - Month pages

    /// 달이 바뀌면 새 페이지가 이동 방향 쪽에서 살짝 밀려 들어오고, 이전 페이지는 옅어지며 사라진다.
    private var monthPages: some View {
        let month = router.month
        let previous = renderedMonth ?? month
        let shift: CGFloat = month >= previous ? 36 : -36
        let insertion = AnyTransition.offset(x: shift, y: 0).combined(with: AnyTransition.opacity)
        let transition = AnyTransition.asymmetric(insertion: insertion, removal: AnyTransition.opacity)
        return ZStack(alignment: .top) {
            LedgerMonthPage(
                month: month,
                historyFilter: $historyFilter,
                onEditBudget: { target in openBudgetEditor(for: target) },
                onNavigate: { destination in path.append(destination) }
            )
            .id(month)
            .transition(transition)
        }
        .animation(Theme.smooth, value: month)
    }

    // MARK: - Top bar

    /// 자리가 모자라면 "이번 달" → "오늘" → 화살표 아이콘 순서로 짧아진다.
    private var topBar: some View {
        let isCurrent = router.month == store.currentMonth
        return ViewThatFits(in: .horizontal) {
            topBarContent(isCurrent: isCurrent, jump: .full)
            topBarContent(isCurrent: isCurrent, jump: .short)
            topBarContent(isCurrent: isCurrent, jump: .icon)
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .padding(.top, 4)
        .frame(maxWidth: .infinity)
        .background {
            topBarBackground
        }
        .animation(Theme.quick, value: isCurrent)
    }

    /// 카드가 머리글 밑에서 뚝 잘리지 않고 옅어지며 사라지게, 바탕 아래쪽을 투명하게 푼다.
    private var topBarBackground: some View {
        VStack(spacing: 0) {
            Theme.background
            LinearGradient(
                colors: [Theme.background, Theme.background.opacity(0)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 14)
        }
        .padding(.bottom, -10)
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
    }

    private func topBarContent(isCurrent: Bool, jump: LedgerJumpStyle) -> some View {
        HStack(spacing: 0) {
            MonthTitleButton(month: router.month) {
                showsMonthPicker = true
            }
            .layoutPriority(1)
            MonthStepButtons(month: monthBinding, bounds: monthBounds)
                .padding(.leading, 2)
            Spacer(minLength: 0)
            if !isCurrent {
                jumpButton(jump)
                    .transition(.opacity)
            }
            GlyphCircleButton("magnifyingglass", label: "검색", style: .raised) {
                router.present(.search)
            }
            HeaderAddButton { kind in
                router.quickAdd(kind, now: Date())
            }
        }
    }

    @ViewBuilder
    private func jumpButton(_ style: LedgerJumpStyle) -> some View {
        switch style {
        case .full:
            JumpToTodayButton("이번 달") {
                goToCurrentMonth()
            }
            .padding(.trailing, 4)
        case .short:
            JumpToTodayButton("오늘") {
                goToCurrentMonth()
            }
        case .icon:
            GlyphCircleButton("arrow.uturn.backward", label: "이번 달로", style: .raised) {
                goToCurrentMonth()
            }
        }
    }

    // MARK: - Month navigation

    /// 캘린더 탭과 같은 범위 (이번 달 ±120개월)
    private var monthBounds: ClosedRange<MonthKey> {
        let current = store.currentMonth
        return current.adding(months: -120)...current.adding(months: 120)
    }

    /// router.goTo(month:) 를 거쳐야 캘린더의 선택한 날도 함께 맞춰진다.
    private var monthBinding: Binding<MonthKey> {
        Binding(
            get: { router.month },
            set: { newValue in router.goTo(month: newValue, now: store.now) }
        )
    }

    private func goToCurrentMonth() {
        withAnimation(Theme.snappy) {
            router.goToToday(now: store.now)
        }
    }

    /// 가로로 민 경우만 달을 바꾼다. 세로 스크롤은 그대로 두고(simultaneous), 손을 뗐을 때만 판단한다.
    /// 햅틱은 MonthStepButtons 가 달이 바뀔 때마다 알아서 준다.
    private var monthSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                handleSwipe(translation: value.translation, predicted: value.predictedEndTranslation)
            }
    }

    private func handleSwipe(translation: CGSize, predicted: CGSize) {
        let dx = translation.width
        let dy = translation.height
        let horizontal = abs(dx)
        // 비스듬한 세로 스크롤은 무시 (가로가 세로의 1.6배 이상일 때만)
        guard horizontal > abs(dy) * 1.6 else { return }
        // 충분히 밀었거나, 짧아도 같은 방향으로 휙 넘긴 경우
        let sameDirection = (predicted.width < 0) == (dx < 0)
        let isFlick = horizontal > 36 && abs(predicted.width) > 180 && sameDirection
        guard horizontal > 72 || isFlick else { return }
        let delta = dx < 0 ? 1 : -1
        let target = router.month.adding(months: delta)
        guard monthBounds.contains(target) else { return }
        withAnimation(Theme.snappy) {
            router.goTo(month: target, now: store.now)
        }
    }

    // MARK: - Destinations

    @ViewBuilder
    private func destinationView(_ destination: LedgerDestination) -> some View {
        switch destination {
        case .category(let categoryID, let kind, let month):
            CategoryDetailView(categoryID: categoryID, kind: kind, month: month)
        case .paymentMethod(let methodID, let month):
            PaymentMethodDetailView(methodID: methodID, month: month)
        case .recurringRules:
            // 관리 탭으로 건너가지 않고 가계부 안에서 바로 연다
            RecurringRulesView()
                .toolbar(.visible, for: .navigationBar)
        }
    }

    // MARK: - Budget

    private func openBudgetEditor(for month: MonthKey) {
        let settings = store.settings
        budgetTarget = LedgerBudgetTarget(
            month: month,
            currentBudget: settings.budget(for: month),
            appliesOnlyToMonth: settings.hasOverride(for: month)
        )
    }

    private func budgetSheet(for target: LedgerBudgetTarget) -> some View {
        let isNew = target.currentBudget <= 0
        let title = isNew ? "한 달에 얼마를 쓸까요?" : "예산을 얼마로 바꿀까요?"
        let message = target.appliesOnlyToMonth
            ? DateText.monthShort(target.month) + "에만 따로 정한 예산이에요"
            : "매달 같은 예산으로 적용돼요"
        return AmountInputSheet(
            title: title,
            message: message,
            initialAmount: max(0, target.currentBudget),
            confirmTitle: isNew ? "예산 정하기" : "저장",
            allowsZero: false,
            // 관리 탭의 예산 입력과 같은 빠른 입력 (+5만 +10만 +50만 +100만)
            quickAmounts: ManageBudgetQuickAmounts.values
        ) { amount in
            saveBudget(amount, target: target)
        }
    }

    private func saveBudget(_ amount: Won, target: LedgerBudgetTarget) {
        if target.appliesOnlyToMonth {
            store.setBudget(amount, for: target.month)
        } else {
            store.setDefaultBudget(amount)
        }
        Haptics.success()
        store.showToast("예산을 " + WonFormat.full(amount) + "으로 정했어요", systemImage: "checkmark.circle.fill")
    }
}

/// 이번 달로 돌아가는 버튼의 길이
private enum LedgerJumpStyle {
    case full
    case short
    case icon
}

// MARK: - Navigation value

/// 가계부 탭에서 밀어 넣는 상세 화면
enum LedgerDestination: Hashable {
    case category(categoryID: UUID?, kind: TransactionKind, month: MonthKey)
    case paymentMethod(methodID: UUID, month: MonthKey)
    /// 반복 내역 관리 (관리 탭의 화면을 그대로 쓴다)
    case recurringRules
}

/// 예산 시트에 넘기는 값
private struct LedgerBudgetTarget: Identifiable {
    let month: MonthKey
    let currentBudget: Won
    /// 그 달만 따로 정한 예산인지 (아니면 매달 기본 예산을 바꾼다)
    let appliesOnlyToMonth: Bool

    var id: String { month.id }
}

#Preview {
    LedgerScreen()
        .environment(AppStore.preview)
        .environment(AppRouter())
}
