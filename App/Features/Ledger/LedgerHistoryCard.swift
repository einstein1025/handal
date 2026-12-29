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

// MARK: - Entry list

/// 내역 목록: 맨 위 "예정" 묶음(가까운 날 먼저) + 날짜별 묶음(최신 날 먼저).
/// 날짜는 그 날의 줄 위에 굵게 한 번만 적고, 더할 것이 두 건 이상인 날은 오른쪽에 합계를 적는다 (`LedgerDayTotal`).
/// 묶음 사이에는 선을 긋지 않고 여백만 둔다 (사용자가 만든 그림, 2026-12-29).
/// 누르면 편집, 길게 누르면 수정 · 복사해서 새로 기록 · 일정 연결 · 삭제(확인 후).
/// 새로 적은 줄은 위에서 살짝 내려오며 들어오고 잠깐 노랗게 빛난다.
/// 가계부 탭과 카테고리·결제수단 상세에서 함께 쓴다. 시트(카드 창) 안에서는 `onPresent` 로 그 시트 위에 편집 창을 띄운다.
struct LedgerEntryList: View {
    private let entries: [LedgerEntry]
    private let showsCategoryName: Bool
    private let showsPaymentName: Bool
    private let onPresent: ((AppSheet) -> Void)?

    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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

    var body: some View {
        let sections = LedgerEntrySection.make(from: entries)
        let firstID = sections.first?.id
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(sections) { section in
                sectionHeader(section, isFirst: section.id == firstID)
                ForEach(section.entries) { entry in
                    // "예정" 묶음은 여러 날이 섞여 있어 줄마다 날짜를 적는다
                    LedgerEntryRow(
                        entry: entry,
                        showsDate: section.day == nil,
                        showsCategoryName: showsCategoryName,
                        showsPaymentName: showsPaymentName,
                        deleteTarget: $deleteTarget,
                        onPresent: onPresent
                    )
                    .transition(rowTransition)
                }
            }
        }
        .animation(LedgerJustAddedGlow.rowAnimation(isAdding: !store.justAdded.isEmpty), value: entries.map(\.id))
        .shellClosesLocalSheets {
            deleteTarget = nil
        }
    }

    // MARK: Motion

    private var rowTransition: AnyTransition {
        reduceMotion ? AnyTransition.opacity : AnyTransition.dropIn
    }

    // MARK: Header

    /// 선 없이도 묶음이 나뉘어 보이게 위를 넉넉히 비운다
    private func sectionHeader(_ section: LedgerEntrySection, isFirst: Bool) -> some View {
        sectionTitle(section)
            .padding(.top, isFirst ? 8 : 20)
            .padding(.bottom, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func sectionTitle(_ section: LedgerEntrySection) -> some View {
        if let day = section.day {
            // 날짜별 합계는 숫자가 많아 헷갈린다는 의견으로 뺐다가(2026-12-07) 다시 넣었다 (사용자 요청 2026-12-29).
            // 한 건뿐인 날은 바로 아래 줄에 금액이 있으니 적지 않는다
            DaySummaryHeader(day: day, today: store.today, total: section.total)
        } else {
            pendingTitle(count: section.entries.count)
        }
    }

    /// "예정 3건". 아직 오가지 않은 돈이라 합계는 적지 않는다
    private func pendingTitle(count: Int) -> some View {
        let detail = String(count) + "건"
        return ListGroupTitle("예정", detail: detail)
            .shrinksOnlyIfNeeded(0.6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("예정 " + detail)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Entry row

/// 내역 한 줄: 누르면 편집, 길게 누르면 수정 · 복사해서 새로 기록 · 일정 연결 · 삭제(확인 후).
/// 내역 목록과 요약의 "오늘 쓴 돈"이 함께 쓴다 (어디서 길게 눌러도 같은 메뉴가 나오게).
struct LedgerEntryRow: View {
    private let entry: LedgerEntry
    private let showsDate: Bool
    private let showsCategoryName: Bool
    private let showsPaymentName: Bool
    @Binding private var deleteTarget: LedgerEntry?
    private let onPresent: ((AppSheet) -> Void)?

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router

    /// 눌림·빛나는 면과 길게 눌러 떠오른 줄이 글자보다 좌우로 더 나가는 길이
    private let bleed: CGFloat = 10

    /// - Parameters:
    ///   - entry: 보여 줄 항목
    ///   - showsDate: 설명 앞에 날짜를 붙일지
    ///   - showsCategoryName: 설명에 카테고리 이름을 넣을지
    ///   - showsPaymentName: 설명에 결제수단 이름을 넣을지
    ///   - deleteTarget: 삭제할지 묻고 있는 항목 (목록 하나가 함께 쓴다)
    ///   - onPresent: 편집 창을 띄우는 방법. nil 이면 router 로 탭 위에 띄운다
    init(
        entry: LedgerEntry,
        showsDate: Bool = false,
        showsCategoryName: Bool = true,
        showsPaymentName: Bool = true,
        deleteTarget: Binding<LedgerEntry?>,
        onPresent: ((AppSheet) -> Void)? = nil
    ) {
        self.entry = entry
        self.showsDate = showsDate
        self.showsCategoryName = showsCategoryName
        self.showsPaymentName = showsPaymentName
        self._deleteTarget = deleteTarget
        self.onPresent = onPresent
    }

    var body: some View {
        Button {
            openEditor()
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
        .buttonStyle(RowPressButtonStyle(horizontalBleed: bleed))
        .padding(.horizontal, bleed)
        .ledgerJustAddedGlow(entry.transactionID)
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contextMenu {
            menu
        }
        .padding(.horizontal, -bleed)
        // 확인 창은 길게 눌렀던 그 줄에 붙인다 (긴 목록 전체에 붙이면 엉뚱한 자리에서 뜬다)
        .confirmationDialog(
            "이 내역을 삭제할까요?",
            isPresented: isAskingDelete,
            titleVisibility: .visible
        ) {
            Button("삭제", role: .destructive) {
                if let id = entry.transactionID {
                    store.deleteTransaction(id)
                }
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text(deleteMessage)
        }
    }

    private func open(_ sheet: AppSheet) {
        if let onPresent {
            onPresent(sheet)
        } else {
            router.present(sheet)
        }
    }

    private func openEditor() {
        if let sheet = AppRouter.editorSheet(for: entry) {
            open(sheet)
        }
    }

    // MARK: Menu

    @ViewBuilder
    private var menu: some View {
        if let transactionID = entry.transactionID {
            recordMenu(transactionID: transactionID)
        } else if let ruleID = entry.recurringRuleID {
            plannedMenu(ruleID: ruleID)
        }
    }

    /// 저장된 내역
    @ViewBuilder
    private func recordMenu(transactionID: UUID) -> some View {
        Button {
            openEditor()
        } label: {
            Label("수정", systemImage: "pencil")
        }
        Button {
            open(.transaction(.duplicate(id: transactionID)))
        } label: {
            Label("복사해서 새로 기록", systemImage: "doc.on.doc")
        }
        if entry.kind == .expense {
            LedgerEventLinkMenuItems(store: store, transactionID: transactionID) {
                open(.linkEvent(transactionID: transactionID))
            }
        }
        if let ruleID = entry.recurringRuleID {
            ruleButton(ruleID: ruleID)
        }
        dayButton
        Button(role: .destructive) {
            Haptics.warning()
            deleteTarget = entry
        } label: {
            Label("삭제", systemImage: "trash")
        }
    }

    /// 아직 기록되지 않은 고정 지출·수입: 규칙 편집, 이 달만 건너뛰기
    @ViewBuilder
    private func plannedMenu(ruleID: UUID) -> some View {
        ruleButton(ruleID: ruleID)
        dayButton
        Button {
            store.skipRecurring(ruleID, month: entry.day.monthKey)
            Haptics.selection()
        } label: {
            Label(DateText.monthShort(entry.day.monthKey) + "만 건너뛰기", systemImage: "forward.end")
        }
    }

    private func ruleButton(ruleID: UUID) -> some View {
        Button {
            open(.recurring(.edit(id: ruleID)))
        } label: {
            Label(entry.kind.fixedName + " 보기", systemImage: "repeat")
        }
    }

    /// 그 날의 일정·내역을 날짜 시트로 본다
    @ViewBuilder
    private var dayButton: some View {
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

    private var isAskingDelete: Binding<Bool> {
        Binding(
            get: { deleteTarget?.id == entry.id },
            set: { isPresented in
                if !isPresented && deleteTarget?.id == entry.id { deleteTarget = nil }
            }
        )
    }

    private var deleteMessage: String {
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

// MARK: - Event link menu

/// 길게 누른 메뉴의 "일정 연결" 자리. 이미 이어 두었으면 그 일정 이름과 "연결 풀기"를 보여 준다.
/// 따로 떼어 둔 뷰라서 일정 이름은 목록을 그릴 때가 아니라 메뉴를 그릴 때 찾는다.
private struct LedgerEventLinkMenuItems: View {
    let store: AppStore
    let transactionID: UUID
    let onPick: () -> Void

    var body: some View {
        if let occurrence = store.linkedOccurrence(for: transactionID) {
            Button(action: onPick) {
                Label("연결한 일정: " + eventName(occurrence), systemImage: "link")
            }
            Button {
                store.link(transactionID, to: nil)
                Haptics.selection()
            } label: {
                Label("연결 풀기", systemImage: "calendar.badge.minus")
            }
        } else {
            Button(action: onPick) {
                Label("일정 연결", systemImage: "calendar.badge.plus")
            }
        }
    }

    /// 메뉴가 몇 줄로 길어지지 않게 줄인 일정 이름
    private func eventName(_ occurrence: EventOccurrence) -> String {
        let name = EditorDefaults.shortened(occurrence.title, limit: 14)
        return name.isEmpty ? "제목 없는 일정" : name
    }
}

// MARK: - Sections

/// 내역 목록의 한 묶음 (예정 또는 하루)
private struct LedgerEntrySection: Identifiable {
    /// nil = "예정" 묶음
    let day: DayKey?
    let entries: [LedgerEntry]
    /// 날짜 오른쪽에 적을 합계. "예정" 묶음과 더할 것이 없는 날은 nil
    let total: LedgerDayTotal?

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
        LedgerEntrySection(day: day, entries: entries, total: day == nil ? nil : LedgerDayTotal(of: entries))
    }
}
