import SwiftUI

/// 고정 지출·수입 관리 (설정 → 고정 지출·수입).
/// 맨 위에 이번 달 아직 남은 고정 지출·수입(나갈 돈 / 들어올 돈)과 다음 예정 한 줄,
/// 그 아래 고정 지출 / 고정 수입 구역 (머리글에 이번 달 합계), 규칙마다 날짜·결제수단·금액·다음 예정일.
/// 일시 정지한 규칙과 끝난 규칙은 흐리게 + 태그. 밀어서 일시정지/재개·삭제, 길게 눌러 이번 달 건너뛰기.
struct RecurringRulesView: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router

    @State private var deleteCandidate: RecurringRule? = nil

    var body: some View {
        List {
            Group {
                if store.data.recurringRules.isEmpty {
                    emptySection
                    addSection
                } else {
                    if hasActiveRules {
                        overviewSection
                    }
                    ruleSection(kind: .expense)
                    ruleSection(kind: .income)
                }
            }
            .listRowBackground(Theme.card)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .tint(Theme.accentText)
        .navigationTitle(RecurringRule.groupName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                addMenu
            }
        }
        .shellClosesLocalSheets {
            deleteCandidate = nil
        }
    }

    // MARK: - Toolbar

    private var addMenu: some View {
        Menu {
            Button {
                openEditor(.create(kind: .expense))
            } label: {
                Label("고정 지출 추가", systemImage: "arrow.up.right")
            }
            Button {
                openEditor(.create(kind: .income))
            } label: {
                Label("고정 수입 추가", systemImage: "arrow.down.left")
            }
        } label: {
            Image(systemName: "plus")
        }
        .menuOrder(.fixed)
        .accessibilityLabel(RecurringRule.groupName + " 추가")
    }

    // MARK: - Sections

    private var emptySection: some View {
        Section {
            EmptyStateView(
                symbol: "repeat",
                title: "아직 " + RecurringRule.groupName + "이 없어요",
                message: "넷플릭스, 통신비, 월급처럼 매달 나가고 들어오는 돈을 등록하면 날짜에 맞춰 자동으로 기록해 드려요",
                isCompact: true
            )
        }
    }

    private var addSection: some View {
        Section {
            addRow(kind: .expense)
            addRow(kind: .income)
        }
    }

    // MARK: - Overview

    private var hasActiveRules: Bool {
        store.data.recurringRules.contains { $0.isActive }
    }

    /// 이번 달에 아직 남은 고정 지출·수입 합계 + 다음 예정 한 줄
    private var overviewSection: some View {
        let month = store.currentMonth
        let upcoming = store.recurringEntries(in: month).filter { $0.status == .upcoming }
        let expenseItems = upcoming.filter { $0.kind == .expense }
        let incomeItems = upcoming.filter { $0.kind == .income }
        let rules = store.data.recurringRules
        return Section {
            ManageRecurringOverview(
                monthName: DateText.monthShort(month),
                expense: ManageRecurringOverview.Figure(
                    amount: expenseItems.reduce(0) { $0 + $1.amount },
                    count: expenseItems.count,
                    hasRules: rules.contains { $0.isActive && $0.kind == .expense }
                ),
                income: ManageRecurringOverview.Figure(
                    amount: incomeItems.reduce(0) { $0 + $1.amount },
                    count: incomeItems.count,
                    hasRules: rules.contains { $0.isActive && $0.kind == .income }
                ),
                nextSentence: nextSentence(thisMonth: upcoming)
            )
        }
    }

    /// "내일 넷플릭스 17,000원이 나가요" / "12월 25일에 통신비 55,000원이 나가요".
    /// 이번 달에 남은 것이 없으면 다음 달 첫 반복.
    private func nextSentence(thisMonth upcoming: [RecurringMonthItem]) -> String? {
        let candidate: RecurringMonthItem?
        if let first = upcoming.first {
            candidate = first
        } else {
            candidate = store.recurringEntries(in: store.currentMonth.next).first { $0.status == .upcoming }
        }
        guard let item = candidate else { return nil }
        let verb: String = item.kind == .expense ? "나가요" : "들어와요"
        let parts: [String] = [dayPhrase(for: item.day), itemTitle(item), WonFormat.full(item.amount) + "이", verb]
        return parts.joined(separator: " ")
    }

    private func dayPhrase(for day: DayKey) -> String {
        let offset = store.today.days(to: day, calendar: store.calendar)
        switch offset {
        case 0:
            return "오늘"
        case 1:
            return "내일"
        case 2:
            return "모레"
        default:
            return DateText.monthDayLong(day) + "에"
        }
    }

    private func itemTitle(_ item: RecurringMonthItem) -> String {
        let trimmed = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if let category = store.category(item.categoryID), !category.name.isEmpty { return category.name }
        return item.kind.displayName
    }

    private func ruleSection(kind: TransactionKind) -> some View {
        let rules = store.rules(kind: kind)
        let total = store.monthlyRecurringTotal(kind: kind)
        return Section {
            ForEach(rules) { rule in
                ruleRow(rule)
            }
            addRow(kind: kind)
        } header: {
            ManageRecurringHeader(
                title: kind == .expense ? "고정 지출" : "고정 수입",
                totalText: rules.isEmpty ? nil : "이번 달 " + WonFormat.full(total)
            )
        } footer: {
            if kind == .income {
                Text("날짜가 되면 가계부에 자동으로 기록돼요. 31일로 정하면 짧은 달엔 말일에 기록해요.")
            }
        }
    }

    private func addRow(kind: TransactionKind) -> some View {
        let title: String = kind == .expense ? "고정 지출 추가" : "고정 수입 추가"
        return Button {
            openEditor(.create(kind: kind))
        } label: {
            ManageAddRowLabel(title)
        }
    }

    // MARK: - Row

    private func ruleRow(_ rule: RecurringRule) -> some View {
        Button {
            openEditor(.edit(id: rule.id))
        } label: {
            ManageRecurringRuleRow(
                rule: rule,
                category: store.category(rule.categoryID),
                method: store.paymentMethod(rule.paymentMethodID),
                nextDue: store.nextDueDay(for: rule.id),
                today: store.today
            )
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            // 확인 창을 띄우므로 destructive role 은 쓰지 않는다
            Button {
                requestDelete(rule)
            } label: {
                Label("삭제", systemImage: "trash")
            }
            .tint(Theme.danger)
            Button {
                toggleActive(rule)
            } label: {
                Label(pauseTitle(for: rule), systemImage: rule.isActive ? "pause.fill" : "play.fill")
            }
            .tint(rule.isActive ? Theme.warning : Theme.accentDeep)
        }
        .contextMenu {
            ruleMenu(for: rule)
        }
        // 확인 창은 밀거나 길게 눌렀던 그 줄에 붙인다
        .confirmationDialog(
            rule.kind.fixedName + "을 삭제할까요?",
            isPresented: deleteDialogBinding(for: rule),
            titleVisibility: .visible
        ) {
            deleteActions(for: rule)
        } message: {
            Text(deleteMessage(for: rule))
        }
    }

    @ViewBuilder
    private func ruleMenu(for rule: RecurringRule) -> some View {
        let monthName = DateText.monthShort(store.currentMonth)
        let status = thisMonthStatus(of: rule)
        Button {
            openEditor(.edit(id: rule.id))
        } label: {
            Label("편집", systemImage: "pencil")
        }
        if status == .upcoming || status == .due {
            Button {
                skipThisMonth(rule)
            } label: {
                Label(monthName + "만 건너뛰기", systemImage: "forward.end")
            }
        } else if status == .skipped {
            Button {
                unskipThisMonth(rule)
            } label: {
                Label(monthName + " 다시 반영하기", systemImage: "arrow.uturn.backward")
            }
        }
        Button {
            toggleActive(rule)
        } label: {
            Label(pauseTitle(for: rule), systemImage: rule.isActive ? "pause" : "play")
        }
        Divider()
        Button(role: .destructive) {
            requestDelete(rule)
        } label: {
            Label("삭제", systemImage: "trash")
        }
    }

    private func pauseTitle(for rule: RecurringRule) -> String {
        rule.isActive ? "일시정지" : "다시 시작"
    }

    private func thisMonthStatus(of rule: RecurringRule) -> RecurringMonthItem.Status? {
        store.recurringEntries(in: store.currentMonth).first { $0.ruleID == rule.id }?.status
    }

    // MARK: - Actions

    /// 반복 내역 편집 화면은 전역 시트(AppSheet.recurring)로 띄운다 (가계부에서 여는 것과 같은 화면)
    private func openEditor(_ mode: RecurringEditorMode) {
        router.present(.recurring(mode))
    }

    private func toggleActive(_ rule: RecurringRule) {
        let appStore = store
        let activate = !rule.isActive
        // 이름이 길어도 "멈췄어요"가 잘리지 않게 이름만 줄인다 (알림은 두 줄까지)
        let fullName = ManageRecurringRuleRow.displayTitle(for: rule, category: appStore.category(rule.categoryID))
        let name = EditorDefaults.shortened(fullName, limit: 12)
        withAnimation(Theme.snappy) {
            appStore.setRuleActive(rule.id, activate)
        }
        Haptics.selection()
        if activate {
            appStore.showToast(name + " 자동 기록을 다시 시작했어요", systemImage: "play.circle.fill")
        } else {
            appStore.showToast(name + " 자동 기록을 잠시 멈췄어요", systemImage: "pause.circle.fill")
        }
    }

    private func skipThisMonth(_ rule: RecurringRule) {
        store.skipRecurring(rule.id, month: store.currentMonth)
        Haptics.selection()
    }

    private func unskipThisMonth(_ rule: RecurringRule) {
        let month = store.currentMonth
        store.unskipRecurring(rule.id, month: month)
        Haptics.success()
        store.showToast(DateText.monthShort(month) + "에도 다시 반영할게요", systemImage: "arrow.uturn.backward")
    }

    private func requestDelete(_ rule: RecurringRule) {
        Haptics.warning()
        deleteCandidate = rule
    }

    private func recordedCount(for rule: RecurringRule) -> Int {
        store.data.transactions.filter { $0.recurringRuleID == rule.id }.count
    }

    @ViewBuilder
    private func deleteActions(for rule: RecurringRule) -> some View {
        if recordedCount(for: rule) > 0 {
            Button("기록된 내역도 삭제", role: .destructive) {
                deleteRule(rule, removeRecorded: true)
            }
            Button(rule.kind.fixedName + "만 삭제", role: .destructive) {
                deleteRule(rule, removeRecorded: false)
            }
        } else {
            Button("삭제", role: .destructive) {
                deleteRule(rule, removeRecorded: false)
            }
        }
        Button("취소", role: .cancel) {}
    }

    private func deleteMessage(for rule: RecurringRule) -> String {
        let count = recordedCount(for: rule)
        if count > 0 {
            return "지금까지 기록된 내역이 " + String(count) + "건 있어요. " + rule.kind.fixedName
                + "만 삭제하면 기록된 내역은 가계부에 그대로 남아요."
        }
        return "아직 기록된 내역은 없어요. 삭제해도 잠깐 동안은 되돌릴 수 있어요."
    }

    private func deleteRule(_ rule: RecurringRule, removeRecorded: Bool) {
        let appStore = store
        withAnimation(Theme.snappy) {
            appStore.deleteRule(rule.id, removeRecordedTransactions: removeRecorded)
        }
    }

    private func deleteDialogBinding(for rule: RecurringRule) -> Binding<Bool> {
        Binding(
            get: { deleteCandidate?.id == rule.id },
            set: { isPresented in
                if !isPresented && deleteCandidate?.id == rule.id {
                    deleteCandidate = nil
                }
            }
        )
    }
}

// MARK: - Overview

/// 맨 위 요약: "12월에 남은 고정 지출·수입" + 나갈 돈 / 들어올 돈 타일 + 다음 예정 한 줄
private struct ManageRecurringOverview: View {
    struct Figure {
        /// 이번 달 아직 반영되지 않은(예정) 금액
        let amount: Won
        /// 예정 건수
        let count: Int
        /// 사용 중인 규칙이 있는지
        let hasRules: Bool
    }

    let monthName: String
    let expense: Figure
    let income: Figure
    let nextSentence: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(monthName + "에 남은 " + RecurringRule.groupName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .shrinksOnlyIfNeeded(0.85)
                .accessibilityAddTraits(.isHeader)
            Grid(horizontalSpacing: 16, verticalSpacing: 10) {
                GridRow {
                    KeyFigureTile(
                        title: "나갈 돈",
                        value: WonFormat.full(expense.amount),
                        caption: caption(for: expense, emptyText: "고정 지출이 없어요", doneText: "이번 달은 다 나갔어요"),
                        valueColor: expense.amount > 0 ? Theme.outgoing : Theme.textPrimary
                    )
                    KeyFigureTile(
                        title: "들어올 돈",
                        value: WonFormat.full(income.amount),
                        caption: caption(for: income, emptyText: "고정 수입이 없어요", doneText: "이번 달은 다 들어왔어요"),
                        valueColor: income.amount > 0 ? Theme.income : Theme.textPrimary
                    )
                }
            }
            if let nextSentence {
                InsetHairline()
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "clock")
                        .accessibilityHidden(true)
                    Text(nextSentence)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
            }
        }
        .padding(.vertical, 2)
    }

    private func caption(for figure: Figure, emptyText: String, doneText: String) -> String {
        if figure.count > 0 {
            return String(figure.count) + "건 남았어요"
        }
        return figure.hasRules ? doneText : emptyText
    }
}

// MARK: - Header

/// 구역 머리글: "고정 지출 ············ 이번 달 112,990원"
private struct ManageRecurringHeader: View {
    let title: String
    let totalText: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .lineLimit(1)
            Spacer(minLength: 8)
            if let totalText {
                Text(totalText)
                    .monospacedDigit()
                    .shrinksOnlyIfNeeded(0.8)
                    .layoutPriority(1)
            }
        }
        .textCase(nil)
    }
}

// MARK: - Row content

/// 반복 규칙 한 줄:
/// [아이콘] 넷플릭스 (일시정지)                17,000원
///          매달 5일 · 국민카드                  다음 12.5
private struct ManageRecurringRuleRow: View {
    let rule: RecurringRule
    let category: LedgerCategory?
    let method: PaymentMethod?
    let nextDue: DayKey?
    let today: DayKey

    /// 제목 → 없으면 카테고리 이름 → 없으면 "지출"/"수입"
    static func displayTitle(for rule: RecurringRule, category: LedgerCategory?) -> String {
        let trimmed = rule.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if let category, !category.name.isEmpty { return category.name }
        return rule.kind.displayName
    }

    var body: some View {
        HStack(spacing: 12) {
            LedgerIcon(title: rule.title, category: category, kind: rule.kind)
                .opacity(isDimmed ? 0.45 : 1)
            VStack(alignment: .leading, spacing: 3) {
                titleLine
                scheduleLine
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// 종료 월이 지나서 더 반영되지 않는 규칙 (사용 중이어도 흐리게)
    private var isEnded: Bool {
        rule.isActive && nextDue == nil && rule.endMonth != nil
    }

    private var isDimmed: Bool {
        !rule.isActive || isEnded
    }

    private var titleLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(ManageRecurringRuleRow.displayTitle(for: rule, category: category))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(isDimmed ? Theme.textSecondary : Theme.textPrimary)
                .lineLimit(2)
                .truncationMode(.tail)
                .fixedSize(horizontal: false, vertical: true)
            if !rule.isActive {
                TagLabel("일시정지", systemImage: "pause.fill")
            } else if isEnded {
                TagLabel("끝남", systemImage: "checkmark")
            }
            Spacer(minLength: 8)
            AmountText(
                rule.amount,
                kind: rule.kind,
                showsSign: rule.kind == .income,
                size: 16,
                weight: .semibold,
                color: amountColor,
                keepsSize: true
            )
            .layoutPriority(1)
        }
    }

    private var scheduleLine: some View {
        HStack(spacing: 6) {
            Text(scheduleText)
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 8)
            if let next = nextLabel {
                if isSoon {
                    // 오늘·내일은 눈에 띄게 노란 태그로
                    TagLabel(next, palette: .yellow)
                } else {
                    Text(next)
                        .font(.footnote.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
        }
    }

    /// 가계부의 고정 지출·수입과 같이 나가는 돈은 파랑, 들어오는 돈은 빨강 (수입 색은 `AmountText` 가 정한다)
    private var amountColor: Color? {
        if isDimmed { return Theme.textTertiary }
        return rule.kind == .expense ? Theme.outgoing : nil
    }

    /// "매달 15일 · 국민카드 · 3월까지"
    private var scheduleText: String {
        var parts: [String] = []
        if rule.dayOfMonth >= 31 {
            parts.append("매달 말일")
        } else {
            parts.append("매달 " + String(rule.dayOfMonth) + "일")
        }
        if rule.kind == .expense, let method {
            let name = method.name.trimmingCharacters(in: .whitespacesAndNewlines)
            parts.append(name.isEmpty ? method.kind.displayName : name)
        }
        if let end = rule.endMonth {
            parts.append(DateText.monthTitle(end, hidingYear: today.year) + "까지")
        }
        return parts.joined(separator: " · ")
    }

    /// "오늘" / "내일" / "다음 12.15" (일시 정지·끝난 규칙, 2년 안에 예정이 없으면 없음)
    private var nextLabel: String? {
        guard rule.isActive, let nextDue else { return nil }
        let offset = today.days(to: nextDue)
        if offset == 0 { return "오늘" }
        if offset == 1 { return "내일" }
        return "다음 " + DateText.monthDay(nextDue)
    }

    /// 다음 예정일이 오늘이나 내일인지
    private var isSoon: Bool {
        guard let nextDue else { return false }
        return today.days(to: nextDue) <= 1
    }
}
