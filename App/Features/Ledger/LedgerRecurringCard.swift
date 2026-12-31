import SwiftUI

/// 고정 지출·수입: 화면 맨 위와 같은 배치의 수입(왼쪽)과 지출, 그 비율대로 나눈 가는 막대, 규칙별 날짜·상태와 금액.
/// 아직 나가지 않은 것이 먼저 나오고, 처음에는 3개만 보인다 (더 보기로 전체).
/// "관리"를 누르면 가계부 안에서 고정 지출·수입 관리 화면을 연다.
struct LedgerRecurringCard: View {
    private let month: MonthKey
    private let items: [RecurringMonthItem]
    private let onManage: () -> Void

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsAll = false
    @State private var skipTarget: RecurringMonthItem? = nil

    private let visibleLimit = 3

    /// - Parameters:
    ///   - month: 보여 줄 달
    ///   - items: 그 달의 고정 지출·수입 상태
    ///   - onManage: 머리글의 "관리" (고정 지출·수입 관리 화면 열기)
    init(month: MonthKey, items: [RecurringMonthItem], onManage: @escaping () -> Void) {
        self.month = month
        self.items = items
        self.onManage = onManage
    }

    var body: some View {
        if !items.isEmpty {
            listCard
        } else if store.data.recurringRules.isEmpty && month >= store.currentMonth {
            setupCard
        }
    }

    // MARK: Setup (no rules)

    private var setupCard: some View {
        Card(spacing: 4) {
            CardHeader(title: RecurringRule.groupName)
            EmptyStateView(
                symbol: "repeat",
                title: "매달 나가는 돈을 등록해 보세요",
                message: "구독료나 통신비를 등록해 두면 날짜에 맞춰 자동으로 기록해 드려요",
                isCompact: true,
                actionTitle: TransactionKind.expense.fixedName + " 추가"
            ) {
                router.present(.recurring(.create(kind: .expense)))
            }
        }
    }

    // MARK: List

    /// 아직 남은 것(예정)을 먼저, 이미 지난 것은 그 뒤에. 각각 날짜순이다.
    private var orderedItems: [RecurringMonthItem] {
        items.filter { $0.status == .upcoming } + items.filter { $0.status != .upcoming }
    }

    private var listCard: some View {
        let summary = LedgerRecurringSummary(items: items)
        // 딱 하나만 숨기느라 버튼을 두지는 않는다
        let rowLimit = items.count <= visibleLimit + 1 ? items.count : visibleLimit
        let visible = showsAll ? orderedItems : Array(orderedItems.prefix(rowLimit))
        return Card(spacing: 0) {
            CardHeader(title: RecurringRule.groupName, actionTitle: "관리", action: onManage)
            if summary.expenseTotal > 0 || summary.incomeTotal > 0 {
                flowSection(summary)
                    .padding(.top, 12)
                    .padding(.bottom, 8)
            }
            ForEach(visible, id: \.id) { item in
                row(item)
                    .transition(rowTransition)
            }
            footer(hiddenCount: items.count > rowLimit ? items.count - visibleLimit : 0)
        }
        .shellClosesLocalSheets {
            skipTarget = nil
        }
    }

    private var rowTransition: AnyTransition { reduceMotion ? .opacity : .dropIn }

    private var skipDialogTitle: String {
        DateText.monthShort(month) + "만 건너뛸까요?"
    }

    /// "이미 기록된 넷플릭스 17,000원 내역이 삭제돼요. …"
    private func skipMessage(for item: RecurringMonthItem) -> String {
        let name = LedgerCopy.title(item.title, category: store.category(item.categoryID), kind: item.kind)
        let head: String = "이미 기록된 " + name + " " + WonFormat.full(item.amount)
        return head + " 내역이 삭제돼요. 다음 달은 그대로 기록돼요"
    }

    private func skipBinding(for item: RecurringMonthItem) -> Binding<Bool> {
        Binding(
            get: { skipTarget?.id == item.id },
            set: { isPresented in
                if !isPresented && skipTarget?.id == item.id { skipTarget = nil }
            }
        )
    }

    // MARK: Out / in

    /// 화면 맨 위와 똑같이 왼쪽에 수입, 가운데부터 지출. 막대는 비율대로 수입은 빨강, 지출은 앱의 노랑이다.
    /// (지출을 파랑으로 구분하던 것은 파랑을 쓰지 말라는 의견으로 뺐다, 사용자 요청 2026-12-31. 수입의 빨강은 앱 전체가 같다.)
    private func flowSection(_ summary: LedgerRecurringSummary) -> some View {
        VStack(spacing: 10) {
            MonthTotalsRow(
                MonthTotals(income: summary.incomeTotal, expense: summary.expenseTotal),
                size: Theme.sectionAmountSize
            )
            GrowingIn { grown in
                splitBar(in: summary.incomeTotal, out: summary.expenseTotal)
                    .scaleEffect(x: max(CGFloat(grown), 0.01), anchor: .leading)
            }
        }
    }

    private func splitBar(in income: Won, out: Won) -> some View {
        let whole = Double(max(out + income, 1))
        let inShare = CGFloat(Double(income) / whole)
        let gap: CGFloat = out > 0 && income > 0 ? 3 : 0
        return GeometryReader { proxy in
            let width = max(proxy.size.width - gap, 0)
            HStack(spacing: gap) {
                if income > 0 {
                    Capsule()
                        .fill(Theme.income.opacity(0.6))
                        .frame(width: out > 0 ? max(width * inShare, 5) : width)
                }
                if out > 0 {
                    Capsule()
                        .fill(Theme.barFill)
                }
            }
        }
        .frame(height: 3.5)
        .accessibilityHidden(true)
    }

    private func row(_ item: RecurringMonthItem) -> some View {
        let category = store.category(item.categoryID)
        let isInactive = item.status == .skipped || item.status == .paused
        let title = LedgerCopy.title(item.title, category: category, kind: item.kind)
        return Button {
            open(item)
        } label: {
            HStack(spacing: 12) {
                LedgerIcon(
                    title: item.title,
                    category: category,
                    kind: item.kind,
                    isUpcoming: !item.isApplied
                )
                    .opacity(isInactive ? 0.5 : 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(isInactive ? Theme.textSecondary : Theme.textPrimary)
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(dayText(item))
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .shrinksOnlyIfNeeded(0.8)
                }
                Spacer(minLength: 8)
                AmountText(
                    item.amount,
                    kind: item.kind,
                    showsSign: true,
                    size: Theme.rowAmountSize,
                    weight: .regular,
                    isPending: item.status == .upcoming,
                    color: isInactive ? Theme.textTertiary : nil,
                    keepsSize: true
                )
                .layoutPriority(1)
            }
            .padding(.vertical, 7)
            .frame(minHeight: 51)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(RowPressButtonStyle())
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contextMenu {
            menu(for: item)
        }
        .confirmationDialog(
            skipDialogTitle,
            isPresented: skipBinding(for: item),
            titleVisibility: .visible
        ) {
            Button("건너뛰기", role: .destructive) {
                store.skipRecurring(item.ruleID, month: item.month)
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text(verbatim: skipMessage(for: item))
        }
    }

    @ViewBuilder
    private func menu(for item: RecurringMonthItem) -> some View {
        Button {
            router.present(.recurring(.edit(id: item.ruleID)))
        } label: {
            Label(item.kind.fixedName + " 보기", systemImage: "repeat")
        }
        switch item.status {
        case .recorded, .due, .upcoming:
            if item.transactionID == nil {
                // 아직 기록 전이면 바로 건너뛴다 (되돌리기 토스트가 뜬다)
                Button {
                    store.skipRecurring(item.ruleID, month: item.month)
                    Haptics.selection()
                } label: {
                    Label(DateText.monthShort(item.month) + "만 건너뛰기", systemImage: "forward.end")
                }
            } else {
                // 기록된 내역이 지워지므로 한 번 더 묻는다
                Button(role: .destructive) {
                    Haptics.warning()
                    skipTarget = item
                } label: {
                    Label(DateText.monthShort(item.month) + "만 건너뛰기", systemImage: "forward.end")
                }
            }
        case .skipped:
            Button {
                store.unskipRecurring(item.ruleID, month: item.month)
                Haptics.success()
                store.showToast(DateText.monthShort(item.month) + "에 다시 반영할게요", systemImage: "arrow.uturn.backward")
            } label: {
                Label("다시 반영하기", systemImage: "arrow.uturn.backward")
            }
        case .paused:
            EmptyView()
        }
    }

    private func open(_ item: RecurringMonthItem) {
        if let transactionID = item.transactionID {
            router.present(.transaction(.edit(id: transactionID)))
        } else {
            router.present(.recurring(.edit(id: item.ruleID)))
        }
    }

    /// "매달 25일 · 3일 뒤" / "매달 말일 · 내일" / "매달 5일 · 건너뜀".
    /// 이미 기록된 것이 보통이라 아무 말도 붙이지 않는다.
    private func dayText(_ item: RecurringMonthItem) -> String {
        let ruleDay = store.rule(item.ruleID)?.dayOfMonth ?? item.day.day
        let text: String = ruleDay >= 31 ? "매달 말일" : "매달 " + String(ruleDay) + "일"
        switch item.status {
        case .recorded, .due:
            return text
        case .skipped, .paused:
            return text + " · " + item.status.title
        case .upcoming:
            let days = store.today.days(to: item.day)
            if days == 1 { return text + " · 내일" }
            if days > 1 && days <= 31 { return text + " · " + String(days) + "일 뒤" }
            return text + " · 예정"
        }
    }

    /// 맨 아래: "3개 더 보기" | "달력으로 보기"
    private func footer(hiddenCount: Int) -> some View {
        HStack(spacing: 0) {
            if hiddenCount > 0 {
                footerButton(
                    showsAll ? "접기" : String(hiddenCount) + "개 더 보기",
                    systemImage: showsAll ? "chevron.up" : "chevron.down"
                ) {
                    withAnimation(Motion.settle) {
                        showsAll.toggle()
                    }
                }
                Rectangle()
                    .fill(Theme.separator)
                    .frame(width: 1, height: 14)
            }
            footerButton("달력으로 보기", systemImage: "calendar") {
                router.present(.subscriptions(month: month, showsAll: true))
            }
        }
        .padding(.top, 4)
    }

    private func footerButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title)
                    .lineLimit(1)
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Theme.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
    }
}

/// 반복 내역 합계
private struct LedgerRecurringSummary {
    let appliedExpense: Won
    let upcomingExpense: Won
    let incomeTotal: Won

    init(items: [RecurringMonthItem]) {
        var applied: Won = 0
        var upcoming: Won = 0
        var income: Won = 0
        for item in items {
            switch item.status {
            case .recorded, .due:
                if item.kind == .expense { applied += item.amount } else { income += item.amount }
            case .upcoming:
                if item.kind == .expense { upcoming += item.amount } else { income += item.amount }
            case .skipped, .paused:
                break
            }
        }
        appliedExpense = applied
        upcomingExpense = upcoming
        incomeTotal = income
    }

    var expenseTotal: Won { appliedExpense + upcomingExpense }
}
