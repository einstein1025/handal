import SwiftUI

// MARK: - Installments

/// 6. 할부: 그 달에 회차가 있는 할부. "에어팟 · 1/3회차", 회차 칸 막대, 남은 금액과 끝나는 달.
/// 길게 누르면 "남은 할부 한 번에 갚기" (확인 후).
struct LedgerInstallmentCard: View {
    private let month: MonthKey
    private let summaries: [InstallmentSummary]

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @State private var payoffTarget: InstallmentSummary? = nil

    init(month: MonthKey, summaries: [InstallmentSummary]) {
        self.month = month
        self.summaries = summaries
    }

    var body: some View {
        if !summaries.isEmpty {
            Card(spacing: 0) {
                CardHeader(
                    title: "할부",
                    subtitle: DateText.monthShort(month) + "에 나가는 할부 " + WonFormat.full(monthTotal),
                    trailingText: String(summaries.count) + "건"
                )
                .padding(.bottom, 8)
                ForEach(Array(summaries.enumerated()), id: \.element.id) { index, summary in
                    if index > 0 {
                        InsetHairline(leadingInset: Theme.rowTextInset)
                    }
                    row(summary)
                }
            }
            .shellClosesLocalSheets {
                payoffTarget = nil
            }
            .confirmationDialog(
                "남은 할부를 한 번에 갚을까요?",
                isPresented: payoffBinding,
                titleVisibility: .visible,
                presenting: payoffTarget
            ) { summary in
                Button("한 번에 갚기") {
                    store.payOffInstallment(summary.transactionID, in: month)
                    Haptics.success()
                }
                Button("취소", role: .cancel) {}
            } message: { summary in
                Text(payoffMessage(summary))
            }
        }
    }

    private var monthTotal: Won {
        summaries.reduce(0) { $0 + $1.monthAmount }
    }

    private var payoffBinding: Binding<Bool> {
        Binding(
            get: { payoffTarget != nil },
            set: { isPresented in
                if !isPresented { payoffTarget = nil }
            }
        )
    }

    private func payoffMessage(_ summary: InstallmentSummary) -> String {
        let monthName = DateText.monthShort(month)
        let head: String = "남은 " + String(summary.remainingRounds) + "회차, " + WonFormat.full(summary.remainingAmount)
        let tail: String = "이 " + monthName + " 회차에 함께 나가요. 바로 되돌릴 수도 있어요"
        return head + tail
    }

    private func row(_ summary: InstallmentSummary) -> some View {
        let category = store.category(summary.categoryID)
        let title = LedgerCopy.title(summary.title, category: category, kind: .expense)
        let isPending = summary.portion.day > store.today
        let canPayOff = !summary.isPaidOff && summary.remainingRounds > 0 && month >= store.currentMonth
        return Button {
            router.present(.transaction(.edit(id: summary.transactionID)))
        } label: {
            HStack(alignment: .top, spacing: 12) {
                CategoryIcon(category: category, kind: .expense, size: 40)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(title)
                            .font(.callout.weight(.medium))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(2)
                            .truncationMode(.tail)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("· " + roundText(summary))
                            .font(.callout)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                            .fixedSize()
                        Spacer(minLength: 8)
                        AmountText(summary.monthAmount, size: 15, weight: .semibold, isPending: isPending)
                            .layoutPriority(1)
                    }
                    RoundStepsBar(
                        total: summary.totalRounds,
                        completed: completedRounds(summary),
                        tint: summary.portion.isPayoff || summary.isLastRound ? Theme.success : Theme.accent
                    )
                    Text(detailText(summary))
                        .font(.footnote)
                        .foregroundStyle(summary.isLastRound ? Theme.successText : Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 12)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(RowPressButtonStyle())
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contextMenu {
            Button {
                router.present(.transaction(.edit(id: summary.transactionID)))
            } label: {
                Label("할부 내역 보기", systemImage: "doc.text")
            }
            if canPayOff {
                Button {
                    payoffTarget = summary
                } label: {
                    Label("남은 할부 한 번에 갚기", systemImage: "checkmark.circle")
                }
            }
            if summary.isPaidOff {
                Button {
                    store.cancelInstallmentPayoff(summary.transactionID)
                    Haptics.success()
                    store.showToast("한 번에 갚기를 취소했어요", systemImage: "arrow.uturn.backward")
                } label: {
                    Label("한 번에 갚기 취소", systemImage: "arrow.uturn.backward")
                }
            }
        }
    }

    /// "1/3회차"
    private func roundText(_ summary: InstallmentSummary) -> String {
        String(summary.round) + "/" + String(summary.totalRounds) + "회차"
    }

    private func completedRounds(_ summary: InstallmentSummary) -> Int {
        if summary.portion.isPayoff || summary.isLastRound {
            return summary.totalRounds
        }
        return summary.round
    }

    /// "남은 금액 239,332원 · 2027년 2월에 끝나요"
    private func detailText(_ summary: InstallmentSummary) -> String {
        if summary.portion.isPayoff {
            return "이 회차에 남은 할부를 모두 갚아요"
        }
        if summary.isLastRound {
            return "마지막 회차예요. 할부가 끝나요"
        }
        let endText = DateText.monthTitle(summary.endMonth, hidingYear: store.currentMonth.year)
        return "남은 금액 " + WonFormat.full(summary.remainingAmount) + " · " + endText + "에 끝나요"
    }
}

// MARK: - Recurring

/// 7. 고정 지출·수입: 이번 달 고정 지출 중 나간 돈 / 나갈 돈, 규칙별 날짜·금액·상태(기록됨 / 예정 / 건너뜀).
/// "관리"를 누르면 가계부 안에서 고정 지출·수입 관리 화면을 연다.
struct LedgerRecurringCard: View {
    private let month: MonthKey
    private let items: [RecurringMonthItem]
    private let onManage: () -> Void

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @State private var showsAll = false
    @State private var skipTarget: RecurringMonthItem? = nil

    private let visibleLimit = 6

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

    private var listCard: some View {
        let summary = LedgerRecurringSummary(items: items)
        let visible = showsAll ? items : Array(items.prefix(visibleLimit))
        return Card(spacing: 0) {
            CardHeader(title: RecurringRule.groupName, subtitle: summary.subtitle, actionTitle: "관리", action: onManage)
            if summary.expenseTotal > 0 {
                progressSection(summary)
                    .padding(.top, 14)
                    .padding(.bottom, 6)
            }
            // 할부·결제수단 카드처럼 줄 사이에 글자 시작에 맞춘 구분선 (아이콘 36 + 간격 12)
            ForEach(Array(visible.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    InsetHairline(leadingInset: 48)
                }
                row(item)
            }
            if items.count > visibleLimit {
                moreButton(hiddenCount: items.count - visibleLimit)
            }
        }
        .shellClosesLocalSheets {
            skipTarget = nil
        }
        .confirmationDialog(
            skipDialogTitle,
            isPresented: skipBinding,
            titleVisibility: .visible,
            presenting: skipTarget
        ) { item in
            Button("건너뛰기", role: .destructive) {
                store.skipRecurring(item.ruleID, month: item.month)
            }
            Button("취소", role: .cancel) {}
        } message: { item in
            Text(verbatim: skipMessage(for: item))
        }
    }

    private var skipDialogTitle: String {
        DateText.monthShort(month) + "만 건너뛸까요?"
    }

    /// "이미 기록된 넷플릭스 17,000원 내역이 삭제돼요. …"
    private func skipMessage(for item: RecurringMonthItem) -> String {
        let name = LedgerCopy.title(item.title, category: store.category(item.categoryID), kind: item.kind)
        let head: String = "이미 기록된 " + name + " " + WonFormat.full(item.amount)
        return head + " 내역이 삭제돼요. 다음 달은 그대로 기록돼요"
    }

    private var skipBinding: Binding<Bool> {
        Binding(
            get: { skipTarget != nil },
            set: { isPresented in
                if !isPresented { skipTarget = nil }
            }
        )
    }

    private func progressSection(_ summary: LedgerRecurringSummary) -> some View {
        VStack(spacing: 10) {
            ProgressBar(progress: summary.appliedRatio, tint: Theme.accent, height: 6)
                .accessibilityLabel("고정 지출 중 나간 비율")
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("나갔어요")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                    AmountText(summary.appliedExpense, size: 15, weight: .semibold)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("나갈 예정")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                    AmountText(summary.upcomingExpense, size: 15, weight: .semibold, isPending: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func row(_ item: RecurringMonthItem) -> some View {
        let category = store.category(item.categoryID)
        let isInactive = item.status == .skipped || item.status == .paused
        let title = LedgerCopy.title(item.title, category: category, kind: item.kind)
        return Button {
            open(item)
        } label: {
            HStack(spacing: 12) {
                CategoryIcon(category: category, kind: item.kind, size: 36)
                    .opacity(isInactive ? 0.5 : 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(isInactive ? Theme.textSecondary : Theme.textPrimary)
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(dayText(item))
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 4) {
                    AmountText(
                        item.amount,
                        kind: item.kind,
                        showsSign: true,
                        size: 15,
                        weight: .semibold,
                        isPending: item.status == .upcoming,
                        color: isInactive ? Theme.textTertiary : nil
                    )
                    statusTag(item.status)
                }
                .layoutPriority(1)
            }
            .padding(.vertical, 10)
            .frame(minHeight: 56)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(RowPressButtonStyle())
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contextMenu {
            menu(for: item)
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

    @ViewBuilder
    private func statusTag(_ status: RecurringMonthItem.Status) -> some View {
        switch status {
        case .recorded, .due:
            TagLabel(status.title, palette: .green, systemImage: "checkmark")
        case .upcoming:
            PendingBadge()
        case .skipped:
            TagLabel(status.title, systemImage: "forward.end")
        case .paused:
            TagLabel(status.title, systemImage: "pause.fill")
        }
    }

    private func moreButton(hiddenCount: Int) -> some View {
        let title = showsAll ? "접기" : String(hiddenCount) + "개 더 보기"
        return Button {
            withAnimation(Theme.snappy) {
                showsAll.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Text(title)
                    .lineLimit(1)
                Image(systemName: showsAll ? "chevron.up" : "chevron.down")
                    .font(.caption.weight(.bold))
                    .accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
        .padding(.top, 4)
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

    var appliedRatio: Double {
        guard expenseTotal > 0 else { return 0 }
        return Double(appliedExpense) / Double(expenseTotal)
    }

    var subtitle: String? {
        var parts: [String] = []
        if expenseTotal > 0 {
            parts.append("고정 지출 " + WonFormat.full(expenseTotal))
        }
        if incomeTotal > 0 {
            parts.append("고정 수입 " + WonFormat.full(incomeTotal))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

// MARK: - Insights

/// 8. 인사이트: 2×2 타일 (무지출 데이, 가장 많이 쓴 날, 하루 평균, 가장 많이 쓴 카테고리).
struct LedgerInsightsCard: View {
    private let insights: MonthInsights

    @Environment(AppStore.self) private var store

    init(insights: MonthInsights) {
        self.insights = insights
    }

    var body: some View {
        if insights.elapsedDays > 0 {
            Card(spacing: 14) {
                CardHeader(title: "인사이트", subtitle: subtitle)
                Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                    GridRow {
                        noSpendTile
                        biggestDayTile
                    }
                    GridRow {
                        averageTile
                        topCategoryTile
                    }
                }
            }
        }
    }

    private var subtitle: String {
        switch insights.phase {
        case .current: return "오늘까지 " + String(insights.elapsedDays) + "일 동안 살펴봤어요"
        case .past, .future: return DateText.monthShort(insights.month) + " 한 달을 살펴봤어요"
        }
    }

    private var noSpendTile: some View {
        var caption: String = String(insights.elapsedDays) + "일 중 안 쓴 날이에요"
        if insights.noSpendDays == 0 {
            caption = insights.phase == .current ? "하루쯤 쉬어 가 볼까요?" : "매일 조금씩 썼어요"
        }
        return KeyFigureTile(
            title: "무지출 데이",
            value: String(insights.noSpendDays) + "일",
            caption: caption,
            symbol: "leaf.fill",
            tint: Theme.success
        )
    }

    private var biggestDayTile: some View {
        let value: String
        let caption: String
        if let day = insights.biggestDay, insights.hasSpending {
            value = DateText.dayShort(day)
            caption = WonFormat.full(insights.biggestDayAmount) + " 썼어요"
        } else {
            value = "없어요"
            caption = "아직 지출이 없어요"
        }
        return KeyFigureTile(title: "가장 많이 쓴 날", value: value, caption: caption, symbol: "flame.fill", tint: Theme.warning)
    }

    private var averageTile: some View {
        KeyFigureTile(
            title: "하루 평균",
            value: WonFormat.full(insights.averagePerDay),
            caption: "하루에 이만큼 썼어요",
            symbol: "chart.bar.fill",
            tint: Theme.accent
        )
    }

    private var topCategoryTile: some View {
        let category = store.category(insights.topCategoryID)
        let value: String
        let caption: String
        if insights.hasTopCategory {
            value = LedgerCopy.categoryName(category)
            caption = "지출의 " + WonFormat.percent(insights.topCategoryShare) + " · " + WonFormat.full(insights.topCategoryAmount)
        } else {
            value = "없어요"
            caption = "아직 지출이 없어요"
        }
        return KeyFigureTile(
            title: "가장 많이 쓴 카테고리",
            value: value,
            caption: caption,
            symbol: "crown.fill",
            tint: (category?.color ?? .yellow).color
        )
    }
}
