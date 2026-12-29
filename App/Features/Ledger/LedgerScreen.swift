import SwiftUI

/// 가계부 탭.
/// 위쪽 고정 줄(2026년 12월 ‹ ›, 이번 달, 검색, +)과 요약·내역·분석 탭 아래로 그 달의 내용이 이어진다.
/// 옆으로 밀면 요약·내역·분석을 오간다. 달은 바뀌지 않는다 (사용자 요청 2026-12-29, `LedgerPagePager`).
/// 달은 캘린더 탭과 함께 쓰는 `router.month` 이고, 화살표·달 고르기·"이번 달"로만 바꾼다.
/// 달을 바꿔도 보던 탭과 내역 조건은 그대로 남는다.
struct LedgerScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router

    @State private var path: [LedgerDestination] = []
    @State private var showsMonthPicker = false
    @State private var budgetTarget: LedgerBudgetTarget? = nil
    @State private var historyScope = LedgerHistoryScope()

    init() {}

    var body: some View {
        NavigationStack(path: $path) {
            pages
                .clearsTabBar()
                .background(Theme.background.ignoresSafeArea())
                .safeAreaInset(edge: .top, spacing: 0) {
                    topBar
                }
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: LedgerDestination.self) { destination in
                    destinationView(destination)
                        .clearsTabBar()
                }
                .onChange(of: router.firstScreenRequests) { _, _ in
                    guard router.tab == .ledger, !path.isEmpty else { return }
                    path.removeAll()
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
        }
    }

    // MARK: - Pages

    /// 요약·내역·분석을 저마다 따로 위아래로 내려 본다. 탭 바 밑으로 내용이 비치도록 화면 맨 아래까지 펴고,
    /// 마지막 줄이 탭 바에 가리지 않을 만큼의 여백은 페이지에 넘긴다.
    private var pages: some View {
        GeometryReader { geometry in
            let bottomInset = geometry.safeAreaInsets.bottom
            LedgerPagePager(initialMonth: router.month, initialPage: router.ledgerPage) { month, page in
                LedgerMonthPage(
                    month: month,
                    page: page,
                    bottomInset: bottomInset,
                    historyScope: historyScope,
                    onScope: { newValue in historyScope = newValue },
                    onShowPage: { target in router.showLedgerPage(target) },
                    onEditBudget: { target in openBudgetEditor(for: target) },
                    onNavigate: { destination in path.append(destination) }
                )
                .equatable()
            }
            .ignoresSafeArea(.container, edges: .bottom)
        }
    }

    // MARK: - Top bar

    /// 자리가 모자라면 "이번 달" → "오늘" → 화살표 아이콘 순서로 짧아진다.
    private var topBar: some View {
        let isCurrent = router.month == store.currentMonth
        return VStack(spacing: 4) {
            ViewThatFits(in: .horizontal) {
                topBarContent(isCurrent: isCurrent, jump: .full)
                topBarContent(isCurrent: isCurrent, jump: .short)
                topBarContent(isCurrent: isCurrent, jump: .icon)
            }
            .padding(.leading, 20)
            // + 원(40, 눌리는 자리 44)의 오른쪽 끝을 아래 본문의 끝(20)에 맞춘다 (캘린더와 같다)
            .padding(.trailing, 18)
            LedgerTabs()
                .padding(.horizontal, 20)
        }
        .padding(.top, 4)
        .frame(maxWidth: .infinity)
        .background {
            topBarBackground
        }
        .animation(Theme.quick, value: isCurrent)
    }

    /// 내용은 탭 밑의 가는 선에서 가려진다. 선 위로 글자가 비치지 않게 바탕을 꽉 채우고,
    /// 머리글의 빈 자리를 눌렀을 때 밑에 깔린 줄이 눌리지 않게 여기서 받는다.
    private var topBarBackground: some View {
        Theme.background
            .ignoresSafeArea(edges: .top)
    }

    private func topBarContent(isCurrent: Bool, jump: LedgerJumpStyle) -> some View {
        HStack(spacing: 0) {
            MonthTitleButton(month: router.month) {
                showsMonthPicker = true
            }
            .layoutPriority(1)
            MonthStepButtons(month: monthBinding, bounds: monthBounds)
            Spacer(minLength: 0)
            if !isCurrent {
                jumpButton(jump)
                    .transition(.opacity)
            }
            HStack(spacing: GlyphCircleButton.headerSpacing) {
                GlyphCircleButton("magnifyingglass", label: "검색", style: .header) {
                    router.present(.search)
                }
                HeaderAddButton { kind in
                    router.quickAdd(kind, now: Date())
                }
            }
        }
    }

    @ViewBuilder
    private func jumpButton(_ style: LedgerJumpStyle) -> some View {
        switch style {
        case .full:
            // 작은 모양이라야 390pt 폭에서도 "이번 달"이 다 들어간다
            JumpToTodayButton("이번 달", isCompact: true) {
                goToCurrentMonth()
            }
            .padding(.trailing, 4)
        case .short:
            JumpToTodayButton("오늘", isCompact: true) {
                goToCurrentMonth()
            }
        case .icon:
            GlyphCircleButton("arrow.uturn.backward", label: "이번 달로", style: .header) {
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

    // MARK: - Destinations

    @ViewBuilder
    private func destinationView(_ destination: LedgerDestination) -> some View {
        switch destination {
        case .category(let categoryID, let kind, let month):
            CategoryDetailView(categoryID: categoryID, kind: kind, month: month)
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
