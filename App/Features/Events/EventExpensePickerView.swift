import SwiftUI

// MARK: - EventExpensePickerView

/// 일정에 쓴 지출을 여러 건 고르는 창 (`AppSheet.linkExpenses`, 사용자가 준 시안 v4.3, 2026-12-29).
///
/// - 위에는 일정이 있던 날(앞뒤 하루까지)의 지출, 그 아래에 다른 날의 지출을 최신순으로 보여 준다 (`EventExpenseGroups`).
///   그보다 먼 지출은 이름·카테고리·카드·금액으로 찾는다.
/// - 이미 연결한 지출은 체크된 채로 열린다. 체크를 빼면 연결만 풀리고 지출은 남는다.
/// - 아래에 고른 건수와 합계가 바로 바뀐다. "반영하기"를 눌러야 저장되고, 그 전에 닫으면 원래 연결 그대로다.
struct EventExpensePickerView: View {
    private let eventID: UUID
    private let start: Date

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var groups = EventExpenseGroups.empty
    /// 찾기 칸에 적은 말에 맞는 지출
    @State private var found: [TransactionRecord] = []
    @State private var query = ""
    /// 지금 저장되어 있는 연결
    @State private var baseline: Set<UUID> = []
    @State private var selected: Set<UUID> = []
    /// 먼 날의 지출이라도 목록에 남겨 둘 것 (이미 연결했거나, 찾아서 고른 것)
    @State private var keptInList: Set<UUID> = []
    @State private var isLoaded = false
    @State private var isClosing = false

    /// - Parameter start: 반복 일정에서 고른 회차의 시작 시각
    init(eventID: UUID, start: Date) {
        self.eventID = eventID
        self.start = start
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if isLoaded {
                        content
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.immediately)
            .background(Theme.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) {
                applyBar
            }
            .navigationTitle("지출 연결")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: $query,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "이름, 카드, 금액으로 찾기"
            )
            .editorDiscardGuard(isDirty: isDirty) {
                dismiss()
            }
        }
        .toastOverlay(bottomPadding: 84, isHidden: isClosing)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .onChange(of: store.version, initial: true) { _, _ in
            reload()
        }
        .onChange(of: query) { _, _ in
            updateFound()
        }
    }

    // MARK: - Data

    private var occurrence: EventOccurrence? {
        guard let event = store.event(eventID) else { return nil }
        return EventDetailText.occurrence(of: event, start: start, calendar: store.calendar)
    }

    private var isDirty: Bool {
        !isClosing && selected != baseline
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 저장된 내용으로 목록을 만든다. 창이 떠 있는 동안 내역이 바뀌어도 고르던 것은 그대로 둔다.
    private func reload() {
        guard !isClosing else { return }
        guard let occurrence else {
            isClosing = true
            dismiss()
            return
        }
        let records = EventLinks.candidates(in: store.data.transactions)
        let linked = Set(store.spending(for: occurrence).records.map { $0.id })
        let existing = Set(records.map { $0.id }).union(linked)
        let added = selected.subtracting(baseline)
        let removed = baseline.subtracting(selected)
        baseline = linked
        selected = linked.union(added).subtracting(removed).intersection(existing)
        keptInList.formUnion(linked)
        makeGroups(records, for: occurrence)
        updateFound()
        isLoaded = true
    }

    private func makeGroups(_ records: [TransactionRecord], for occurrence: EventOccurrence) {
        groups = EventExpenseGroups.make(
            records: records,
            firstDay: EventExpander.firstDay(of: occurrence, calendar: store.calendar),
            lastDay: EventExpander.lastDay(of: occurrence, calendar: store.calendar),
            today: store.today,
            keeping: keptInList,
            calendar: store.calendar
        )
    }

    private func updateFound() {
        let words = trimmedQuery
        guard !words.isEmpty else {
            found = []
            return
        }
        let matching = groups.all.filter { record in
            SearchEngine.matches(searchText(of: record), query: words)
        }
        found = Array(matching.prefix(SearchEngine.defaultLimit))
    }

    /// 찾을 때 견주어 볼 글. 금액은 "27600"으로 적어도 "27,600원"으로 적어도 찾게 둘 다 넣는다.
    private func searchText(of record: TransactionRecord) -> String {
        let category = store.category(record.categoryID)?.name ?? ""
        let method = store.paymentMethod(record.paymentMethodID)?.name ?? ""
        let fields: [String] = [
            record.title, record.note, category, method,
            String(record.amount), WonFormat.full(record.amount),
        ]
        return fields.joined(separator: " ")
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if trimmedQuery.isEmpty {
            browseList
        } else if found.isEmpty {
            EmptyStateView(symbol: "text.magnifyingglass", title: "찾는 지출이 없어요", isCompact: true)
                .frame(maxWidth: .infinity)
                .padding(.top, 24)
        } else {
            ForEach(found) { record in
                row(record)
            }
        }
    }

    @ViewBuilder
    private var browseList: some View {
        if let occurrence {
            eventLine(occurrence)
        }
        if groups.all.isEmpty {
            EmptyStateView(
                symbol: "creditcard",
                title: "아직 연결할 지출이 없어요",
                message: "지출을 적어 두면 여기에서 골라 연결할 수 있어요"
            )
            .frame(maxWidth: .infinity)
            .padding(.top, 24)
        } else {
            periodList
            otherList
        }
    }

    /// 어느 일정에 연결하는지
    private func eventLine(_ occurrence: EventOccurrence) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(EventDetailText.title(occurrence))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
            Text(EventDetailText.date(of: occurrence, today: store.today, calendar: store.calendar))
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
        }
        .fixedSize(horizontal: false, vertical: true)
        .modifier(EventColorBar(color: occurrence.color))
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var periodList: some View {
        periodHeader
            .padding(.top, 16)
        if groups.period.isEmpty {
            Text("이 무렵에 적은 지출이 없어요")
                .font(.footnote)
                .foregroundStyle(Theme.textTertiary)
                .padding(.vertical, 6)
        }
        ForEach(groups.period) { record in
            row(record)
        }
    }

    @ViewBuilder
    private var otherList: some View {
        if !groups.others.isEmpty {
            sectionTitle("다른 날")
                .frame(minHeight: 44)
                .padding(.top, 12)
            ForEach(groups.others) { record in
                row(record)
            }
        }
        if groups.hidesSome {
            Text("여기에 없는 지출은 위에서 이름이나 금액으로 찾을 수 있어요")
                .font(.footnote)
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.textSecondary)
            .accessibilityAddTraits(.isHeader)
    }

    private var periodHeader: some View {
        // 다른 일정에 연결한 지출은 "모두 고르기"로 옮겨 가지 않게 뺀다. 하나씩 누르면 옮길 수 있다
        let pickable = groups.period.filter { $0.eventLink == nil || baseline.contains($0.id) }
        let isAllOn = pickable.allSatisfy { selected.contains($0.id) }
        return HStack(spacing: 8) {
            sectionTitle("일정 기간에 쓴 돈")
            Spacer(minLength: 8)
            if pickable.count > 1 {
                Button {
                    togglePeriod(pickable, turnsOff: isAllOn)
                } label: {
                    Text(isAllOn ? "모두 빼기" : "모두 고르기")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 28)
                        .background(Theme.elevated, in: Capsule())
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SoftPressButtonStyle())
                .accessibilityHint("일정 기간의 지출")
            }
        }
        .frame(minHeight: 44)
    }

    private func row(_ record: TransactionRecord) -> some View {
        let isOn = selected.contains(record.id)
        return Button {
            toggle(record)
        } label: {
            HStack(spacing: 12) {
                EventCheckCircle(isOn: isOn)
                EventExpenseLine(
                    record: record,
                    category: store.category(record.categoryID),
                    paymentMethod: store.paymentMethod(record.paymentMethodID),
                    dateText: EventDetailText.day(of: record, today: store.today, calendar: store.calendar),
                    note: note(for: record, isOn: isOn)
                )
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressButtonStyle())
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }

    /// 다른 일정에 연결해 둔 지출이면 "제주 여행에 연결됨", 여기로 고르면 "제주 여행에서 옮겨 와요"
    private func note(for record: TransactionRecord, isOn: Bool) -> String? {
        guard !baseline.contains(record.id),
              let link = record.eventLink,
              let event = store.event(link.eventID) else { return nil }
        let title = EventDetailText.clean(event.title)
        var name = title.isEmpty ? "제목 없는 일정" : title
        if let day = link.day {
            // 반복 일정은 어느 날의 회차인지까지 적어야 구별된다
            name += " (" + DateText.monthDayLong(day) + ")"
        }
        return name + (isOn ? "에서 옮겨 와요" : "에 연결됨")
    }

    // MARK: - Choosing

    private func toggle(_ record: TransactionRecord) {
        Haptics.selection()
        if selected.contains(record.id) {
            selected.remove(record.id)
        } else {
            selected.insert(record.id)
            keepInList(record.id)
        }
    }

    private func togglePeriod(_ records: [TransactionRecord], turnsOff: Bool) {
        Haptics.selection()
        let ids = records.map { $0.id }
        if turnsOff {
            selected.subtract(ids)
        } else {
            selected.formUnion(ids)
        }
    }

    /// 찾아서 고른 먼 날의 지출은, 찾기를 지운 뒤에도 "다른 날"에서 다시 뺄 수 있게 남겨 둔다
    private func keepInList(_ id: UUID) {
        guard !groups.shows(id), let occurrence else { return }
        keptInList.insert(id)
        makeGroups(groups.all, for: occurrence)
    }

    // MARK: - Apply

    private var applyBar: some View {
        EventBottomBar {
            HStack(spacing: 14) {
                summary
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    apply()
                } label: {
                    Text("반영하기")
                }
                .buttonStyle(FilledActionButtonStyle())
                .frame(width: 136)
                .disabled(selected == baseline)
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }

    /// "4건 · 161,000원". 고를 때마다 숫자가 굴러가며 바뀐다
    private var summary: some View {
        let chosen = groups.all.filter { selected.contains($0.id) }
        let total: Won = chosen.reduce(0) { $0 + $1.amount }
        return ZStack(alignment: .leading) {
            if chosen.isEmpty {
                Text(baseline.isEmpty ? "연결할 지출을 골라 주세요" : "연결을 모두 풀어요")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                    .transition(.opacity)
            } else {
                Text(WonFormat.number(chosen.count) + "건 · " + WonFormat.full(total))
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .contentTransition(.numericText(value: Double(total)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityLabel("고른 지출 " + WonFormat.number(chosen.count) + "건, " + WonFormat.full(total))
                    .transition(.opacity)
            }
        }
        .animation(Motion.settle, value: total)
    }

    private func apply() {
        guard !isClosing, selected != baseline, let occurrence else { return }
        // 저장 안내는 이 창이 내려간 뒤 일정 창에 뜬다
        isClosing = true
        Haptics.success()
        store.setLinkedTransactions(selected, for: occurrence)
        dismiss()
    }
}

// MARK: - Groups

/// 고르기 창에 보여 줄 지출을 일정 기간과 다른 날로 나눈 것 (모두 최신순)
struct EventExpenseGroups: Equatable {
    /// 연결할 수 있는 지출 전부. 찾을 때와 합계를 낼 때 쓴다
    var all: [TransactionRecord]
    /// 일정 첫날의 전날부터 마지막 날의 다음 날까지
    var period: [TransactionRecord]
    /// 그 밖의 가까운 날
    var others: [TransactionRecord]

    /// "다른 날"에 보여 줄 앞뒤 날 수
    static let nearDays = 90
    static let empty = EventExpenseGroups(all: [], period: [], others: [])

    /// 너무 멀어서 목록에 넣지 않은 지출이 있는지
    var hidesSome: Bool { all.count > period.count + others.count }

    func shows(_ id: UUID) -> Bool {
        period.contains { $0.id == id } || others.contains { $0.id == id }
    }

    /// - Parameters:
    ///   - records: 최신순으로 늘어놓은 지출
    ///   - today: 아직 오지 않은 일정이면 오늘부터 거꾸로 센다. 표나 숙소는 몇 달 전에 사기 때문이다
    ///   - keeping: 멀어도 넣을 지출
    static func make(
        records: [TransactionRecord],
        firstDay: DayKey,
        lastDay: DayKey,
        today: DayKey,
        keeping: Set<UUID>,
        calendar: Calendar = .app
    ) -> EventExpenseGroups {
        let periodStart = firstDay.adding(days: -1, calendar: calendar).date(calendar: calendar)
        let periodEnd = lastDay.adding(days: 2, calendar: calendar).date(calendar: calendar)
        let nearStart = min(firstDay, today).adding(days: -nearDays, calendar: calendar).date(calendar: calendar)
        let nearEnd = lastDay.adding(days: nearDays + 1, calendar: calendar).date(calendar: calendar)

        var period: [TransactionRecord] = []
        var others: [TransactionRecord] = []
        for record in records {
            if record.date >= periodStart && record.date < periodEnd {
                period.append(record)
            } else if keeping.contains(record.id) || (record.date >= nearStart && record.date < nearEnd) {
                others.append(record)
            }
        }
        return EventExpenseGroups(all: records, period: period, others: others)
    }
}

// MARK: - Check circle

/// 고르기 줄 앞의 동그라미. 고르면 노랗게 차며 톡 튄다.
private struct EventCheckCircle: View {
    let isOn: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(Theme.textTertiary, lineWidth: 1.5)
                .opacity(isOn ? 0 : 0.7)
            Circle()
                .fill(Theme.accent)
                .scaleEffect(isOn || reduceMotion ? 1 : 0.4)
                .opacity(isOn ? 1 : 0)
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(Theme.textOnAccent)
                .scaleEffect(isOn || reduceMotion ? 1 : 0.4)
                .opacity(isOn ? 1 : 0)
        }
        .frame(width: 24, height: 24)
        .animation(Motion.bounce, value: isOn)
        .pops(on: isOn, scale: 1.15)
        .accessibilityHidden(true)
    }
}
