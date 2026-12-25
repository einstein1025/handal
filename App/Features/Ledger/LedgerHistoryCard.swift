import SwiftUI

// MARK: - Filter

/// 내역 필터 (전체 / 지출 / 수입)
enum LedgerHistoryFilter: String, CaseIterable, Identifiable {
    case all
    case expense
    case income

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "전체"
        case .expense: return "지출"
        case .income: return "수입"
        }
    }

    var kind: TransactionKind? {
        switch self {
        case .all: return nil
        case .expense: return .expense
        case .income: return .income
        }
    }
}

// MARK: - History card

/// 9. 내역: 필터 칩 + 맨 위 "예정" 묶음 + 날짜별 묶음.
struct LedgerHistoryCard: View {
    private let ledger: MonthLedger
    @Binding private var filter: LedgerHistoryFilter

    init(ledger: MonthLedger, filter: Binding<LedgerHistoryFilter>) {
        self.ledger = ledger
        self._filter = filter
    }

    var body: some View {
        let entries = filteredEntries
        Card(spacing: 8) {
            // 건수는 아래 칩("전체 16")에 있으므로 머리글에는 적지 않는다
            CardHeader(title: "내역")
            filterChips
            if entries.isEmpty {
                EmptyStateView(
                    symbol: filter == .income ? "banknote" : "tray",
                    title: emptyTitle,
                    message: "다른 필터를 눌러 보거나 + 버튼으로 기록해 보세요",
                    isCompact: true
                )
            } else {
                LedgerEntryList(entries: entries)
            }
        }
    }

    private var filteredEntries: [LedgerEntry] {
        guard let kind = filter.kind else { return ledger.entries }
        return ledger.entries.filter { $0.kind == kind }
    }

    private var emptyTitle: String {
        switch filter {
        case .all: return "아직 내역이 없어요"
        case .expense: return "이 달엔 지출 내역이 없어요"
        case .income: return "이 달엔 수입 내역이 없어요"
        }
    }

    /// 칩이 한 줄에 다 들어가지 않으면(큰 글자 등) 꽉 찬 세그먼트로 바꾼다.
    private var filterChips: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                ForEach(LedgerHistoryFilter.allCases) { option in
                    ChipButton(chipTitle(option), isSelected: filter == option, action: {
                        withAnimation(Theme.snappy) {
                            filter = option
                        }
                    })
                }
            }
            SegmentedPicker(selection: $filter, options: LedgerHistoryFilter.allCases) { option in
                chipTitle(option)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "지출 32" 처럼 건수를 붙인다
    private func chipTitle(_ option: LedgerHistoryFilter) -> String {
        let count: Int
        if let kind = option.kind {
            count = ledger.entries.reduce(0) { $0 + ($1.kind == kind ? 1 : 0) }
        } else {
            count = ledger.entries.count
        }
        return count > 0 ? option.title + " " + String(count) : option.title
    }
}

// MARK: - Entry list

/// 내역 목록: 맨 위 "예정" 묶음(가까운 날 먼저) + 날짜별 묶음(최신 날 먼저).
/// 날짜는 왼쪽 칸에 크게 한 번만 적는다 (그 날의 첫 줄). 아주 큰 글자에서는 줄 위의 머리글로 바뀐다.
/// 누르면 편집, 길게 누르면 수정 · 복사해서 새로 기록 · 삭제(확인 후).
/// 가계부 탭과 카테고리·결제수단 상세에서 함께 쓴다. 시트(카드 창) 안에서는 `onPresent` 로 그 시트 위에 편집 창을 띄운다.
struct LedgerEntryList: View {
    private let entries: [LedgerEntry]
    private let showsCategoryName: Bool
    private let showsPaymentName: Bool
    private let onPresent: ((AppSheet) -> Void)?

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var deleteTarget: LedgerEntry? = nil

    /// - Parameters:
    ///   - entries: 보여 줄 항목 (최신순)
    ///   - showsCategoryName: 설명에 카테고리 이름을 넣을지 (카테고리 상세에서는 false)
    ///   - showsPaymentName: 설명에 결제수단 이름을 넣을지 (카드 창에서는 false)
    ///   - onPresent: 편집 창을 띄우는 방법. nil 이면 router 로 탭 위에 띄운다
    init(
        entries: [LedgerEntry],
        showsCategoryName: Bool = true,
        showsPaymentName: Bool = true,
        onPresent: ((AppSheet) -> Void)? = nil
    ) {
        self.entries = entries
        self.showsCategoryName = showsCategoryName
        self.showsPaymentName = showsPaymentName
        self.onPresent = onPresent
    }

    private func open(_ sheet: AppSheet) {
        if let onPresent {
            onPresent(sheet)
        } else {
            router.present(sheet)
        }
    }

    private func openEditor(for entry: LedgerEntry) {
        if let sheet = AppRouter.editorSheet(for: entry) {
            open(sheet)
        }
    }

    private var usesDateColumn: Bool { !dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        let sections = LedgerEntrySection.make(from: entries)
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(sections) { section in
                if section.day == nil || !usesDateColumn {
                    sectionHeader(section)
                        .padding(.top, 10)
                        .padding(.bottom, 2)
                }
                ForEach(Array(section.entries.enumerated()), id: \.element.id) { index, entry in
                    if usesDateColumn {
                        let isFirstOfDay = index == 0 || section.entries[index - 1].day != entry.day
                        HStack(alignment: .top, spacing: 8) {
                            LedgerDateColumn(day: entry.day, today: store.today, isPending: section.day == nil)
                                .opacity(isFirstOfDay ? 1 : 0)
                                .accessibilityHidden(!isFirstOfDay)
                            row(entry, showsDate: false)
                        }
                        // 날이 바뀌는 곳은 조금 더 띄운다
                        .padding(.top, isFirstOfDay ? 8 : 0)
                    } else {
                        row(entry, showsDate: section.day == nil)
                    }
                }
            }
        }
        .shellClosesLocalSheets {
            deleteTarget = nil
        }
    }

    // MARK: Header

    @ViewBuilder
    private func sectionHeader(_ section: LedgerEntrySection) -> some View {
        if let day = section.day {
            // 날짜별 합계 금액은 숫자가 많아 헷갈린다는 의견으로 뺐다 (사용자 요청 2026-12-07)
            DaySummaryHeader(day: day, today: store.today)
        } else {
            HStack(spacing: 6) {
                Text("예정")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                TagLabel(String(section.entries.count) + "건")
                Spacer(minLength: 8)
            }
            .padding(.top, 8)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
    }

    // MARK: Row

    private func row(_ entry: LedgerEntry, showsDate: Bool) -> some View {
        Button {
            openEditor(for: entry)
        } label: {
            TransactionRow(
                entry: entry,
                category: store.category(entry.categoryID),
                paymentMethod: store.paymentMethod(entry.paymentMethodID),
                showsDate: showsDate,
                showsCategoryName: showsCategoryName,
                showsPaymentName: showsPaymentName,
                // "예정" 묶음 아래에 모여 있으므로 줄마다 다시 붙이지 않는다
                showsPendingBadge: false
            )
        }
        .buttonStyle(RowPressButtonStyle())
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contextMenu {
            menu(for: entry)
        }
        // 확인 창은 길게 눌렀던 그 줄에 붙인다 (긴 목록 전체에 붙이면 엉뚱한 자리에서 뜬다)
        .confirmationDialog(
            "이 내역을 삭제할까요?",
            isPresented: deleteBinding(for: entry),
            titleVisibility: .visible
        ) {
            Button("삭제", role: .destructive) {
                if let id = entry.transactionID {
                    store.deleteTransaction(id)
                }
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text(deleteMessage(for: entry))
        }
    }

    @ViewBuilder
    private func menu(for entry: LedgerEntry) -> some View {
        if let transactionID = entry.transactionID {
            Button {
                openEditor(for: entry)
            } label: {
                Label("수정", systemImage: "pencil")
            }
            Button {
                open(.transaction(.duplicate(id: transactionID)))
            } label: {
                Label("복사해서 새로 기록", systemImage: "doc.on.doc")
            }
            if let ruleID = entry.recurringRuleID {
                Button {
                    open(.recurring(.edit(id: ruleID)))
                } label: {
                    Label(entry.kind.fixedName + " 보기", systemImage: "repeat")
                }
            }
            dayButton(for: entry)
            Button(role: .destructive) {
                Haptics.warning()
                deleteTarget = entry
            } label: {
                Label("삭제", systemImage: "trash")
            }
        } else if let ruleID = entry.recurringRuleID {
            // 아직 기록되지 않은 고정 지출·수입: 규칙 편집, 이 달만 건너뛰기
            Button {
                open(.recurring(.edit(id: ruleID)))
            } label: {
                Label(entry.kind.fixedName + " 보기", systemImage: "repeat")
            }
            dayButton(for: entry)
            Button {
                store.skipRecurring(ruleID, month: entry.day.monthKey)
                Haptics.selection()
            } label: {
                Label(DateText.monthShort(entry.day.monthKey) + "만 건너뛰기", systemImage: "forward.end")
            }
        }
    }

    /// 그 날의 일정·내역을 날짜 시트로 본다
    @ViewBuilder
    private func dayButton(for entry: LedgerEntry) -> some View {
        // 창 안에서는 날짜 창을 또 겹치지 않는다
        if onPresent == nil {
            Button {
                router.showDay(entry.day)
            } label: {
                Label(DateText.monthDayLong(entry.day) + " 보기", systemImage: "calendar")
            }
        }
    }

    // MARK: Delete

    private func deleteBinding(for entry: LedgerEntry) -> Binding<Bool> {
        Binding(
            get: { deleteTarget?.id == entry.id },
            set: { isPresented in
                if !isPresented && deleteTarget?.id == entry.id { deleteTarget = nil }
            }
        )
    }

    private func deleteMessage(for entry: LedgerEntry) -> String {
        if entry.origin == .installment, let total = entry.installmentTotal {
            return "할부 " + String(total) + "개월 전체가 함께 삭제돼요. 삭제한 뒤 바로 되돌릴 수 있어요"
        }
        if entry.recurringRuleID != nil {
            return "이번 회차만 삭제되고, 다음 달부터는 그대로 기록돼요"
        }
        let title = LedgerCopy.title(entry.title, category: store.category(entry.categoryID), kind: entry.kind)
        return title + " " + WonFormat.full(entry.amount) + " 내역이 삭제돼요. 삭제한 뒤 바로 되돌릴 수 있어요"
    }
}

// MARK: - Date column

/// 내역 왼쪽의 날짜: 큰 숫자 + "오늘"/"어제"/"내일" 또는 요일
private struct LedgerDateColumn: View {
    let day: DayKey
    let today: DayKey
    let isPending: Bool

    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: String(day.day))
                .font(.title2.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(isPending ? Theme.textSecondary : Theme.textPrimary)
            Text(label)
                .font(.caption.weight(day == today ? .bold : .medium))
                .foregroundStyle(day == today ? Theme.accentText : Theme.textSecondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(width: 40)
        .padding(.top, 9)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(DateText.monthDayLong(day) + " " + label)
        .accessibilityAddTraits(.isHeader)
    }

    private var label: String {
        switch today.days(to: day) {
        case 0: return "오늘"
        case -1: return "어제"
        case 1: return "내일"
        default: return DateText.weekdayName(day.weekday())
        }
    }
}

// MARK: - Sections

/// 내역 목록의 한 묶음 (예정 또는 하루)
private struct LedgerEntrySection: Identifiable {
    /// nil = "예정" 묶음
    let day: DayKey?
    let entries: [LedgerEntry]

    var id: String { day?.description ?? "pending" }

    /// entries 는 최신순이어야 한다.
    static func make(from entries: [LedgerEntry]) -> [LedgerEntrySection] {
        var sections: [LedgerEntrySection] = []

        let pending = entries
            .filter { $0.isPending }
            .sorted { lhs, rhs in
                if lhs.date != rhs.date { return lhs.date < rhs.date }
                return lhs.id < rhs.id
            }
        if !pending.isEmpty {
            sections.append(section(day: nil, entries: pending))
        }

        var currentDay: DayKey? = nil
        var bucket: [LedgerEntry] = []
        for entry in entries where !entry.isPending {
            if entry.day != currentDay {
                if let day = currentDay, !bucket.isEmpty {
                    sections.append(section(day: day, entries: bucket))
                }
                currentDay = entry.day
                bucket = []
            }
            bucket.append(entry)
        }
        if let day = currentDay, !bucket.isEmpty {
            sections.append(section(day: day, entries: bucket))
        }
        return sections
    }

    private static func section(day: DayKey?, entries: [LedgerEntry]) -> LedgerEntrySection {
        LedgerEntrySection(day: day, entries: entries)
    }
}
