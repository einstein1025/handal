import SwiftUI

/// 예산 설정 (관리 → 매달 예산).
/// - 매달 기본 예산 (큰 숫자, 누르면 금액 입력)
/// - 이번 달: 지금까지 쓴 돈 + "이번 달만 다르게 정하기"
/// - 앞으로 6개월: 달마다 예산 (누르면 그 달만 다르게, 밀면 기본 예산으로) + 이미 잡힌 지출
struct BudgetSettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router

    @State private var amountTarget: ManageBudgetTarget? = nil
    /// "이번 달만 다르게" 스위치를 켜고 금액을 입력하는 중 (입력을 취소하면 스위치가 다시 꺼진다)
    @State private var isPreparingOverride = false

    var body: some View {
        List {
            Group {
                defaultSection
                thisMonthSection
                upcomingSection
            }
            .listRowBackground(Theme.card)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .tint(Theme.accentText)
        .navigationTitle("예산")
        .navigationBarTitleDisplayMode(.inline)
        .shellClosesLocalSheets {
            amountTarget = nil
        }
        .sheet(item: $amountTarget, onDismiss: {
            endOverridePreparation()
        }) { target in
            amountSheet(for: target)
                .manageSheetChrome(store: store, router: router)
        }
    }

    // MARK: - 기본 예산

    private var defaultSection: some View {
        Section {
            Button {
                amountTarget = .defaultBudget
            } label: {
                ManageDefaultBudgetHero(
                    amount: store.settings.defaultMonthlyBudget,
                    daysInMonth: store.currentMonth.numberOfDays()
                )
            }
        } footer: {
            Text("매달 1일에 이 금액으로 새로 시작해요. 0원으로 두면 예산 없이 기록만 해요.")
        }
    }

    // MARK: - 이번 달

    private var thisMonthSection: some View {
        let month = store.currentMonth
        let status = store.budgetStatus(for: month)
        let monthName = DateText.monthShort(month)
        let hasOverride = store.settings.hasOverride(for: month)
        let hasDefault = store.settings.defaultMonthlyBudget > 0
        return Section {
            if status.hasBudget {
                ManageMonthBudgetProgress(status: status)
            }
            Toggle(isOn: overrideBinding(for: month)) {
                Text(monthName + (hasDefault ? "만 다르게 정하기" : "만 예산 정하기"))
                    .font(.callout)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .tint(Theme.accentStrong)
            if hasOverride {
                Button {
                    amountTarget = .month(month)
                } label: {
                    ManageBudgetAmountRow(title: monthName + " 예산", amount: store.settings.budget(for: month))
                }
            }
        } header: {
            Text("이번 달")
        } footer: {
            Text(thisMonthFooter(hasOverride: hasOverride, hasDefault: hasDefault))
        }
    }

    private func thisMonthFooter(hasOverride: Bool, hasDefault: Bool) -> String {
        switch (hasOverride, hasDefault) {
        case (true, true):
            return "이번 달만 따로 정한 예산이에요. 끄면 기본 예산으로 돌아가요."
        case (true, false):
            return "이번 달에만 쓰는 예산이에요. 다음 달은 예산 없이 기록해요."
        case (false, true):
            return "이번 달만 따로 정해도 다음 달부터는 기본 예산으로 돌아가요."
        case (false, false):
            return "이번 달에만 예산을 정할 수도 있어요. 매달 쓰려면 위에서 기본 예산을 정해 주세요."
        }
    }

    private func overrideBinding(for month: MonthKey) -> Binding<Bool> {
        Binding(
            get: { isPreparingOverride || store.settings.hasOverride(for: month) },
            set: { isOn in
                if isOn {
                    isPreparingOverride = true
                    amountTarget = .month(month)
                } else {
                    resetOverride(month)
                }
            }
        )
    }

    private func endOverridePreparation() {
        guard isPreparingOverride else { return }
        withAnimation(Theme.snappy) {
            isPreparingOverride = false
        }
    }

    // MARK: - 앞으로 6개월

    private var upcomingSection: some View {
        let start = store.currentMonth
        let months = (1...6).map { start.adding(months: $0) }
        return Section {
            ForEach(months) { month in
                upcomingRow(month)
            }
        } header: {
            Text("앞으로 6개월")
        } footer: {
            Text("달을 누르면 그 달만 예산을 다르게 정할 수 있어요. 따로 정한 달은 왼쪽으로 밀면 기본 예산으로 돌아가요.")
        }
    }

    private func upcomingRow(_ month: MonthKey) -> some View {
        let settings = store.settings
        let isCustom = settings.hasOverride(for: month)
        let pending = store.budgetStatus(for: month).pendingExpense
        let title = DateText.monthTitle(month, hidingYear: store.currentMonth.year)
        return Button {
            amountTarget = .month(month)
        } label: {
            ManageUpcomingBudgetRow(
                title: title,
                amount: settings.budget(for: month),
                isCustom: isCustom,
                pendingExpense: pending
            )
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            if isCustom {
                Button {
                    resetOverride(month)
                } label: {
                    Label("기본으로", systemImage: "arrow.uturn.backward")
                }
                .tint(Theme.accentDeep)
            }
        }
        .contextMenu {
            Button {
                amountTarget = .month(month)
            } label: {
                Label("이 달 예산 바꾸기", systemImage: "pencil")
            }
            if isCustom {
                Button {
                    resetOverride(month)
                } label: {
                    Label("기본 예산으로 되돌리기", systemImage: "arrow.uturn.backward")
                }
            }
        }
    }

    // MARK: - Actions

    /// 그 달만 정한 예산을 지운다 (되돌리기 가능)
    private func resetOverride(_ month: MonthKey) {
        let appStore = store
        let previous = appStore.settings.budgetOverrides[month.description]
        withAnimation(Theme.snappy) {
            appStore.setBudget(nil, for: month)
        }
        Haptics.selection()
        let monthName = DateText.monthShort(month)
        let message: String = appStore.settings.defaultMonthlyBudget > 0
            ? monthName + "도 기본 예산을 써요"
            : monthName + "은 예산 없이 기록해요"
        if let previous {
            appStore.showToast(message, systemImage: "arrow.uturn.backward", undo: {
                appStore.setBudget(previous, for: month)
            })
        } else {
            appStore.showToast(message, systemImage: "arrow.uturn.backward")
        }
    }

    // MARK: - Amount sheets

    @ViewBuilder
    private func amountSheet(for target: ManageBudgetTarget) -> some View {
        switch target {
        case .defaultBudget:
            defaultAmountSheet
        case .month(let month):
            monthAmountSheet(month)
        }
    }

    private var defaultAmountSheet: some View {
        let appStore = store
        return AmountInputSheet(
            title: "매달 예산",
            message: "0원으로 두면 예산 없이 기록만 해요",
            initialAmount: appStore.settings.defaultMonthlyBudget,
            confirmTitle: "저장",
            allowsZero: true,
            quickAmounts: ManageBudgetQuickAmounts.values
        ) { amount in
            appStore.setDefaultBudget(amount)
            Haptics.success()
            let message: String = amount > 0
                ? "매달 예산을 " + WonFormat.full(amount) + "으로 정했어요"
                : "이제 예산 없이 기록해요"
            appStore.showToast(message, systemImage: "checkmark.circle.fill")
        }
    }

    private func monthAmountSheet(_ month: MonthKey) -> some View {
        let appStore = store
        let title = DateText.monthTitle(month, hidingYear: appStore.currentMonth.year) + " 예산"
        let sheetMessage: String = appStore.settings.defaultMonthlyBudget > 0
            ? "이 달에만 쓰는 예산이에요. 다음 달은 기본 예산으로 돌아가요"
            : "이 달에만 쓰는 예산이에요. 0원으로 두면 예산 없이 기록해요"
        return AmountInputSheet(
            title: title,
            message: sheetMessage,
            initialAmount: appStore.settings.budget(for: month),
            confirmTitle: "저장",
            allowsZero: true,
            quickAmounts: ManageBudgetQuickAmounts.values
        ) { amount in
            appStore.setBudget(amount, for: month)
            Haptics.success()
            let monthName = DateText.monthShort(month)
            let message: String = amount > 0
                ? monthName + " 예산을 " + WonFormat.full(amount) + "으로 정했어요"
                : monthName + "은 예산 없이 기록해요"
            appStore.showToast(message, systemImage: "checkmark.circle.fill")
        }
    }
}

// MARK: - Sheet target

private enum ManageBudgetTarget: Identifiable, Hashable {
    case defaultBudget
    case month(MonthKey)

    var id: String {
        switch self {
        case .defaultBudget:
            return "default"
        case .month(let month):
            return "month-" + month.description
        }
    }
}

// MARK: - Rows

/// 맨 위: "매달 기본 예산" + 큰 금액 + 하루 기준 금액 + "바꾸기"
private struct ManageDefaultBudgetHero: View {
    let amount: Won
    let daysInMonth: Int

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("매달 기본 예산")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                if amount > 0 {
                    AmountText(amount, size: Theme.heroAmountSize, weight: .bold)
                    Text(dailyHint)
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("아직 정하지 않았어요")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("예산을 정하면 남은 금액을 알려 드려요")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Text(actionTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accentText)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(minHeight: 34)
                .background(Theme.accentSoft, in: Capsule())
                .fixedSize()
                .accessibilityHidden(true)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("매달 예산을 바꿔요")
    }

    private var actionTitle: String {
        amount > 0 ? "바꾸기" : "정하기"
    }

    private var dailyHint: String {
        let days = max(daysInMonth, 1)
        return "하루 " + WonFormat.full(amount / days) + "씩 쓰면 딱 맞아요"
    }
}

/// 이번 달 지출 / 예산 + 진행 막대 + 상태 한 줄
private struct ManageMonthBudgetProgress: View {
    let status: BudgetStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(DateText.monthShort(status.month) + " 지출")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(WonFormat.full(status.spent) + " / " + WonFormat.full(status.budget))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .shrinksOnlyIfNeeded(0.7)
                    .layoutPriority(1)
            }
            GrowingIn { grown in
                ProgressBar(progress: status.progress * grown, tint: tint)
            }
            .accessibilityLabel("예산 사용률")
            if !statusLine.isEmpty {
                Text(statusLine)
                    .font(.footnote)
                    .foregroundStyle(statusColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 8)
    }

    /// 가계부의 예산 막대와 같은 색. 넘기 전까지는 노랑 그대로다 (사용자가 준 시안 v4.3, 2026-12-29)
    private var tint: Color {
        status.spent > status.budget ? Theme.budgetOver : Theme.budgetBar
    }

    private var statusLine: String {
        switch status.paceState {
        case .over:
            return "예산을 " + WonFormat.full(status.overAmount) + " 넘었어요"
        case .fast:
            // 월말 예측 금액은 말하지 않는다
            if status.remainingAfterPending < 0 {
                return "예정 지출까지 더하면 예산을 넘어요"
            }
            if status.progress >= status.expectedPace {
                return "벌써 예산의 " + String(status.percentUsed) + "%를 썼어요"
            }
            return "예정 지출까지 더하면 예산의 " + String(status.percentIncludingPending) + "%예요"
        case .onTrack:
            if status.dailyAllowance > 0 {
                return "하루 " + WonFormat.full(status.dailyAllowance) + "씩 쓰면 딱 맞아요"
            }
            return "예산에 거의 다 왔어요"
        case .comfortable:
            if status.dailyAllowance > 0 {
                return "여유 있어요. 하루 " + WonFormat.full(status.dailyAllowance) + "씩 써도 괜찮아요"
            }
            return "여유 있게 쓰고 있어요"
        case .noBudget:
            return ""
        }
    }

    private var statusColor: Color {
        switch status.paceState {
        case .over:
            return Theme.overText
        case .fast:
            return Theme.warningText
        case .comfortable:
            return Theme.successText
        case .onTrack, .noBudget:
            return Theme.textSecondary
        }
    }
}

/// "12월 예산 ············ 800,000원 ›"
private struct ManageBudgetAmountRow: View {
    let title: String
    let amount: Won

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.callout)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(amountText)
                .font(.callout.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
                .shrinksOnlyIfNeeded(0.7)
                .layoutPriority(1)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textTertiary)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var amountText: String {
        amount > 0 ? WonFormat.full(amount) : "예산 없음"
    }
}

/// 앞으로 6개월 한 줄:
/// 1월 [따로 정함]                    800,000원 ›
/// 예정 지출 120,000원
private struct ManageUpcomingBudgetRow: View {
    let title: String
    let amount: Won
    let isCustom: Bool
    let pendingExpense: Won

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.callout)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    if isCustom {
                        TagLabel("따로 정함", palette: .yellow)
                    }
                }
                Text(detailText)
                    .font(.footnote)
                    .foregroundStyle(detailColor)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Text(amountText)
                .font(.callout.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(amount > 0 ? Theme.textPrimary : Theme.textSecondary)
                .shrinksOnlyIfNeeded(0.7)
                .layoutPriority(1)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textTertiary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("이 달 예산을 바꿔요")
    }

    /// 예정 지출이 예산을 넘는지 (반복 결제·할부만으로도 넘는 달)
    private var isPendingOver: Bool {
        amount > 0 && pendingExpense > amount
    }

    private var detailText: String {
        if pendingExpense > 0 {
            let pendingText = "예정 지출 " + WonFormat.full(pendingExpense)
            return isPendingOver ? pendingText + " · 예산보다 많아요" : pendingText
        }
        if isCustom {
            return "이 달에만 쓰는 예산이에요"
        }
        return amount > 0 ? "기본 예산과 같아요" : "예산 없이 기록해요"
    }

    private var detailColor: Color {
        isPendingOver ? Theme.warningText : Theme.textSecondary
    }

    private var amountText: String {
        amount > 0 ? WonFormat.full(amount) : "예산 없음"
    }
}
