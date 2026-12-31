import SwiftUI

// MARK: - DayDetailSheet

/// 하루 상세 시트.
/// - 머리글: "12월 4일 금요일" 바로 옆의 ‹ › 로 날짜 이동(머리글을 좌우로 밀어도 된다), 오른쪽에 노란 + 와 닫기.
///   날짜 아래에는 두 건 이상일 때의 합계와 공휴일 이름. "오늘"이나 "D-3"은 적지 않는다 (사용자 요청 2026-12-31).
/// - + 는 이 날짜 + 지금 시각으로 적는다 (`HeaderAddButton`, 화면 맨 위의 것과 같은 단추). 묶음마다 있던 "지출 +" 알약을 대신한다 (사용자 요청 2026-12-31).
/// - 그 날의 일정, 지출, 수입 순서로 줄만 놓는다. 오늘이고 예산이 있으면 맨 아래에 "남은 예산으로 하루 12,400원씩 쓸 수 있어요".
/// - 일정(EventRow) → 일정 창(언제·어디서, 거기에 쓴 돈), 내역(TransactionRow) → 내역 편집 / 아직 기록 전인 반복 항목은 반복 설정.
/// - 밀어서 삭제(되돌리기 토스트), 반복 일정은 범위를 묻고, 할부는 전체 삭제를 한 번 더 확인한다.
struct DayDetailSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
            total: LedgerDayTotal(of: store.entries(on: shownDay), includesPending: true),
            countsDown: stepsBackward,
            calendar: store.calendar,
            onStep: { delta in step(by: delta) },
            onAdd: { kind in add(kind) },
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
        // 지출을 먼저, 수입을 뒤에
        let ordered: [LedgerEntry] = entries.filter { $0.kind == .expense } + entries.filter { $0.kind == .income }
        let rowIDs: [String] = occurrences.map { $0.id } + entries.map { $0.id }
        return List {
            ForEach(occurrences) { occurrence in
                eventRow(occurrence, entries: entries)
            }
            if !occurrences.isEmpty && !entries.isEmpty {
                Color.clear
                    .frame(height: 8)
                    .accessibilityHidden(true)
                    .modifier(CalPlainListRow())
            }
            ForEach(ordered) { entry in
                entryRow(entry)
            }
            if occurrences.isEmpty && entries.isEmpty {
                Text("이 날은 아직 비어 있어요")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.vertical, 6)
                    .modifier(CalPlainListRow())
            }
            if let hint = budgetHint {
                budgetFooter(hint)
                    .padding(.top, 20)
                    .padding(.bottom, 12)
                    .modifier(CalPlainListRow())
            }
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 1)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        // 적거나 지운 줄이 툭 생기거나 사라지지 않게
        .animation(reduceMotion ? nil : Motion.settle, value: rowIDs)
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
        .accessibilityElement(children: .combine)
    }

    // MARK: Rows

    private func eventRow(_ occurrence: EventOccurrence, entries: [LedgerEntry]) -> some View {
        Button {
            nestedSheet = AppRouter.detailSheet(for: occurrence)
        } label: {
            EventRow(
                occurrence: occurrence,
                day: shownDay,
                spending: store.spending(for: occurrence),
                listedEntries: entries
            )
        }
        .modifier(CalPlainListRow())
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
            // 방금 적은 줄이 잠깐 노랗게 켜진다. 색은 줄 양옆으로 조금 넓게 깐다
            .padding(.horizontal, 10)
            .ledgerJustAddedGlow(entry.transactionID)
            .padding(.horizontal, -10)
        }
        .modifier(CalPlainListRow())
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

    // MARK: Actions

    /// 오늘을 보고 있고 이번 달 예산이 있으면 남은 예산 안내 한 줄
    private var budgetHint: CalBudgetHint? {
        guard shownDay == store.today else { return nil }
        let status = store.budgetStatus(for: shownDay.monthKey)
        guard status.hasBudget, status.phase == .current else { return nil }
        if status.overAmount > 0 {
            return CalBudgetHint(
                text: "이번 달 예산을 " + WonFormat.full(status.overAmount) + " 넘었어요",
                systemImage: "exclamationmark.circle.fill",
                tint: Theme.overText
            )
        }
        if status.dailyAllowance > 0 {
            return CalBudgetHint(
                text: "남은 예산으로 하루 " + WonFormat.full(status.dailyAllowance) + "씩 쓸 수 있어요",
                systemImage: "wonsign.circle.fill",
                tint: Theme.accentText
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

/// 상자와 구분선이 없는 목록 줄
private struct CalPlainListRow: ViewModifier {
    func body(content: Content) -> some View {
        content
            .listRowSeparator(.hidden)
            .listRowBackground(Theme.background)
            .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
    }
}

// MARK: - Header

private struct CalDaySheetHeader: View {
    let day: DayKey
    let today: DayKey
    let holidays: [Holiday]
    /// 한 건뿐이면 nil
    let total: LedgerDayTotal?
    /// 전날로 움직였으면 숫자가 아래로 굴러간다
    let countsDown: Bool
    let calendar: Calendar
    let onStep: (Int) -> Void
    let onAdd: (QuickAddKind) -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            titleRow
            if total != nil || showsYear || !holidays.isEmpty {
                infoRow
            }
        }
        .padding(.leading, 20)
        // 닫기 단추의 누르는 자리(44pt)만큼 당겨서, 보이는 동그라미가 아래 금액과 줄이 맞는다 (일정 창과 같다)
        .padding(.trailing, 14)
        .padding(.top, 20)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .simultaneousGesture(daySwipe)
    }

    private var titleRow: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(DateText.dayTitle(day, calendar: calendar))
                .font(.title3.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText(countsDown: countsDown))
                .accessibilityAddTraits(.isHeader)
                .layoutPriority(1)
            HStack(spacing: -8) {
                GlyphCircleButton("chevron.left", label: "전날", style: .plain, diameter: 32) {
                    onStep(-1)
                }
                GlyphCircleButton("chevron.right", label: "다음 날", style: .plain, diameter: 32) {
                    onStep(1)
                }
            }
            Spacer(minLength: 0)
            HeaderAddButton(dayTitle: DateText.monthDayLong(day), diameter: 32, onSelect: onAdd)
            GlyphCircleButton("xmark", label: "닫기", diameter: 32) {
                onClose()
            }
        }
    }

    /// 날짜 아래 한 줄: 왼쪽에 "지출 2건"과 이름표, 오른쪽 끝에 "총 126,000원" (달력 아래의 하루 내용과 같은 배치)
    private var infoRow: some View {
        HStack(spacing: 8) {
            if let total {
                Text(total.countText)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .transition(.opacity)
            }
            if showsYear {
                // ‹ › 로 해를 넘겼을 때 어느 해인지 헷갈리지 않게
                TagLabel(DateText.yearTitle(day.year))
            }
            ForEach(holidays) { holiday in
                TagLabel(holiday.name, palette: .red)
            }
            Spacer(minLength: 0)
            if let total {
                DayTotalLabel(total, isPending: day > today, minimumScale: 0.6)
                    .layoutPriority(1)
                    .transition(.opacity)
            }
        }
        // 위의 ✕ 원 끝과 같은 자리(20)에서 끝난다
        .padding(.trailing, 6)
    }

    /// 올해가 아닌 날이면 연도 태그를 붙인다
    private var showsYear: Bool {
        day.year != today.year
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

/// 오늘의 예산 안내 한 줄
private struct CalBudgetHint {
    var text: String
    var systemImage: String
    var tint: Color
}
