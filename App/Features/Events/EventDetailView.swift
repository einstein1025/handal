import SwiftUI

// MARK: - EventDetailView

/// 일정 하나의 창: 언제·어디서인지와 거기에 쓴 돈 (사용자가 준 시안 v4.3, 2026-12-29).
///
/// - 위: 날짜, "수정", 더 보기(삭제), 닫기. 그 아래 제목·시간·장소·반복·알림·메모.
/// - "이 일정에 쓴 돈": 연결한 지출의 합계와 카테고리 비율 막대, 그리고 한 건씩. 줄을 누르면 그 내역을 고치고,
///   밀거나 길게 누르면 연결만 푼다 (지출은 그대로 남는다). 한 건뿐이면 합계와 막대 없이 그 줄만 보인다
///   (같은 금액이 두 번 나오지 않게, 사용자 요청 2026-12-30).
/// - 합계는 연결한 지출만 센다. 할부로 산 것은 한 달 몫이 아니라 산 값 전체다.
/// - 일정을 고쳐서 이 회차가 다른 날이나 새 일정으로 옮겨 가면 따라가고, 지워지면 창을 닫는다.
struct EventDetailView: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var eventID: UUID
    @State private var start: Date
    /// 마지막으로 보여 준 내용. 일정이 지워져 창이 내려가는 동안 빈 화면이 되지 않게 한다
    @State private var remembered: EventDetailSnapshot?
    @State private var nestedSheet: AppSheet?
    /// 이 창 위에 다른 창이 떠 있는지. 위의 창이 다 내려간 뒤에 이 창을 닫는다
    @State private var isCovered = false
    @State private var isAskingDelete = false
    @State private var isClosing = false
    /// "수정"을 누를 때의 일정과 그때 있던 일정들. 고친 회차가 어디로 갔는지 찾는 데 쓴다
    @State private var eventBeforeEdit: CalendarEvent?
    @State private var eventIDsBeforeEdit: Set<UUID> = []

    /// - Parameter start: 반복 일정에서 누른 회차의 시작 시각 (반복하지 않는 일정이면 쓰지 않는다)
    init(eventID: UUID, start: Date) {
        _eventID = State(initialValue: eventID)
        _start = State(initialValue: start)
    }

    var body: some View {
        let live: EventDetailSnapshot? = snapshot
        VStack(spacing: 0) {
            if let shown = live ?? remembered {
                header(shown)
                detailList(shown)
            } else {
                missingNotice
            }
        }
        .background(Theme.background.ignoresSafeArea())
        // 일정이 없어져 곧 내려갈 창에는 띄우지 않는다. 아래 화면에 같은 안내가 뜬다
        .toastOverlay(bottomPadding: 84, isHidden: isClosing || live == nil)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .sheet(item: $nestedSheet, onDismiss: { coverClosed() }) { sheet in
            AppSheetView(sheet: sheet)
                .environment(store)
                .environment(router)
        }
        .onChange(of: live, initial: true) { _, newValue in
            contentChanged(to: newValue)
        }
    }

    // MARK: - Occurrence

    /// 지금 저장된 내용으로 찾은 이 회차. 지워졌으면 nil
    private var snapshot: EventDetailSnapshot? {
        guard let event = store.event(eventID),
              let occurrence = EventDetailText.occurrence(of: event, start: start, calendar: store.calendar) else {
            return nil
        }
        return EventDetailSnapshot(event: event, occurrence: occurrence, spending: store.spending(for: occurrence))
    }

    private func contentChanged(to live: EventDetailSnapshot?) {
        if let live {
            remembered = live
            // 날짜를 옮긴 뒤 반복을 켜도 그 회차를 찾도록 맞춰 둔다
            start = live.occurrence.start
            return
        }
        // 처음부터 없던 일정이면 안내를 보여 준다
        guard remembered != nil else { return }
        if followEdit() { return }
        if !isCovered {
            close()
        }
    }

    /// 위에 떠 있던 창이 다 내려간 뒤
    private func coverClosed() {
        isCovered = false
        eventBeforeEdit = nil
        eventIDsBeforeEdit = []
        if remembered != nil && snapshot == nil {
            close()
        }
    }

    /// 고친 회차를 따라간다: 시리즈를 며칠 옮겼으면 그만큼 옮긴 날로, 새 일정으로 떨어져 나갔으면 그 일정으로.
    private func followEdit() -> Bool {
        guard let before = eventBeforeEdit else { return false }
        let calendar = store.calendar
        if let updated = store.event(before.id), updated != before {
            let oldDay = DayKey(date: before.start, calendar: calendar)
            let newDay = DayKey(date: updated.start, calendar: calendar)
            let shownDay = DayKey(date: before.isRepeating ? start : before.start, calendar: calendar)
            let movedDay = shownDay.adding(days: oldDay.days(to: newDay, calendar: calendar), calendar: calendar)
            let movedDate = movedDay.date(calendar: calendar)
            if let moved = EventDetailText.occurrence(of: updated, start: movedDate, calendar: calendar) {
                start = moved.start
                return true
            }
        }
        if let made = store.data.events.first(where: { !eventIDsBeforeEdit.contains($0.id) }) {
            eventID = made.id
            start = made.start
            return true
        }
        return false
    }

    private func close() {
        guard !isClosing else { return }
        isClosing = true
        dismiss()
    }

    private func showSheet(_ sheet: AppSheet) {
        isCovered = true
        nestedSheet = sheet
    }

    private func openEditor(for shown: EventDetailSnapshot) {
        eventBeforeEdit = shown.event
        eventIDsBeforeEdit = Set(store.data.events.map { $0.id })
        showSheet(AppRouter.editorSheet(for: shown.occurrence))
    }

    // MARK: - Header

    private func header(_ shown: EventDetailSnapshot) -> some View {
        HStack(alignment: .center, spacing: 0) {
            Text(EventDetailText.date(of: shown.occurrence, today: store.today, calendar: store.calendar))
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            editButton(shown)
            moreMenu(shown)
            GlyphCircleButton("xmark", label: "닫기", diameter: 32) {
                dismiss()
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 14)
        .padding(.top, 16)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func editButton(_ shown: EventDetailSnapshot) -> some View {
        Button {
            openEditor(for: shown)
        } label: {
            Text("수정")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 14)
                .frame(height: 32)
                .background(Theme.elevated, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.92))
        .accessibilityLabel("일정 수정")
    }

    private func moreMenu(_ shown: EventDetailSnapshot) -> some View {
        let isRepeating = shown.occurrence.isRepeating
        let title: String = isRepeating ? "반복 일정이에요" : "이 일정을 삭제할까요?"
        return Menu {
            Button(role: .destructive) {
                Haptics.warning()
                isAskingDelete = true
            } label: {
                Label("일정 삭제", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 32, height: 32)
                .background(Theme.elevated, in: Circle())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(SoftPressButtonStyle(scale: 0.92))
        .accessibilityLabel("더 보기")
        .confirmationDialog(title, isPresented: $isAskingDelete, titleVisibility: .visible) {
            deleteActions(shown.occurrence)
        } message: {
            Text(deleteMessage(shown))
        }
    }

    // MARK: - Delete

    @ViewBuilder
    private func deleteActions(_ occurrence: EventOccurrence) -> some View {
        if occurrence.isRepeating {
            Button("이 일정만 삭제", role: .destructive) {
                delete(occurrence, scope: .thisOccurrence)
            }
            Button("이후 모든 일정 삭제", role: .destructive) {
                delete(occurrence, scope: .thisAndFollowing)
            }
            Button("모든 일정 삭제", role: .destructive) {
                delete(occurrence, scope: .all)
            }
        } else {
            Button("일정 삭제", role: .destructive) {
                delete(occurrence, scope: .all)
            }
        }
        Button("취소", role: .cancel) {}
    }

    private func deleteMessage(_ shown: EventDetailSnapshot) -> String {
        let linked = shown.spending.isEmpty ? "" : "연결한 지출은 그대로 남아요. "
        if shown.occurrence.isRepeating {
            return linked + "어떤 일정을 삭제할까요?"
        }
        return linked + "삭제한 뒤 바로 되돌릴 수 있어요"
    }

    /// 되돌리기 안내는 이 창이 내려간 뒤 아래 화면에 뜬다
    private func delete(_ occurrence: EventOccurrence, scope: EventEditScope) {
        guard !isClosing else { return }
        isClosing = true
        // 반복 일정에서 빼는 날은 그 회차가 시작한 날이다
        let startDay = EventExpander.firstDay(of: occurrence, calendar: store.calendar)
        store.deleteEvent(occurrence.eventID, scope: scope, occurrenceDay: startDay)
        dismiss()
    }

    // MARK: - Content

    private func detailList(_ shown: EventDetailSnapshot) -> some View {
        List {
            EventDetailOverview(occurrence: shown.occurrence, lines: infoLines(shown))
                .padding(.top, 4)
                .modifier(EventPlainListRow())
            if shown.spending.isEmpty {
                emptyNote(shown.occurrence)
                    .padding(.top, 28)
                    .modifier(EventPlainListRow())
            } else {
                let hasTotal = shown.spending.count > 1
                if hasTotal {
                    EventSpendingSummary(
                        total: shown.spending.total,
                        parts: EventSpendingPart.parts(of: shown.spending) { store.category($0) }
                    )
                    .padding(.top, 26)
                    .modifier(EventPlainListRow())
                }
                linkedHeader(count: shown.spending.count)
                    .padding(.top, hasTotal ? 18 : 26)
                    .padding(.bottom, 4)
                    .modifier(EventPlainListRow())
                ForEach(shown.spending.records) { record in
                    expenseRow(record)
                }
            }
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 1)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .animation(reduceMotion ? nil : Motion.settle, value: shown.spending)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            linkBar(shown.occurrence)
        }
    }

    private func linkBar(_ occurrence: EventOccurrence) -> some View {
        EventBottomBar {
            Button {
                showSheet(.linkExpenses(eventID: occurrence.eventID, start: occurrence.start))
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.bold))
                        .accessibilityHidden(true)
                    Text("지출 연결")
                }
            }
            .buttonStyle(FilledActionButtonStyle())
            .accessibilityHint("이 일정에 쓴 지출을 골라요")
        }
    }

    /// 장소 · 반복 · 알림 · 메모 (적어 둔 것만)
    private func infoLines(_ shown: EventDetailSnapshot) -> [EventDetailLine] {
        var lines: [EventDetailLine] = []
        let place = EventDetailText.clean(shown.occurrence.location)
        if !place.isEmpty {
            lines.append(EventDetailLine(symbol: "mappin.and.ellipse", text: place))
        }
        if let repeats = EventDetailText.repeats(shown.event, calendar: store.calendar) {
            lines.append(EventDetailLine(symbol: "repeat", text: repeats))
        }
        if let alert = EventDetailText.alert(shown.event, arrives: store.settings.sendsEventAlerts) {
            lines.append(EventDetailLine(symbol: "bell", text: alert))
        }
        let note = EventDetailText.clean(shown.event.note)
        if !note.isEmpty {
            lines.append(EventDetailLine(symbol: "text.alignleft", text: note))
        }
        return lines
    }

    // MARK: - Spending

    private func linkedHeader(count: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("연결한 지출")
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
            Text(WonFormat.number(count) + "건")
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .contentTransition(.numericText(value: Double(count)))
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func expenseRow(_ record: TransactionRecord) -> some View {
        Button {
            showSheet(.transaction(.edit(id: record.id)))
        } label: {
            EventExpenseLine(
                record: record,
                category: store.category(record.categoryID),
                paymentMethod: store.paymentMethod(record.paymentMethodID),
                dateText: EventDetailText.day(of: record, today: store.today, calendar: store.calendar)
            )
        }
        .modifier(EventPlainListRow())
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button {
                unlink(record)
            } label: {
                Label("연결 풀기", systemImage: "minus.circle")
            }
            .tint(Theme.accentDeep)
        }
        .contextMenu {
            Button {
                showSheet(.transaction(.edit(id: record.id)))
            } label: {
                Label("내역 수정", systemImage: "pencil")
            }
            Button {
                unlink(record)
            } label: {
                Label("연결 풀기", systemImage: "minus.circle")
            }
        }
    }

    private func unlink(_ record: TransactionRecord) {
        Haptics.selection()
        store.link(record.id, to: nil)
    }

    /// 아직 연결한 지출이 없을 때: 무엇이 좋은지 짧게
    private func emptyNote(_ occurrence: EventOccurrence) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("이 일정에 쓴 돈")
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(emptyMessage(occurrence))
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func emptyMessage(_ occurrence: EventOccurrence) -> String {
        let promise = "지출을 연결하면 이 일정에 얼마를 썼는지 한눈에 볼 수 있어요"
        let count = unlinkedExpenseCount(during: occurrence)
        guard count > 0 else { return promise }
        let isOneDay = !EventExpander.isMultiDay(occurrence, calendar: store.calendar)
        let when = isOneDay ? "이날 쓴 지출이 " : "이 기간에 쓴 지출이 "
        return when + WonFormat.number(count) + "건 있어요. " + promise
    }

    /// 일정이 있던 날에 적었고 아직 어느 일정에도 연결하지 않은 지출 수
    private func unlinkedExpenseCount(during occurrence: EventOccurrence) -> Int {
        let calendar = store.calendar
        let first = EventExpander.firstDay(of: occurrence, calendar: calendar)
        let last = EventExpander.lastDay(of: occurrence, calendar: calendar)
        let from = first.date(calendar: calendar)
        let to = last.adding(days: 1, calendar: calendar).date(calendar: calendar)
        return store.data.transactions.reduce(0) { count, record in
            let counts = record.kind == .expense && record.eventLink == nil && record.amount > 0
                && record.date >= from && record.date < to
            return counts ? count + 1 : count
        }
    }

    // MARK: - Missing

    private var missingNotice: some View {
        EmptyStateView(
            symbol: "calendar.badge.exclamationmark",
            title: "일정을 찾을 수 없어요",
            message: "이미 삭제된 일정이에요",
            actionTitle: "닫기"
        ) {
            dismiss()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 창에 보여 줄 것 한 벌
private struct EventDetailSnapshot: Equatable {
    var event: CalendarEvent
    var occurrence: EventOccurrence
    var spending: EventSpending
}

// MARK: - Overview

/// 아이콘 하나와 글 한 줄 (장소, 반복, 알림, 메모)
private struct EventDetailLine: Identifiable {
    let symbol: String
    let text: String

    var id: String { symbol }
}

/// 색 막대 + 제목 + 시간, 그 아래 장소·반복·알림·메모
private struct EventDetailOverview: View {
    let occurrence: EventOccurrence
    let lines: [EventDetailLine]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            titleBlock
            if !lines.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(lines) { line in
                        infoLine(line)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(EventDetailText.title(occurrence))
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(5)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let time = EventDetailText.time(of: occurrence) {
                Text(time)
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .modifier(EventColorBar(color: occurrence.color))
    }

    private func infoLine(_ line: EventDetailLine) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: line.symbol)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.textTertiary)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(line.text)
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Spending summary

/// 비율 막대의 한 조각
private struct EventSpendingPart: Identifiable, Equatable {
    var id: String
    var name: String
    var color: PaletteColor
    var amount: Won
    /// 0...1
    var share: Double

    /// 큰 것 셋과 "그 외". 넷뿐이면 묶지 않고 다 보여 준다.
    static func parts(of spending: EventSpending, category: (UUID?) -> LedgerCategory?) -> [EventSpendingPart] {
        let slices = spending.slices
        let shownCount = slices.count <= 4 ? slices.count : 3
        var parts: [EventSpendingPart] = slices.prefix(shownCount).map { slice in
            let found = category(slice.categoryID)
            return EventSpendingPart(
                id: slice.id,
                name: LedgerCopy.categoryName(found),
                color: found?.color ?? .gray,
                amount: slice.amount,
                share: slice.share
            )
        }
        let rest = slices.dropFirst(shownCount)
        if !rest.isEmpty {
            let amount: Won = rest.reduce(0) { $0 + $1.amount }
            let share: Double = rest.reduce(0) { $0 + $1.share }
            parts.append(EventSpendingPart(id: "rest", name: "그 외", color: .gray, amount: amount, share: share))
        }
        return parts
    }
}

/// "이 일정에 쓴 돈" + 합계, 카테고리 비율 막대, 색깔별 이름과 금액
private struct EventSpendingSummary: View {
    let total: Won
    let parts: [EventSpendingPart]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("이 일정에 쓴 돈")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                TotalAmountLabel(total, kind: .expense, size: Theme.heroAmountSize, minimumScale: 0.5)
                    .layoutPriority(1)
            }
            .accessibilityElement(children: .combine)
            // 창이 올라오는 동안 다 차 버리지 않게 조금 늦게 시작한다
            GrowingIn(delay: 0.2) { grown in
                EventRatioBar(parts: parts, grown: grown)
            }
            .padding(.top, 10)
            legend
                .padding(.top, 10)
            InsetHairline()
                .padding(.top, 20)
        }
    }

    private var legend: some View {
        let layout = ShellFlowLayout(spacing: 16, lineSpacing: 6)
        return layout {
            ForEach(parts) { part in
                legendItem(part)
            }
        }
    }

    private func legendItem(_ part: EventSpendingPart) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(part.color.slice)
                .frame(width: 8, height: 8)
            Text(part.name)
                .foregroundStyle(Theme.textSecondary)
            // 하나뿐이면 위의 합계와 같은 금액이라 적지 않는다
            if parts.count > 1 {
                Text(WonFormat.number(part.amount))
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .contentTransition(.numericText(value: Double(part.amount)))
            }
        }
        .font(.footnote)
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(part.name + " " + WonFormat.full(part.amount) + ", " + WonFormat.percent(part.share))
    }
}

/// 카테고리마다 조각이 나뉜 막대. 조각은 끝이 둥글고 사이가 조금 떨어져 있다.
private struct EventRatioBar: View {
    let parts: [EventSpendingPart]
    /// 0에서 1로 차오른다
    let grown: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let gap: CGFloat = 3
    private static let height: CGFloat = 8
    /// 아주 적게 쓴 카테고리도 보이게 하는 가장 짧은 몫
    private static let smallestShare: Double = 0.025

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: EventRatioBar.gap) {
                ForEach(parts) { part in
                    Capsule()
                        .fill(part.color.slice)
                        .frame(width: width(of: part, in: proxy.size.width))
                }
            }
        }
        .frame(height: EventRatioBar.height)
        .animation(reduceMotion ? nil : Motion.settle, value: parts)
        .accessibilityHidden(true)
    }

    private func width(of part: EventSpendingPart, in fullWidth: CGFloat) -> CGFloat {
        let gaps = EventRatioBar.gap * CGFloat(max(parts.count - 1, 0))
        let room = max(0, fullWidth - gaps)
        let sum: Double = parts.reduce(0) { $0 + max(EventRatioBar.smallestShare, $1.share) }
        guard sum > 0 else { return 0 }
        let share = max(EventRatioBar.smallestShare, part.share) / sum
        return max(0, room * CGFloat(share * grown))
    }
}

// MARK: - Shared pieces

/// 지출 한 줄: 아이콘, 내용, "교통 · 내 카드 · 12월 22일", 금액. 할부로 산 것은 산 값 전체를 보여 준다.
/// 일정 창과 지출 고르기 창이 함께 쓴다.
struct EventExpenseLine: View {
    private let record: TransactionRecord
    private let category: LedgerCategory?
    private let paymentMethod: PaymentMethod?
    private let dateText: String
    private let note: String?

    /// - Parameters:
    ///   - dateText: 쓴 날 ("12월 22일")
    ///   - note: 맨 아래에 작게 덧붙일 말 ("제주 여행에 연결됨")
    init(
        record: TransactionRecord,
        category: LedgerCategory?,
        paymentMethod: PaymentMethod?,
        dateText: String,
        note: String? = nil
    ) {
        self.record = record
        self.category = category
        self.paymentMethod = paymentMethod
        self.dateText = dateText
        self.note = note
    }

    var body: some View {
        HStack(spacing: 12) {
            LedgerIcon(title: record.title, category: category)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(TransactionRow.subtitle(detail: detailText, badge: ""))
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let note {
                    noteLine(note)
                }
            }
            Spacer(minLength: 8)
            AmountText(record.amount, kind: .expense, showsSign: true, size: Theme.rowAmountSize, weight: .regular, keepsSize: true)
                .layoutPriority(1)
        }
        .padding(.vertical, 7)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenText)
    }

    /// 연결 표시는 `EventRow` 의 "지출 4건"과 같은 고리 모양을 쓴다
    private func noteLine(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: "link")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.textTertiary)
            Text(text)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var title: String {
        LedgerCopy.title(record.title, category: category, kind: .expense)
    }

    private var detailText: String {
        var pieces: [String] = []
        if let name = category?.name, !name.isEmpty, name != title {
            pieces.append(name)
        }
        if let paymentMethod {
            pieces.append(LedgerCopy.methodName(paymentMethod))
        }
        pieces.append(dateText)
        if record.isInstallment {
            pieces.append("할부 전체 금액")
        }
        return pieces.joined(separator: " · ")
    }

    private var spokenText: String {
        var pieces: [String] = [title, WonFormat.full(record.amount)]
        pieces.append(contentsOf: detailText.components(separatedBy: " · "))
        if let note {
            pieces.append(note)
        }
        return pieces.joined(separator: ", ")
    }
}

/// 글 왼쪽에 세우는 일정 색 막대
struct EventColorBar: ViewModifier {
    let color: PaletteColor

    func body(content: Content) -> some View {
        content
            .padding(.leading, 14)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(color.color)
                    .frame(width: 4)
                    .padding(.vertical, 1)
            }
    }
}

/// 상자와 구분선이 없는 목록 줄 (좌우 여백 20)
struct EventPlainListRow: ViewModifier {
    func body(content: Content) -> some View {
        content
            .listRowSeparator(.hidden)
            .listRowBackground(Theme.background)
            .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
    }
}

/// 화면 아래에 붙어 있는 자리 (`EditorSaveBar` 와 같은 모양에 내용만 다르다)
struct EventBottomBar<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .background {
                Theme.background
                    .ignoresSafeArea(edges: .bottom)
            }
            .background(alignment: .top) {
                // 내용이 버튼 뒤로 지나갈 때 뚝 잘리지 않게
                LinearGradient(
                    colors: [Theme.background.opacity(0), Theme.background],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 16)
                .offset(y: -16)
                .allowsHitTesting(false)
            }
    }
}

// MARK: - Text

/// 일정 창과 지출 고르기 창에 적는 말, 그리고 누른 회차 찾기
enum EventDetailText {
    /// 누른 회차. 반복하지 않으면 일정 그대로, 반복하면 그 날 시작하는 회차 (시각만 바뀌었어도 찾는다)
    static func occurrence(of event: CalendarEvent, start: Date, calendar: Calendar) -> EventOccurrence? {
        guard event.isRepeating else { return EventExpander.baseOccurrence(of: event, calendar: calendar) }
        let day = DayKey(date: start, calendar: calendar)
        return EventExpander.occurrences(events: [event], on: day, calendar: calendar)
            .first { EventExpander.firstDay(of: $0, calendar: calendar) == day }
    }

    static func clean(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func title(_ occurrence: EventOccurrence) -> String {
        let title = clean(occurrence.title)
        return title.isEmpty ? "제목 없는 일정" : title
    }

    /// "12월 22일 화요일", 여러 날이면 "12월 22일 (화) – 24일 (목)". 올해가 아니면 앞에 연도를 붙인다.
    static func date(of occurrence: EventOccurrence, today: DayKey, calendar: Calendar) -> String {
        let first = EventExpander.firstDay(of: occurrence, calendar: calendar)
        let last = EventExpander.lastDay(of: occurrence, calendar: calendar)
        let year = first.year == today.year ? "" : DateText.yearTitle(first.year) + " "
        guard last > first else {
            return year + DateText.dayTitle(first, calendar: calendar)
        }
        let end: String
        if last.monthKey == first.monthKey {
            end = DateText.dayShort(last, calendar: calendar)
        } else if last.year == first.year {
            end = longDay(last, calendar: calendar)
        } else {
            end = DateText.yearTitle(last.year) + " " + longDay(last, calendar: calendar)
        }
        return year + longDay(first, calendar: calendar) + " – " + end
    }

    /// "하루 종일", "오후 7:00 – 10:00", 여러 날에 걸치면 "22일 오후 2:00 – 24일 오전 11:00".
    /// 시각 없이 여러 날인 일정은 창 맨 위의 날짜("12월 23일 (수) – 24일 (목)")로 충분해서 nil 이다.
    /// 며칠 동안인지는 다시 적지 않는다 (사용자 요청 2026-12-29).
    static func time(of occurrence: EventOccurrence, calendar: Calendar = .app) -> String? {
        let first = EventExpander.firstDay(of: occurrence, calendar: calendar)
        let last = EventExpander.lastDay(of: occurrence, calendar: calendar)
        if occurrence.isAllDay {
            return last > first ? nil : "하루 종일"
        }
        guard last > first else {
            return DateText.timeRange(start: occurrence.start, end: occurrence.end, calendar: calendar)
        }
        // 0시에 끝나는 일정은 lastDay 가 전날이라, 끝나는 시각과 맞는 날을 따로 구한다
        let endDay = DayKey(date: occurrence.end, calendar: calendar)
        let from = "\(first.day)일 \(DateText.time(occurrence.start))"
        let to = "\(endDay.day)일 \(DateText.time(occurrence.end))"
        return from + " – " + to
    }

    /// "매주 반복 · 2027년 3월 1일까지"
    static func repeats(_ event: CalendarEvent, calendar: Calendar) -> String? {
        guard event.isRepeating else { return nil }
        let rule = event.repeatRule.displayName + " 반복"
        guard let end = event.repeatEnd else { return rule }
        return rule + " · " + DateText.fullDate(DayKey(date: end, calendar: calendar)) + "까지"
    }

    /// "10분 전 알림". 설정에서 일정 알림을 껐으면 오지 않는다고 적는다.
    static func alert(_ event: CalendarEvent, arrives: Bool) -> String? {
        guard event.alert != .none else { return nil }
        let startsNow = event.alert == .atTime && !event.isAllDay
        let text = startsNow ? "시작할 때 알림" : event.alert.displayName(isAllDay: event.isAllDay) + " 알림"
        return arrives ? text : text + " · 설정에서 꺼 두어서 오지 않아요"
    }

    /// 지출을 쓴 날: "12월 22일" (올해가 아니면 "2025년 12월 22일")
    static func day(of record: TransactionRecord, today: DayKey, calendar: Calendar) -> String {
        let day = DayKey(date: record.date, calendar: calendar)
        return day.year == today.year ? DateText.monthDayLong(day) : DateText.fullDate(day)
    }

    /// "12월 22일 (화)"
    private static func longDay(_ day: DayKey, calendar: Calendar) -> String {
        DateText.monthDayLong(day) + " (" + DateText.weekdaySymbol(day.weekday(calendar: calendar)) + ")"
    }
}
