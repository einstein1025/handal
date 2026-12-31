import SwiftUI
import UserNotifications

/// 설정 탭 (코드 이름은 manage). 회색 상자로 묶은 목록, 회색 선 아이콘, 제목과 설명 두 줄 (머니차곡 설정 참고).
/// 맨 위에 이번 달 예산 요약, 그 아래 가계부(예산·결제수단·고정 지출·수입·카테고리)로 들어가는 줄과
/// 화면·알림·보안·데이터 설정, 도움말, 앱 정보.
struct ManageScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase

    /// 예산이 없을 때 요약 카드에서 바로 예산 정하기
    @State private var showsBudgetInput = false
    /// 기기 설정에서 알림이 꺼져 있는지 (알림 구역의 안내 상자)
    @State private var notificationsDenied = false
    /// 들어간 화면들 (화면 캡처 모드에서는 예산·결제수단 같은 화면에서 바로 시작한다)
    @State private var path = ManageScreen.initialPath()

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Group {
                    summarySection
                    ledgerSection
                    displaySection
                    ManageNotificationSection(notificationsDenied: $notificationsDenied)
                    ManageSecuritySection()
                    ManageDataSection()
                    helpSection
                    infoSection
                }
                .listRowBackground(Theme.card)
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .clearsTabBar()
            .background(Theme.background)
            .tint(Theme.accentText)
            .navigationTitle("설정")
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(for: ManageRoute.self) { route in
                destination(for: route)
                    .clearsTabBar()
            }
            .onChange(of: router.firstScreenRequests) { _, _ in
                // 열려 있는 설정 탭을 또 누르면 첫 화면으로
                guard router.tab == .manage, !path.isEmpty else { return }
                path = NavigationPath()
            }
            .sheet(isPresented: $showsBudgetInput) {
                budgetInputSheet
                    .manageSheetChrome(store: store, router: router)
            }
            .shellClosesLocalSheets {
                showsBudgetInput = false
            }
            .task {
                await refreshNotificationStatus()
            }
            .onChange(of: scenePhase) { _, newPhase in
                // 설정 앱에서 알림을 켜고 돌아왔을 때 안내 상자를 바로 거둔다
                guard newPhase == .active else { return }
                Task { await refreshNotificationStatus() }
            }
        }
    }

    /// 처음 보여 줄 화면. 평소에는 관리 목록이고, 화면 캡처 모드(Debug 빌드)에서만 안쪽 화면으로 바로 들어간다.
    private static func initialPath() -> NavigationPath {
        var path = NavigationPath()
        #if DEBUG
        switch ScreenshotMode.scene {
        case .budget?: path.append(ManageRoute.budget)
        case .payments?: path.append(ManageRoute.paymentMethods)
        case .recurring?: path.append(ManageRoute.recurring)
        case .categories?: path.append(ManageRoute.categories)
        case .lockGuide?: path.append(ManageRoute.lockGuide)
        default: break
        }
        #endif
        return path
    }

    // MARK: - Summary

    private var summarySection: some View {
        let status = store.budgetStatus(for: store.currentMonth)
        return Section {
            if status.hasBudget {
                NavigationLink(value: ManageRoute.budget) {
                    ManageBudgetSummary(status: status)
                }
            } else {
                Button {
                    showsBudgetInput = true
                } label: {
                    ManageBudgetPrompt()
                }
            }
        }
    }

    private var budgetInputSheet: some View {
        let appStore = store
        return AmountInputSheet(
            title: "한 달에 얼마를 쓸까요?",
            message: "매달 1일에 이 금액으로 새로 시작해요",
            initialAmount: appStore.settings.defaultMonthlyBudget,
            confirmTitle: "예산 정하기",
            allowsZero: false,
            quickAmounts: ManageBudgetQuickAmounts.values
        ) { amount in
            appStore.setDefaultBudget(amount)
            // 이번 달만 0원으로 따로 정해 둔 경우에도 바로 예산이 생기도록 그 달 설정을 지운다
            let month = appStore.currentMonth
            if appStore.settings.hasOverride(for: month) {
                appStore.setBudget(nil, for: month)
            }
            Haptics.success()
            appStore.showToast("매달 예산을 " + WonFormat.full(amount) + "으로 정했어요", systemImage: "checkmark.circle.fill")
        }
    }

    // MARK: - 가계부

    private var ledgerSection: some View {
        Section {
            NavigationLink(value: ManageRoute.budget) {
                ManageRowLabel("매달 예산", detail: "한 달에 쓸 돈", symbol: "chart.pie", value: budgetValue)
            }
            NavigationLink(value: ManageRoute.paymentMethods) {
                ManageRowLabel("결제수단", detail: "쓰는 카드와 현금", symbol: "creditcard", value: paymentValue)
            }
            NavigationLink(value: ManageRoute.recurring) {
                ManageRowLabel(RecurringRule.groupName, detail: "매달 저절로 적히는 돈", symbol: "repeat", value: recurringValue)
            }
            NavigationLink(value: ManageRoute.categories) {
                ManageRowLabel("카테고리", detail: "쓴 곳을 나누는 이름과 아이콘", symbol: "square.grid.2x2", value: categoryValue)
            }
        } header: {
            Text("가계부")
        }
    }

    private var budgetValue: String {
        let amount = store.settings.defaultMonthlyBudget
        return amount > 0 ? WonFormat.full(amount) : "정하지 않음"
    }

    private var paymentValue: String {
        let count = store.activeCards.count
        return count > 0 ? "카드 " + String(count) + "장" : "현금만"
    }

    private var recurringValue: String {
        let rules = store.data.recurringRules
        guard !rules.isEmpty else { return "없음" }
        let activeCount = rules.filter { $0.isActive }.count
        return activeCount > 0 ? String(activeCount) + "개 사용 중" : "모두 일시정지"
    }

    private var categoryValue: String {
        let count = store.categories(for: .expense).count + store.categories(for: .income).count
        return String(count) + "개"
    }

    // MARK: - 화면

    private var displaySection: some View {
        Section {
            Picker(selection: appearanceBinding) {
                ForEach(AppAppearance.allCases) { appearance in
                    Text(appearance.displayName).tag(appearance)
                }
            } label: {
                ManageRowLabel("화면 모드", detail: "위젯은 아이폰 설정을 따라가요", symbol: "sun.max")
            }
            .pickerStyle(.menu)
            .tint(Theme.textSecondary)

            Picker(selection: weekStartBinding) {
                Text("일요일").tag(false)
                Text("월요일").tag(true)
            } label: {
                ManageRowLabel("한 주 시작", detail: "달력의 맨 왼쪽 요일", symbol: "calendar")
            }
            .pickerStyle(.menu)
            .tint(Theme.textSecondary)

            Toggle(isOn: settingBinding(\.showAmountsInCalendar)) {
                ManageRowLabel("달력에 금액 표시", detail: "날짜 아래에 쓴 돈과 들어온 돈을 적어요", symbol: "wonsign.circle")
            }
            .tint(Theme.accentStrong)
            Toggle(isOn: settingBinding(\.showHolidays)) {
                ManageRowLabel("공휴일 표시", detail: "빨간 날과 이름을 보여 줘요", symbol: "flag")
            }
            .tint(Theme.accentStrong)
        } header: {
            Text("화면")
        }
    }

    private var appearanceBinding: Binding<AppAppearance> {
        Binding(
            get: { store.settings.appearance },
            set: { newValue in
                store.updateSettings { $0.appearance = newValue }
            }
        )
    }

    private var weekStartBinding: Binding<Bool> {
        Binding(
            get: { store.settings.weekStartsOnMonday },
            set: { newValue in
                store.updateSettings { $0.weekStartsOnMonday = newValue }
            }
        )
    }

    private func settingBinding(_ keyPath: WritableKeyPath<AppSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { store.settings[keyPath: keyPath] },
            set: { newValue in
                store.updateSettings { $0[keyPath: keyPath] = newValue }
            }
        )
    }

    // MARK: - 도움말

    private var helpSection: some View {
        Section {
            NavigationLink(value: ManageRoute.lockGuide) {
                ManageRowLabel("잠금 화면에서 빠른 입력", detail: "위젯이나 버튼을 넣는 방법", symbol: "questionmark.circle")
            }
        } header: {
            Text("도움말")
        }
    }

    // MARK: - 정보

    private var infoSection: some View {
        Section {
            ManageRowLabel("버전", symbol: "info.circle", value: versionText)
            ManageRowLabel(
                "위젯 연결",
                symbol: "rectangle.3.group",
                value: store.sharesDataWithWidgets ? "연결됨" : "연결 안 됨"
            )
            if !store.sharesDataWithWidgets && !store.isPreview {
                Text("앱과 위젯이 데이터를 함께 쓰지 못하고 있어요. 앱은 그대로 쓸 수 있지만 위젯에는 내용이 보이지 않아요. 설치 안내서의 '위젯이 비어 보일 때'를 확인해 주세요.")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            Text("정보")
        } footer: {
            ManageBrandFooter()
        }
    }

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? ""
        if build.isEmpty || build == version {
            return version
        }
        return version + " (" + build + ")"
    }

    // MARK: - Navigation

    @ViewBuilder
    private func destination(for route: ManageRoute) -> some View {
        switch route {
        case .budget:
            BudgetSettingsView()
        case .paymentMethods:
            PaymentMethodsView()
        case .recurring:
            RecurringRulesView()
        case .categories:
            CategoriesView()
        case .lockGuide:
            LockScreenGuideView()
        }
    }

    // MARK: - Notifications

    private func refreshNotificationStatus() async {
        let status = await NotificationService.shared.authorizationStatus()
        let denied = status == .denied
        if denied != notificationsDenied {
            withAnimation(Theme.snappy) {
                notificationsDenied = denied
            }
        }
    }
}

// MARK: - Route

private enum ManageRoute: Hashable {
    case budget
    case paymentMethods
    case recurring
    case categories
    case lockGuide
}

// MARK: - Budget summary (맨 위 카드)

/// 이번 달 예산 사용률 링 + 남은 금액 + 한 줄 안내
private struct ManageBudgetSummary: View {
    let status: BudgetStatus

    var body: some View {
        HStack(spacing: 16) {
            ring
            VStack(alignment: .leading, spacing: 3) {
                Text(captionText)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .shrinksOnlyIfNeeded(0.8)
                AmountText(headlineAmount, size: Theme.heroAmountSize, weight: .bold, color: headlineColor)
                Text(detailText)
                    .font(.footnote)
                    .foregroundStyle(detailColor)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var ring: some View {
        GrowingIn { grown in
            RingGauge(progress: status.progress * grown, tint: ringTint, lineWidth: 6) {
                // 옆에 "남은 예산"이 적혀 있어서, 쓴 만큼이라는 말을 함께 적는다
                VStack(spacing: 0) {
                    Text(WonFormat.percent(status.progress))
                        .font(.footnote.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    Text("사용")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
            }
        }
        .frame(width: 54, height: 54)
        .accessibilityLabel("예산 사용률")
    }

    private var isOver: Bool { status.spent > status.budget }

    private var monthName: String { DateText.monthShort(status.month) }

    /// 가계부의 예산 막대와 같은 색. 넘기 전까지는 노랑 그대로다 (사용자가 준 시안 v4.3, 2026-12-29)
    private var ringTint: Color {
        isOver ? Theme.budgetOver : Theme.budgetBar
    }

    private var captionText: String {
        isOver ? monthName + " 예산을 넘었어요" : monthName + " 남은 예산"
    }

    private var headlineAmount: Won {
        isOver ? status.overAmount : status.remaining
    }

    private var headlineColor: Color? {
        isOver ? Theme.overText : nil
    }

    private var spentSentence: String {
        "예산 " + WonFormat.full(status.budget) + " 중 " + WonFormat.full(status.spent) + " 썼어요"
    }

    private var detailText: String {
        if isOver {
            return spentSentence
        }
        if status.remainingAfterPending < 0 {
            return "예정 지출까지 더하면 " + WonFormat.full(-status.remainingAfterPending) + " 넘어요"
        }
        if status.dailyAllowance > 0 {
            return "하루 " + WonFormat.full(status.dailyAllowance) + "씩 쓸 수 있어요"
        }
        return spentSentence
    }

    private var detailColor: Color {
        if !isOver && status.remainingAfterPending < 0 {
            return Theme.warningText
        }
        return Theme.textSecondary
    }
}

/// 예산이 없을 때: "이번 달 예산을 정해 볼까요?"
private struct ManageBudgetPrompt: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "chart.pie.fill")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(Theme.accentText)
                .frame(width: 44, height: 44)
                .background(Theme.accentSoft, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("이번 달 예산을 정해 볼까요?")
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("예산을 정하면 남은 금액과 하루에 쓸 수 있는 돈을 알려 드려요")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textTertiary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Brand footer

/// 목록 맨 아래: 앱 아이콘과 같은 브랜드 마크 + 앱 이름 + 한 줄 소개
private struct ManageBrandFooter: View {
    var body: some View {
        VStack(spacing: 8) {
            ShellBrandMark(size: 44)
                .padding(.bottom, 4)
            Text(verbatim: "한달")
                .font(.headline)
                .foregroundStyle(Theme.textSecondary)
            Text("한 달을 차곡차곡 채워 가요")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 28)
        .padding(.bottom, 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("한달, 한 달을 차곡차곡 채워 가요")
    }
}

// MARK: - Budget quick amounts

/// 예산 입력 시트의 빠른 입력 칩 (+5만 +10만 +50만 +100만). 예산은 보통 수십만~수백만 원이라 큰 단위로.
enum ManageBudgetQuickAmounts {
    static let values: [Won] = [50_000, 100_000, 500_000, 1_000_000]
}

#Preview {
    ManageScreen()
        .environment(AppStore.preview)
        .environment(AppRouter())
}
