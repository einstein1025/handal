import SwiftUI

/// 지출 한 건을 어느 일정에 쓴 돈인지 고르는 창 (`AppSheet.linkEvent`).
///
/// - 맨 위에 그 지출을 쓴 날의 일정, 그 아래에 앞뒤 일정을 가까운 날부터 보여 준다 (`ExpenseEventChoices`).
/// - 누르면 바로 잇고 닫힌다. 이미 이어 둔 일정은 맨 위에 체크로 보이고 "연결 풀기"로 푼다.
/// - 연결만 바뀔 뿐 금액과 날짜는 그대로라 가계부의 합계는 달라지지 않는다.
/// - 마땅한 일정이 없으면 그 자리에서 새 일정을 만들 수 있다. 창이 떠 있는 동안 지출이 지워지면 닫힌다.
struct ExpenseEventPickerView: View {
    private let transactionID: UUID

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var nestedSheet: AppSheet?
    /// 고른 뒤 창이 내려가는 동안 보여 줄 목록. 방금 고른 줄이 위로 옮겨 가며 목록이 섞이지 않게 붙잡아 둔다
    @State private var closingChoices: ExpenseEventChoices?
    /// 방금 고른 회차 (`closingChoices` 가 있을 때만 쓴다. 연결을 풀었으면 nil)
    @State private var pickedID: String?

    /// 이보다 많을 때만 찾기 칸을 보여 준다
    private let searchThreshold = 8

    /// - Parameter transactionID: 일정에 이을 지출
    init(transactionID: UUID) {
        self.transactionID = transactionID
    }

    var body: some View {
        let record = store.transaction(transactionID)
        VStack(spacing: 0) {
            header(record)
            if let record {
                content(record, choices: closingChoices ?? currentChoices(for: record))
            } else {
                Spacer(minLength: 0)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .toastOverlay(isHidden: closingChoices != nil)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .sheet(item: $nestedSheet) { sheet in
            AppSheetView(sheet: sheet)
                .environment(store)
                .environment(router)
        }
        .onChange(of: isLinkable(record), initial: true) { _, canLink in
            if !canLink {
                dismiss()
            }
        }
    }

    /// 지워졌거나 수입으로 바뀌었으면 이을 수 없다
    private func isLinkable(_ record: TransactionRecord?) -> Bool {
        guard let record else { return false }
        return record.kind == .expense
    }

    private func currentChoices(for record: TransactionRecord) -> ExpenseEventChoices {
        ExpenseEventChoices.make(
            events: store.data.events,
            day: DayKey(date: record.date, calendar: store.calendar),
            linked: store.linkedOccurrence(for: transactionID),
            calendar: store.calendar
        )
    }

    // MARK: - Header

    private func header(_ record: TransactionRecord?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("어느 일정에 쓴 돈인가요?")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                GlyphCircleButton("xmark", label: "닫기", diameter: 32) {
                    dismiss()
                }
            }
            if let record {
                Text(summary(of: record))
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                    .padding(.trailing, 8)
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 14)
        .padding(.top, 18)
        .padding(.bottom, 8)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// "12월 23일 · 강릉행 KTX 27,600원"
    private func summary(of record: TransactionRecord) -> String {
        let day = DayKey(date: record.date, calendar: store.calendar)
        let title = LedgerCopy.title(record.title, category: store.category(record.categoryID), kind: record.kind)
        return DateText.monthDayLong(day) + " · " + title + " " + WonFormat.full(record.amount)
    }

    // MARK: - Content

    @ViewBuilder
    private func content(_ record: TransactionRecord, choices: ExpenseEventChoices) -> some View {
        if choices.count > searchThreshold {
            searchField
        }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if choices.isEmpty {
                    emptyState(record)
                } else {
                    results(choices)
                    addEventButton(record)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @ViewBuilder
    private func results(_ choices: ExpenseEventChoices) -> some View {
        if trimmedQuery.isEmpty || choices.count <= searchThreshold {
            if let linked = choices.linked {
                linkedHeader(choices)
                row(linked, choices: choices, hidesDate: false)
            }
            section("그날 일정", items: choices.sameDay, choices: choices, hidesDate: true)
            section("가까운 일정", items: choices.nearby, choices: choices, hidesDate: false)
        } else {
            let found = choices.matching(trimmedQuery)
            if found.isEmpty {
                EmptyStateView(symbol: "text.magnifyingglass", title: "찾는 일정이 없어요", isCompact: true)
            } else {
                section("찾은 일정", items: found, choices: choices, hidesDate: false)
            }
        }
    }

    @ViewBuilder
    private func section(
        _ title: String,
        items: [EventOccurrence],
        choices: ExpenseEventChoices,
        hidesDate: Bool
    ) -> some View {
        if !items.isEmpty {
            sectionTitle(title)
                .padding(.top, 16)
                .padding(.bottom, 2)
            ForEach(items) { occurrence in
                row(occurrence, choices: choices, hidesDate: hidesDate)
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
    }

    /// "연결한 일정" + 오른쪽 "연결 풀기"
    private func linkedHeader(_ choices: ExpenseEventChoices) -> some View {
        HStack(spacing: 8) {
            sectionTitle("연결한 일정")
            Spacer(minLength: 8)
            Button {
                unlink(choices)
            } label: {
                Text("연결 풀기")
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
        }
        .padding(.top, 4)
    }

    private func row(_ occurrence: EventOccurrence, choices: ExpenseEventChoices, hidesDate: Bool) -> some View {
        let isChecked = checkedID(choices) == occurrence.id
        return Button {
            pick(occurrence, from: choices)
        } label: {
            ExpenseEventRow(
                occurrence: occurrence,
                hidesDate: hidesDate,
                isChecked: isChecked,
                today: store.today,
                calendar: store.calendar
            )
        }
        .buttonStyle(RowPressButtonStyle())
        .accessibilityAddTraits(isChecked ? [.isSelected] : [])
    }

    private func checkedID(_ choices: ExpenseEventChoices) -> String? {
        closingChoices == nil ? choices.linked?.id : pickedID
    }

    // MARK: - Search

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .accessibilityHidden(true)
            TextField("일정 이름으로 찾기", text: $query)
                .font(.subheadline)
                .foregroundStyle(Theme.textPrimary)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textTertiary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SoftPressButtonStyle())
                .accessibilityLabel("지우기")
            }
        }
        .padding(.leading, 12)
        .frame(minHeight: 44)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
        .padding(.horizontal, 20)
        .padding(.bottom, 4)
    }

    // MARK: - New event

    private func emptyState(_ record: TransactionRecord) -> some View {
        EmptyStateView(
            symbol: "calendar",
            title: "이 무렵에는 일정이 없어요",
            message: "일정을 만들면 여기에서 바로 이을 수 있어요",
            isCompact: true,
            actionTitle: "일정 추가"
        ) {
            addEvent(on: record.date)
        }
    }

    private func addEventButton(_ record: TransactionRecord) -> some View {
        Button {
            addEvent(on: record.date)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus")
                    .font(.subheadline.weight(.semibold))
                    .accessibilityHidden(true)
                Text("일정 추가")
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.accentText)
            .lineLimit(1)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressButtonStyle())
        .padding(.top, 10)
    }

    private func addEvent(on date: Date) {
        nestedSheet = .event(.create(date: date))
    }

    // MARK: - Linking

    private func pick(_ occurrence: EventOccurrence, from choices: ExpenseEventChoices) {
        guard closingChoices == nil else { return }
        let isNew = choices.linked?.id != occurrence.id
        hold(choices, picked: occurrence.id)
        if isNew {
            store.link(transactionID, to: occurrence)
            Haptics.success()
        }
        dismiss()
    }

    private func unlink(_ choices: ExpenseEventChoices) {
        guard closingChoices == nil else { return }
        hold(choices, picked: nil)
        store.link(transactionID, to: nil)
        Haptics.selection()
        dismiss()
    }

    private func hold(_ choices: ExpenseEventChoices, picked: String?) {
        withAnimation(Motion.bounce) {
            closingChoices = choices
            pickedID = picked
        }
    }
}

// MARK: - Row

/// 일정 한 줄: 일정 색 막대, 제목, 날짜·시간·장소, 이어 두었으면 오른쪽에 체크
private struct ExpenseEventRow: View {
    let occurrence: EventOccurrence
    /// "그날 일정" 묶음에서는 날짜가 뻔하므로 시간만 적는다
    let hidesDate: Bool
    let isChecked: Bool
    let today: DayKey
    let calendar: Calendar

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(detail)
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 14)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(occurrence.color.color)
                    .frame(width: 4)
            }
            Spacer(minLength: 8)
            if isChecked {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.accentText)
                    .transition(checkTransition)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title + ", " + detail)
    }

    private var checkTransition: AnyTransition {
        reduceMotion ? AnyTransition.opacity : AnyTransition.scale.combined(with: .opacity)
    }

    private var title: String {
        let trimmed = occurrence.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "제목 없는 일정" : trimmed
    }

    /// "12월 22일 화요일 · 오후 2:00 – 3:00 · 강릉역", 여러 날이면 "12월 22일 (화) – 24일 (목) · 강릉"
    private var detail: String {
        let first = EventExpander.firstDay(of: occurrence, calendar: calendar)
        let last = EventExpander.lastDay(of: occurrence, calendar: calendar)
        var pieces: [String] = []
        if first != last {
            pieces.append(EventDetailText.date(of: occurrence, today: today, calendar: calendar))
        } else {
            if !hidesDate {
                pieces.append(DateText.dayTitle(first, calendar: calendar))
            }
            if !occurrence.isAllDay {
                pieces.append(DateText.timeRange(start: occurrence.start, end: occurrence.end, calendar: calendar))
            } else if hidesDate {
                pieces.append("하루 종일")
            }
        }
        let place = occurrence.location.trimmingCharacters(in: .whitespacesAndNewlines)
        if !place.isEmpty {
            pieces.append(place)
        }
        return pieces.joined(separator: " · ")
    }
}

// MARK: - Choices

/// 지출 한 건에 이을 만한 일정을 추린 것
struct ExpenseEventChoices {
    /// 지금 이어 둔 회차 (아래 두 목록에는 넣지 않는다)
    let linked: EventOccurrence?
    /// 지출한 날에 걸쳐 있는 일정
    let sameDay: [EventOccurrence]
    /// 그 앞뒤의 일정 (가까운 날 먼저)
    let nearby: [EventOccurrence]

    /// 지출한 날 앞뒤로 살펴볼 날 수
    static let nearDays = 31
    /// 반복하지 않는 일정은 이만큼 뒤까지 본다. 비행기표나 숙소는 여행 몇 달 전에 사기 때문이다
    static let aheadDays = 180
    /// 매일·매주 반복하는 일정이 목록을 채우지 않게, 반복 일정은 가까운 몇 번만 보여 준다
    static let repeatLimit = 2

    var all: [EventOccurrence] {
        [linked].compactMap { $0 } + sameDay + nearby
    }

    var count: Int { all.count }
    var isEmpty: Bool { linked == nil && sameDay.isEmpty && nearby.isEmpty }

    /// 제목이나 장소에 찾는 말이 들어 있는 일정 (초성으로도 찾는다)
    func matching(_ query: String) -> [EventOccurrence] {
        all.filter { SearchEngine.matches($0.title + " " + $0.location, query: query) }
    }

    /// - Parameters:
    ///   - day: 지출한 날
    ///   - linked: 지금 이어 둔 회차. 기간을 벗어나도 늘 보여 준다
    static func make(
        events: [CalendarEvent],
        day: DayKey,
        linked: EventOccurrence?,
        calendar: Calendar = .app
    ) -> ExpenseEventChoices {
        let from = day.adding(days: -nearDays, calendar: calendar).date(calendar: calendar)
        let nearEnd = day.adding(days: nearDays + 1, calendar: calendar).date(calendar: calendar)
        let farEnd = day.adding(days: aheadDays + 1, calendar: calendar).date(calendar: calendar)

        var sameDay: [EventOccurrence] = []
        var nearby: [RankedOccurrence] = []
        for event in events {
            let to = event.isRepeating ? nearEnd : farEnd
            var others: [RankedOccurrence] = []
            for occurrence in EventExpander.occurrences(of: event, from: from, to: to, calendar: calendar)
            where occurrence.id != linked?.id {
                let gap = daysAway(from: day, to: occurrence, calendar: calendar)
                if gap == 0 {
                    sameDay.append(occurrence)
                } else {
                    others.append(RankedOccurrence(occurrence: occurrence, distance: gap))
                }
            }
            if event.isRepeating {
                others = Array(others.sorted(by: RankedOccurrence.isNearer).prefix(repeatLimit))
            }
            nearby.append(contentsOf: others)
        }
        return ExpenseEventChoices(
            linked: linked,
            sameDay: sameDay.sorted { EventExpander.isInDayOrder($0, $1, calendar: calendar) },
            nearby: nearby.sorted(by: RankedOccurrence.isNearer).map { $0.occurrence }
        )
    }

    /// 지출한 날에서 그 일정까지 며칠 떨어졌는지. 걸쳐 있으면 0
    private static func daysAway(from day: DayKey, to occurrence: EventOccurrence, calendar: Calendar) -> Int {
        let first = EventExpander.firstDay(of: occurrence, calendar: calendar)
        let last = EventExpander.lastDay(of: occurrence, calendar: calendar)
        if day < first { return day.days(to: first, calendar: calendar) }
        if day > last { return last.days(to: day, calendar: calendar) }
        return 0
    }

    private struct RankedOccurrence {
        let occurrence: EventOccurrence
        let distance: Int

        /// 가까운 날 먼저, 같으면 먼저 시작한 것부터
        static func isNearer(_ lhs: RankedOccurrence, _ rhs: RankedOccurrence) -> Bool {
            if lhs.distance != rhs.distance { return lhs.distance < rhs.distance }
            if lhs.occurrence.start != rhs.occurrence.start { return lhs.occurrence.start < rhs.occurrence.start }
            return lhs.occurrence.id < rhs.occurrence.id
        }
    }
}

#Preview {
    ExpenseEventPickerView(transactionID: AppStore.preview.data.transactions.first?.id ?? UUID())
        .environment(AppStore.preview)
        .environment(AppRouter())
}
