import SwiftUI

/// 한 번에 더 보여 주는 결과 수
private let shellSearchPageSize = 40
/// 일정 줄 구분선 시작 위치 (날짜 배지 36 + 간격 12)
private let shellSearchEventInset: CGFloat = 48
/// 추천 검색어 칩에 보여 줄 최대 글자 수
private let shellSearchChipLimit = 12

/// 내역·일정 검색 시트 (`AppSheet.search`).
///
/// - 열리면 검색창에 바로 커서가 간다. 입력이 잠깐 멈추면 찾는다.
/// - 검색어가 없을 때는 이번 달 많이 쓴 카테고리·카드·다가오는 일정으로 추천 검색어를 보여 준다.
/// - 결과는 내역 / 일정으로 나뉘고 달별로 묶인다. 내역을 누르면 편집 시트가, 일정을 누르면 일정 창이 그 자리에서 뜬다.
/// - 편집·삭제로 데이터가 바뀌면 결과를 다시 찾는다.
struct SearchView: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var results = SearchResults.empty()
    @State private var isSearchActive = false
    @State private var nestedSheet: AppSheet?
    @State private var visibleTransactionCount = shellSearchPageSize
    @State private var visibleEventCount = shellSearchPageSize

    init() {}

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.cardSpacing) {
                    content
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.immediately)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("검색")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("닫기") {
                        dismiss()
                    }
                }
            }
            .searchable(
                text: $query,
                isPresented: $isSearchActive,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "내역이나 일정을 검색해요"
            )
        }
        .task(id: query) {
            await runSearch(for: query)
        }
        .task {
            await activateSearchField()
        }
        .onChange(of: store.version) { _, _ in
            refreshResults()
        }
        .sheet(item: $nestedSheet) { sheet in
            AppSheetView(sheet: sheet)
                .environment(store)
                .environment(router)
        }
        .toastOverlay()
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Content

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @ViewBuilder
    private var content: some View {
        if trimmedQuery.isEmpty {
            initialContent
        } else if results.query.isEmpty {
            // 첫 검색 결과를 기다리는 아주 짧은 동안
            EmptyView()
        } else if results.isEmpty {
            noResultsCard
        } else {
            if !results.transactions.isEmpty {
                transactionsCard
            }
            if !results.events.isEmpty {
                eventsCard
            }
        }
    }

    // MARK: - Initial (검색어 없음)

    @ViewBuilder
    private var initialContent: some View {
        // 기록이 하나도 없으면 눌러 볼 보기가 있어도 찾을 것이 없다
        let items = store.hasAnyRecords ? suggestions : []
        if items.isEmpty {
            Card {
                EmptyStateView(
                    symbol: "magnifyingglass",
                    title: store.hasAnyRecords ? "무엇을 찾아 드릴까요?" : "아직 찾을 기록이 없어요",
                    message: store.hasAnyRecords ? Self.searchHint : "지출·수입이나 일정을 기록하면 여기에서 찾을 수 있어요",
                    isCompact: true
                )
                .frame(maxWidth: .infinity)
            }
        } else {
            // 키보드 위에 다 보이게: 눌러 볼 보기와 한 줄 설명만 둔다
            VStack(alignment: .leading, spacing: 10) {
                Card(spacing: 8) {
                    CardHeader(title: "이렇게 찾아보세요")
                    suggestionChips(items)
                }
                Text(Self.searchHint)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Theme.cardPadding)
            }
        }
    }

    private static let searchHint = "금액, 메모, 장소로도 찾을 수 있어요. 스타벅스는 ㅅㅌㅂㅅ처럼 초성만 적어도 돼요."

    private func suggestionChips(_ items: [ShellSearchSuggestion]) -> some View {
        let layout = ShellFlowLayout(spacing: 8, lineSpacing: 4)
        return layout {
            ForEach(items) { item in
                ChipButton(item.displayTitle, systemImage: item.systemImage) {
                    query = item.query
                }
                .accessibilityLabel(item.query + " 검색")
            }
        }
    }

    /// 이번 달 많이 쓴 카테고리 3개 + 카드 2개 + 다가오는 일정 1개 (겹치는 이름은 한 번만)
    private var suggestions: [ShellSearchSuggestion] {
        var items: [ShellSearchSuggestion] = []
        var seen = Set<String>()

        func addSuggestion(_ rawTitle: String, systemImage: String) {
            let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, !seen.contains(title) else { return }
            seen.insert(title)
            items.append(ShellSearchSuggestion(query: title, systemImage: systemImage))
        }

        let ledger = store.ledger(for: store.currentMonth)
        for total in ledger.expenseByCategory.prefix(3) {
            if let category = store.category(total.categoryID) {
                addSuggestion(category.name, systemImage: LineIconArt.outline(of: category.symbol))
            }
        }
        for card in store.activeCards.prefix(2) {
            addSuggestion(card.name, systemImage: "creditcard")
        }
        if let next = store.upcomingOccurrences(limit: 1).first {
            addSuggestion(next.title, systemImage: "calendar")
        }
        return items
    }

    // MARK: - No results

    private var noResultsCard: some View {
        Card {
            EmptyStateView(
                symbol: "text.magnifyingglass",
                title: "‘" + shortened(results.query, limit: 15) + "’ 검색 결과가 없어요",
                message: "다른 단어나 초성, 금액으로 찾아보세요",
                isCompact: true
            )
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Transactions

    private var transactionsCard: some View {
        let all = results.transactions
        let visible = Array(all.prefix(visibleTransactionCount))
        let sections = monthSections(of: visible) { $0.date }
        return Card(spacing: 12) {
            CardHeader(title: "내역", trailingText: countText(all.count))
            if all.count >= 2 {
                totalsGrid(ShellSearchTotals(records: all))
            }
            ForEach(sections) { section in
                transactionSection(section)
            }
            if all.count > visible.count {
                moreButton(remaining: all.count - visible.count) {
                    visibleTransactionCount += shellSearchPageSize
                }
            }
        }
    }

    /// 찾은 내역의 지출·수입 합계 ("스타벅스"로 찾으면 그동안 쓴 돈). 할부는 구매 금액 전체.
    private func totalsGrid(_ totals: ShellSearchTotals) -> some View {
        Grid(horizontalSpacing: 16, verticalSpacing: 10) {
            GridRow {
                if totals.expenseCount > 0 {
                    KeyFigureTile(
                        title: "지출 합계",
                        value: WonFormat.full(totals.expenseTotal),
                        caption: totalsCaption(count: totals.expenseCount)
                    )
                }
                if totals.incomeCount > 0 {
                    KeyFigureTile(
                        title: "수입 합계",
                        value: "+" + WonFormat.full(totals.incomeTotal),
                        caption: totalsCaption(count: totals.incomeCount),
                        valueColor: Theme.income
                    )
                }
            }
        }
    }

    /// "8건", 검색 결과가 최대치에 닿았으면 "최근 8건 기준"
    private func totalsCaption(count: Int) -> String {
        let countText = String(count) + "건"
        return results.transactions.count >= SearchEngine.defaultLimit ? "최근 " + countText + " 기준" : countText
    }

    private func transactionSection(_ section: ShellSearchSection<TransactionRecord>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            monthLabel(section.month)
            ForEach(section.items) { record in
                if record.id != section.items.first?.id {
                    InsetHairline(leadingInset: Theme.rowTextInset)
                }
                transactionButton(record)
            }
        }
    }

    private func transactionButton(_ record: TransactionRecord) -> some View {
        let day = DayKey(date: record.date, calendar: store.calendar)
        let entry = LedgerCalculator.entry(for: record, day: day, today: store.today)
        return Button {
            nestedSheet = AppRouter.editorSheet(for: entry)
        } label: {
            TransactionRow(
                entry: entry,
                category: store.category(record.categoryID),
                paymentMethod: store.paymentMethod(record.paymentMethodID),
                showsDate: true,
                // 검색은 구매 금액 전체를 보여 주므로 가계부의 한 달 몫과 헷갈리지 않게 개월 수를 붙인다
                purchaseInstallmentMonths: record.isInstallment ? record.installment?.months : nil
            )
        }
        .buttonStyle(RowPressButtonStyle())
    }

    // MARK: - Events

    private var eventsCard: some View {
        let all = results.events
        let visible = Array(all.prefix(visibleEventCount))
        let sections = monthSections(of: visible) { $0.start }
        return Card(spacing: 12) {
            CardHeader(title: "일정", trailingText: countText(all.count))
            ForEach(sections) { section in
                eventSection(section)
            }
            if all.count > visible.count {
                moreButton(remaining: all.count - visible.count) {
                    visibleEventCount += shellSearchPageSize
                }
            }
        }
    }

    private func eventSection(_ section: ShellSearchSection<EventOccurrence>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            monthLabel(section.month)
            ForEach(section.items) { occurrence in
                if occurrence.id != section.items.first?.id {
                    InsetHairline(leadingInset: shellSearchEventInset)
                }
                eventButton(occurrence)
            }
        }
    }

    private func eventButton(_ occurrence: EventOccurrence) -> some View {
        let day = DayKey(date: occurrence.start, calendar: store.calendar)
        return Button {
            nestedSheet = AppRouter.detailSheet(for: occurrence)
        } label: {
            HStack(spacing: 12) {
                ShellSearchDateBadge(
                    day: day,
                    weekday: day.weekday(calendar: store.calendar),
                    isHoliday: !store.holidays(on: day).isEmpty,
                    isToday: day == store.today,
                    accessibilityText: DateText.dayTitle(day, calendar: store.calendar)
                )
                EventRow(occurrence: occurrence, spending: store.spending(for: occurrence))
            }
        }
        .buttonStyle(RowPressButtonStyle())
    }

    // MARK: - Shared pieces

    private func monthLabel(_ month: MonthKey) -> some View {
        Text(DateText.monthTitle(month, hidingYear: store.currentMonth.year))
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.textSecondary)
            .padding(.top, 4)
            .padding(.bottom, 2)
            .accessibilityAddTraits(.isHeader)
    }

    private func moreButton(remaining: Int, action: @escaping () -> Void) -> some View {
        let title = String(min(remaining, shellSearchPageSize)) + "건 더 보기"
        return Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accentText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Theme.elevated, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
    }

    /// "12건", 최대치에 닿으면 "200건 이상"
    private func countText(_ count: Int) -> String {
        if count >= SearchEngine.defaultLimit {
            return String(SearchEngine.defaultLimit) + "건 이상"
        }
        return String(count) + "건"
    }

    private func shortened(_ text: String, limit: Int) -> String {
        text.count > limit ? String(text.prefix(limit)) + "…" : text
    }

    /// 날짜 최신순 목록을 달별로 묶는다 (순서 유지)
    private func monthSections<Element>(of items: [Element], date: (Element) -> Date) -> [ShellSearchSection<Element>] {
        var sections: [ShellSearchSection<Element>] = []
        for item in items {
            let month = MonthKey(date: date(item), calendar: store.calendar)
            if let lastIndex = sections.indices.last, sections[lastIndex].month == month {
                sections[lastIndex].items.append(item)
            } else {
                sections.append(ShellSearchSection(month: month, items: [item]))
            }
        }
        return sections
    }

    // MARK: - Search

    /// 입력이 잠깐 멈추면 찾는다 (query 가 바뀌면 이전 작업은 취소된다).
    private func runSearch(for text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            results = .empty()
            return
        }
        try? await Task.sleep(nanoseconds: 140_000_000)
        guard !Task.isCancelled else { return }
        results = store.search(trimmed)
        visibleTransactionCount = shellSearchPageSize
        visibleEventCount = shellSearchPageSize
    }

    /// 데이터가 바뀌면 (편집·삭제·되돌리기) 같은 검색어로 다시 찾는다. 펼친 개수는 유지한다.
    private func refreshResults() {
        let trimmed = trimmedQuery
        guard !trimmed.isEmpty else { return }
        results = store.search(trimmed)
    }

    /// 시트가 다 올라온 뒤 검색창에 커서를 둔다.
    private func activateSearchField() async {
        try? await Task.sleep(nanoseconds: 350_000_000)
        guard !Task.isCancelled else { return }
        isSearchActive = true
    }
}

// MARK: - Helper types

private struct ShellSearchSuggestion: Identifiable {
    let query: String
    let systemImage: String
    var id: String { query }

    var displayTitle: String {
        query.count > shellSearchChipLimit ? String(query.prefix(shellSearchChipLimit)) + "…" : query
    }
}

/// 찾은 내역의 종류별 합계
private struct ShellSearchTotals {
    var expenseTotal: Won = 0
    var expenseCount = 0
    var incomeTotal: Won = 0
    var incomeCount = 0

    init(records: [TransactionRecord]) {
        for record in records {
            switch record.kind {
            case .expense:
                expenseTotal += record.amount
                expenseCount += 1
            case .income:
                incomeTotal += record.amount
                incomeCount += 1
            }
        }
    }
}

private struct ShellSearchSection<Element>: Identifiable {
    let month: MonthKey
    var items: [Element]
    var id: MonthKey { month }
}

/// 일정 줄 앞의 날짜 배지: 날짜 숫자(요일 색) + 요일
private struct ShellSearchDateBadge: View {
    let day: DayKey
    let weekday: Int
    let isHoliday: Bool
    let isToday: Bool
    let accessibilityText: String

    var body: some View {
        VStack(spacing: 1) {
            Text(verbatim: String(day.day))
                .font(.headline)
                .monospacedDigit()
                .foregroundStyle(isToday ? Theme.accentText : Theme.dayNumberColor(weekday: weekday, isHoliday: isHoliday))
            Text(verbatim: DateText.weekdaySymbol(weekday))
                .font(.caption2.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(width: 36)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }
}

#Preview {
    SearchView()
        .environment(AppStore.preview)
        .environment(AppRouter())
}
