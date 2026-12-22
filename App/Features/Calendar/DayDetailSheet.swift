import SwiftUI

// MARK: - DayDetailSheet

/// 하루 상세 시트.
/// - 머리글: "12월 4일 금요일" + 오늘/내일/D-n·공휴일 태그 + "지출 21,000원 · 수입 0원", ‹ › 로 날짜 이동(머리글을 좌우로 밀어도 된다).
///   오늘이고 예산이 있으면 내역 아래에 "남은 예산으로 하루 12,400원씩 쓸 수 있어요"를 덧붙인다
///   (머리글에 두면 작은 화면의 중간 높이 시트에서 목록 자리가 줄어든다).
/// - 일정(EventRow) → 일정 편집, 내역(TransactionRow) → 내역 편집 / 아직 기록 전인 반복 항목은 반복 설정.
/// - 밀어서 삭제(되돌리기 토스트), 반복 일정은 범위를 묻고, 할부는 전체 삭제를 한 번 더 확인한다.
/// - 아래 고정 버튼: 일정 추가 / 수입 입력 / 지출 입력 (이 날짜 + 지금 시각).
struct DayDetailSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss

    @State private var shownDay: DayKey
    @State private var nestedSheet: AppSheet?
    @State private var repeatingEventToDelete: EventOccurrence?
    @State private var installmentToDelete: LedgerEntry?
    /// 마지막으로 전날(‹)로 움직였는지 — 숫자가 바뀌는 방향을 맞춘다
    @State private var stepsBackward = false

    init(day: DayKey) {
        _shownDay = State(initialValue: day)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            listArea
        }
        .background(Theme.background.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .sheet(item: $nestedSheet) { sheet in
            nestedSheetView(sheet)
        }
        .onChange(of: router.selectedDay) { _, newDay in
            follow(newDay)
        }
    }

    /// 시트가 떠 있는 동안 위젯·알림 딥링크나 자정 넘김으로 선택한 날이 바뀌면 그 날을 보여 준다.
    /// (‹ › 로 다른 날로 옮겨 둔 뒤 같은 날의 딥링크가 오면 시트 id 가 같아 새로 뜨지 않기 때문)
    private func follow(_ newDay: DayKey) {
        guard newDay != shownDay else { return }
        stepsBackward = newDay < shownDay
        withAnimation(Theme.snappy) {
            shownDay = newDay
        }
    }

    private func nestedSheetView(_ sheet: AppSheet) -> some View {
        AppSheetView(sheet: sheet)
            .environment(store)
            .environment(router)
    }

    // MARK: Header

    private var header: some View {
        CalDaySheetHeader(
            day: shownDay,
            today: store.today,
            holidays: store.holidays(on: shownDay),
            total: store.dayTotal(on: shownDay),
            countsDown: stepsBackward,
            calendar: store.calendar,
            onStep: { delta in step(by: delta) },
            onClose: { dismiss() }
        )
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    @ViewBuilder
    private func installmentDialogActions(_ entry: LedgerEntry) -> some View {
        Button("할부 전체 삭제", role: .destructive) {
            if let id = entry.transactionID {
                store.deleteTransaction(id)
            }
        }
        Button("취소", role: .cancel) {}
    }

    // MARK: List

    private var listArea: some View {
        dayList(occurrences: store.occurrences(on: shownDay), entries: store.entries(on: shownDay))
            .toastOverlay()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                actionBar
            }
    }

    @ViewBuilder
    private func repeatingDialogActions(_ occurrence: EventOccurrence) -> some View {
        Button("이 일정만 삭제", role: .destructive) {
            deleteRepeating(occurrence, scope: .thisOccurrence)
        }
        Button("이후 모든 일정 삭제", role: .destructive) {
            deleteRepeating(occurrence, scope: .thisAndFollowing)
        }
        Button("모든 일정 삭제", role: .destructive) {
            deleteRepeating(occurrence, scope: .all)
        }
        Button("취소", role: .cancel) {}
    }

    private func dayList(occurrences: [EventOccurrence], entries: [LedgerEntry]) -> some View {
        List {
            if occurrences.isEmpty && entries.isEmpty {
                emptyDaySection
            } else {
                eventSection(occurrences)
                entrySection(entries)
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
    }

    /// 일정도 내역도 없는 날: 한 칸짜리 안내 (오늘이면 아래에 예산 안내)
    @ViewBuilder
    private var emptyDaySection: some View {
        if let hint = budgetHint {
            Section {
                emptyDayRow
            } footer: {
                budgetFooter(hint)
            }
        } else {
            Section {
                emptyDayRow
            }
        }
    }

    private var emptyDayRow: some View {
        EmptyStateView(
            symbol: "sparkles",
            title: "이 날은 아직 비어 있어요",
            message: "아래 버튼으로 일정이나 지출을 바로 추가해 보세요",
            isCompact: true
        )
        .listRowInsets(EdgeInsets())
        .listRowBackground(Theme.card)
    }

    /// 목록 맨 아래의 예산 안내: "남은 예산으로 하루 12,400원씩 쓸 수 있어요" (여러 줄 가능, 잘리지 않는다)
    private func budgetFooter(_ hint: CalBudgetHint) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: hint.systemImage)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(hint.tint)
                .accessibilityHidden(true)
            Text(hint.text)
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .textCase(nil)
        .padding(.top, 2)
        .accessibilityElement(children: .combine)
    }

    private func eventSection(_ occurrences: [EventOccurrence]) -> some View {
        Section {
            if occurrences.isEmpty {
                EmptyStateView(
                    symbol: "calendar",
                    title: "일정이 없어요",
                    message: "‘일정 추가’로 계획을 적어 둘 수 있어요",
                    isCompact: true
                )
                .listRowInsets(EdgeInsets())
                .listRowBackground(Theme.card)
            } else {
                ForEach(occurrences) { occurrence in
                    eventRow(occurrence)
                }
            }
        } header: {
            sectionHeader("일정", count: occurrences.count)
        }
    }

    /// 내역 구역. 오늘이고 예산이 있으면 아래에 남은 예산 안내를 붙인다.
    @ViewBuilder
    private func entrySection(_ entries: [LedgerEntry]) -> some View {
        if let hint = budgetHint {
            Section {
                entryRows(entries)
            } header: {
                sectionHeader("내역", count: entries.count)
            } footer: {
                budgetFooter(hint)
            }
        } else {
            Section {
                entryRows(entries)
            } header: {
                sectionHeader("내역", count: entries.count)
            }
        }
    }

    @ViewBuilder
    private func entryRows(_ entries: [LedgerEntry]) -> some View {
        if entries.isEmpty {
            EmptyStateView(
                symbol: "wonsign.circle",
                title: isFuture ? "예정된 내역이 없어요" : "기록한 내역이 없어요",
                message: isFuture ? "미리 적어 두면 예정으로 보여요" : "‘지출 입력’으로 바로 기록할 수 있어요",
                isCompact: true
            )
            .listRowInsets(EdgeInsets())
            .listRowBackground(Theme.card)
        } else {
            ForEach(entries) { entry in
                entryRow(entry)
            }
        }
    }

    private func sectionHeader(_ title: String, count: Int) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
            if count > 0 {
                Text(String(count))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .textCase(nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: Rows

    private func eventRow(_ occurrence: EventOccurrence) -> some View {
        Button {
            nestedSheet = AppRouter.editorSheet(for: occurrence)
        } label: {
            EventRow(occurrence: occurrence, day: shownDay)
        }
        .listRowBackground(Theme.card)
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        .swipeActions(edge: .trailing, allowsFullSwipe: !occurrence.isRepeating) {
            Button(role: occurrence.isRepeating ? nil : ButtonRole.destructive) {
                delete(occurrence)
            } label: {
                Label("삭제", systemImage: "trash")
            }
            .tint(Theme.danger)
        }
        // 확인 창은 밀었던 그 줄에 붙인다
        .confirmationDialog(
            "반복 일정이에요",
            isPresented: repeatingDialogShown(for: occurrence),
            titleVisibility: .visible
        ) {
            repeatingDialogActions(occurrence)
        } message: {
            Text("어떤 일정을 삭제할까요?")
        }
    }

    private func entryRow(_ entry: LedgerEntry) -> some View {
        Button {
            openEditor(for: entry)
        } label: {
            TransactionRow(
                entry: entry,
                category: store.category(entry.categoryID),
                paymentMethod: store.paymentMethod(entry.paymentMethodID)
            )
        }
        .listRowBackground(Theme.card)
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        .swipeActions(edge: .trailing, allowsFullSwipe: entry.origin != .installment) {
            entrySwipeActions(entry)
        }
        .confirmationDialog(
            "할부 전체를 삭제할까요?",
            isPresented: installmentDialogShown(for: entry),
            titleVisibility: .visible
        ) {
            installmentDialogActions(entry)
        } message: {
            Text(installmentMessage(for: entry))
        }
    }

    @ViewBuilder
    private func entrySwipeActions(_ entry: LedgerEntry) -> some View {
        if let transactionID = entry.transactionID {
            if entry.origin == .installment {
                // 할부는 모든 회차가 함께 지워지므로 한 번 더 묻는다.
                Button {
                    Haptics.warning()
                    installmentToDelete = entry
                } label: {
                    Label("삭제", systemImage: "trash")
                }
                .tint(Theme.danger)
            } else {
                Button(role: .destructive) {
                    Haptics.warning()
                    store.deleteTransaction(transactionID)
                } label: {
                    Label("삭제", systemImage: "trash")
                }
            }
        } else if let ruleID = entry.recurringRuleID {
            // 아직 기록되지 않은 반복 항목: 이번 달만 건너뛴다 (되돌리기 가능).
            Button {
                Haptics.selection()
                store.skipRecurring(ruleID, month: entry.day.monthKey)
            } label: {
                Label("건너뛰기", systemImage: "forward.end")
            }
            .tint(Theme.warning)
        }
    }

    // MARK: Action bar

    private var actionBar: some View {
        HStack(spacing: 8) {
            actionButton(.event, title: "일정 추가", isProminent: false)
            actionButton(.income, title: "수입 입력", isProminent: false)
            actionButton(.expense, title: "지출 입력", isProminent: true)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Theme.background)
        .background(alignment: .top) {
            // 목록이 버튼 뒤로 지나갈 때 부드럽게 사라지게
            LinearGradient(
                colors: [Theme.background.opacity(0), Theme.background],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 16)
            .offset(y: -16)
            .allowsHitTesting(false)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func actionButton(_ kind: QuickAddKind, title: String, isProminent: Bool) -> some View {
        Button {
            add(kind)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: kind.systemImage)
                    .font(.subheadline.weight(.semibold))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(CalSheetActionStyle(isProminent: isProminent))
        .accessibilityLabel(title)
    }

    // MARK: Actions

    private var isFuture: Bool {
        shownDay > store.today
    }

    /// 오늘을 보고 있고 이번 달 예산이 있으면 남은 예산 안내 한 줄
    private var budgetHint: CalBudgetHint? {
        guard shownDay == store.today else { return nil }
        let status = store.budgetStatus(for: shownDay.monthKey)
        guard status.hasBudget, status.phase == .current else { return nil }
        if status.overAmount > 0 {
            return CalBudgetHint(
                text: "이번 달 예산을 " + WonFormat.full(status.overAmount) + " 넘었어요",
                systemImage: "exclamationmark.circle.fill",
                tint: Theme.danger
            )
        }
        if status.dailyAllowance > 0 {
            return CalBudgetHint(
                text: "남은 예산으로 하루 " + WonFormat.full(status.dailyAllowance) + "씩 쓸 수 있어요",
                systemImage: "wonsign.circle.fill",
                tint: Theme.accent
            )
        }
        return CalBudgetHint(
            text: "예정 지출까지 더하면 이번 달 예산을 다 써요",
            systemImage: "exclamationmark.circle.fill",
            tint: Theme.warning
        )
    }

    private func step(by delta: Int) {
        let next = shownDay.adding(days: delta, calendar: store.calendar)
        Haptics.selection()
        stepsBackward = delta < 0
        withAnimation(Theme.snappy) {
            shownDay = next
        }
        // 시트를 닫았을 때 달력도 이 날을 가리키게
        if router.month != next.monthKey {
            router.goTo(month: next.monthKey, now: store.now)
        }
        router.selectedDay = next
    }

    private func add(_ kind: QuickAddKind) {
        if router.month.contains(shownDay) {
            router.selectedDay = shownDay
        }
        let date = CalQuickDate.date(for: shownDay, calendar: store.calendar)
        nestedSheet = AppRouter.createSheet(for: kind, date: date)
    }

    private func openEditor(for entry: LedgerEntry) {
        if let sheet = AppRouter.editorSheet(for: entry) {
            nestedSheet = sheet
        }
    }

    private func delete(_ occurrence: EventOccurrence) {
        Haptics.warning()
        if occurrence.isRepeating {
            repeatingEventToDelete = occurrence
        } else {
            store.deleteEvent(occurrence.eventID)
        }
    }

    private func deleteRepeating(_ occurrence: EventOccurrence, scope: EventEditScope) {
        // 반복 일정에서 빼는 날은 그 회차가 시작한 날이다.
        let startDay = EventExpander.firstDay(of: occurrence, calendar: store.calendar)
        store.deleteEvent(occurrence.eventID, scope: scope, occurrenceDay: startDay)
    }

    private func installmentMessage(for entry: LedgerEntry) -> String {
        if let total = entry.installmentTotal, total > 1 {
            return String(total) + "개월 할부 기록이 모든 회차에서 지워져요"
        }
        return "할부 기록이 모든 회차에서 지워져요"
    }

    private func repeatingDialogShown(for occurrence: EventOccurrence) -> Binding<Bool> {
        Binding(
            get: { repeatingEventToDelete?.id == occurrence.id },
            set: { isShown in
                if !isShown && repeatingEventToDelete?.id == occurrence.id {
                    repeatingEventToDelete = nil
                }
            }
        )
    }

    private func installmentDialogShown(for entry: LedgerEntry) -> Binding<Bool> {
        Binding(
            get: { installmentToDelete?.id == entry.id },
            set: { isShown in
                if !isShown && installmentToDelete?.id == entry.id {
                    installmentToDelete = nil
                }
            }
        )
    }
}

// MARK: - Header

private struct CalDaySheetHeader: View {
    let day: DayKey
    let today: DayKey
    let holidays: [Holiday]
    let total: MonthLedger.DayTotal
    /// 전날로 움직였으면 숫자가 아래로 굴러간다
    let countsDown: Bool
    let calendar: Calendar
    let onStep: (Int) -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            titleRow
            if !holidays.isEmpty || showsYear {
                tagRow
            }
            summaryRow
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .simultaneousGesture(daySwipe)
    }

    private var titleRow: some View {
        HStack(alignment: .center, spacing: 4) {
            Text(DateText.dayTitle(day, calendar: calendar))
                .font(.title2.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText(countsDown: countsDown))
                .accessibilityAddTraits(.isHeader)
                .layoutPriority(1)
            if let tag = relativeTag {
                TagLabel(tag.text, palette: tag.palette)
                    .padding(.leading, 4)
            }
            Spacer(minLength: 4)
            HStack(spacing: -4) {
                GlyphCircleButton("chevron.left", label: "전날", style: .raised, diameter: 32) {
                    onStep(-1)
                }
                GlyphCircleButton("chevron.right", label: "다음 날", style: .raised, diameter: 32) {
                    onStep(1)
                }
            }
            GlyphCircleButton("xmark", label: "닫기", style: .raised, diameter: 32) {
                onClose()
            }
        }
    }

    private var tagRow: some View {
        HStack(spacing: 6) {
            if showsYear {
                // ‹ › 로 해를 넘겼을 때 어느 해인지 헷갈리지 않게
                TagLabel(DateText.yearTitle(day.year))
            }
            ForEach(holidays) { holiday in
                TagLabel(holiday.name, palette: .red)
            }
        }
    }

    /// 올해가 아닌 날이면 연도 태그를 붙인다
    private var showsYear: Bool {
        day.year != today.year
    }

    /// 오늘 / 내일 / 어제 / D-n
    private var relativeTag: CalRelativeTag? {
        let offset = today.days(to: day, calendar: calendar)
        switch offset {
        case 0:
            return CalRelativeTag(text: "오늘", palette: .blue)
        case 1:
            return CalRelativeTag(text: "내일", palette: .gray)
        case -1:
            return CalRelativeTag(text: "어제", palette: .gray)
        case 2...999:
            return CalRelativeTag(text: "D-" + String(offset), palette: .gray)
        default:
            return nil
        }
    }

    private var summaryRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) {
                figureList
            }
            VStack(alignment: .leading, spacing: 4) {
                figureList
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var figureList: some View {
        ForEach(figures) { figure in
            HStack(spacing: 4) {
                Text(figure.label)
                    .foregroundStyle(Theme.textSecondary)
                Text(figure.amount)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(figure.color)
                    .contentTransition(.numericText(value: Double(figure.value)))
                    .layoutPriority(1)
            }
            .font(.subheadline)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        }
    }

    /// 지난날·오늘: 지출 · 수입. 다가오는 날: 예정 금액이 있으면 예정 지출 · 예정 수입.
    /// 예정 금액은 달력 머리글·내역 줄과 같이 옅은 색(secondary)으로 보여 준다.
    private var figures: [CalSummaryFigure] {
        var list: [CalSummaryFigure] = []
        if day > today {
            if total.pendingExpense > 0 {
                list.append(CalSummaryFigure(
                    id: "pendingExpense",
                    label: "예정 지출",
                    amount: WonFormat.full(total.pendingExpense),
                    value: total.pendingExpense,
                    color: Theme.textSecondary
                ))
            }
            if total.pendingIncome > 0 {
                list.append(CalSummaryFigure(
                    id: "pendingIncome",
                    label: "예정 수입",
                    amount: WonFormat.signed(total.pendingIncome, kind: .income),
                    value: total.pendingIncome,
                    color: Theme.textSecondary
                ))
            }
            if !list.isEmpty {
                return list
            }
        }
        // 0원인 쪽은 적지 않는다. 둘 다 없을 때만 "지출 0원"
        let hasIncome = total.income > 0
        if total.expense > 0 || !hasIncome {
            list.append(CalSummaryFigure(
                id: "expense",
                label: "지출",
                amount: WonFormat.full(total.expense),
                value: total.expense,
                color: Theme.textPrimary
            ))
        }
        if hasIncome {
            list.append(CalSummaryFigure(
                id: "income",
                label: "수입",
                amount: WonFormat.signed(total.income, kind: .income),
                value: total.income,
                color: Theme.income
            ))
        }
        return list
    }

    /// 머리글을 좌우로 밀면 전날 / 다음 날 (세로로 밀면 시트 크기 조절에 맡긴다)
    private var daySwipe: some Gesture {
        DragGesture(minimumDistance: 20)
            .onEnded { value in
                let dx = value.translation.width
                let dy = value.translation.height
                guard abs(dx) > 60, abs(dx) > abs(dy) * 1.5 else { return }
                onStep(dx < 0 ? 1 : -1)
            }
    }
}

private struct CalRelativeTag {
    var text: String
    var palette: PaletteColor
}

private struct CalSummaryFigure: Identifiable {
    var id: String
    var label: String
    var amount: String
    /// 숫자 전환 애니메이션용 원래 금액
    var value: Won
    var color: Color
}

/// 오늘의 예산 안내 한 줄
private struct CalBudgetHint {
    var text: String
    var systemImage: String
    var tint: Color
}

// MARK: - Action button style

/// 하단 추가 버튼: 주 버튼은 꽉 찬 파랑, 나머지는 옅은 파랑
private struct CalSheetActionStyle: ButtonStyle {
    let isProminent: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous)
        return configuration.label
            .foregroundStyle(isProminent ? Theme.textOnAccent : Theme.accent)
            .padding(.horizontal, 6)
            .background {
                shape.fill(isProminent ? Theme.accent : Theme.accentSoft)
            }
            .contentShape(shape)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .brightness(configuration.isPressed ? -0.03 : 0)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}
