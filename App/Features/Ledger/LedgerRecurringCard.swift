import SwiftUI

/// 고정 지출·수입: 이번 달 나가는 돈(파랑)과 들어오는 돈(빨강)과 그 비율대로 나눈 가는 막대, 규칙별 날짜·금액·상태(예정 / 건너뜀).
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

    /// 나가는 돈은 파란색, 들어오는 돈은 빨간색 (사용자 요청 2026-12-07).
    /// 합계, 막대, 줄 금액이 같은 색이라 무엇이 들어오는지 한눈에 보인다. 수입의 빨강은 앱 전체가 같다.
    private static let outColor: Color = Theme.outgoing
    private static let inColor: Color = Theme.income

    /// 이번 달 고정 지출(파랑)과 고정 수입(빨강) 합계 + 금액 비율대로 나눈 가는 막대
    private func flowSection(_ summary: LedgerRecurringSummary) -> some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                if summary.expenseTotal > 0 {
                    total("나가는 돈", amount: summary.expenseTotal, color: Self.outColor, alignment: .leading)
                }
                Spacer(minLength: 8)
                if summary.incomeTotal > 0 {
                    total("들어오는 돈", amount: summary.incomeTotal, color: Self.inColor, alignment: .trailing)
                }
            }
            GrowingIn { grown in
                splitBar(out: summary.expenseTotal, in: summary.incomeTotal)
                    .scaleEffect(x: max(CGFloat(grown), 0.01), anchor: .leading)
            }
        }
    }

    private func splitBar(out: Won, in income: Won) -> some View {
        let whole = Double(max(out + income, 1))
        let outShare = CGFloat(Double(out) / whole)
        let gap: CGFloat = out > 0 && income > 0 ? 3 : 0
        return GeometryReader { proxy in
            let width = max(proxy.size.width - gap, 0)
            HStack(spacing: gap) {
                if out > 0 {
                    Capsule()
                        .fill(Self.outColor.opacity(0.75))
                        .frame(width: income > 0 ? max(width * outShare, 5) : width)
                }
                if income > 0 {
                    Capsule()
                        .fill(Self.inColor.opacity(0.75))
                }
            }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }

    private func total(_ title: String, amount: Won, color: Color, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            AmountText(amount, size: 16, weight: .semibold, color: color, keepsSize: true)
        }
        .accessibilityElement(children: .combine)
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
                VStack(alignment: .leading, spacing: 3) {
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
                VStack(alignment: .trailing, spacing: 4) {
                    // 나가는 돈 파랑, 들어오는 돈 빨강 (위 막대와 같은 색). 예정은 조금 옅게.
                    AmountText(
                        item.amount,
                        kind: item.kind,
                        showsSign: true,
                        size: 16,
                        weight: .semibold,
                        isPending: item.status == .upcoming,
                        color: isInactive ? Theme.textTertiary : (item.kind == .expense ? Self.outColor : Self.inColor),
                        keepsSize: true
                    )
                    .opacity(item.status == .upcoming ? 0.7 : 1)
                    statusTag(item.status)
                }
                .layoutPriority(1)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 52)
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

    /// "매달 25일 · 3일 뒤" / "매달 말일 · 내일"
    private func dayText(_ item: RecurringMonthItem) -> String {
        let ruleDay = store.rule(item.ruleID)?.dayOfMonth ?? item.day.day
        var text: String = "매달 " + String(ruleDay) + "일"
        if ruleDay >= 31 {
            text = "매달 말일"
        }
        if item.status == .upcoming {
            let days = store.today.days(to: item.day)
            if days == 1 {
                text += " · 내일"
            } else if days > 1 && days <= 31 {
                text += " · " + String(days) + "일 뒤"
            }
        }
        return text
    }

    /// 이미 기록된 것이 보통이라 태그를 붙이지 않는다. 예정·건너뜀처럼 다른 것만 알려 준다.
    @ViewBuilder
    private func statusTag(_ status: RecurringMonthItem.Status) -> some View {
        switch status {
        case .recorded, .due:
            EmptyView()
        case .upcoming:
            PendingBadge()
        case .skipped:
            TagLabel(status.title, systemImage: "forward.end")
        case .paused:
            TagLabel(status.title, systemImage: "pause.fill")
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
                router.present(.subscriptions(month: month))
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
