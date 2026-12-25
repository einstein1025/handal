import SwiftUI

/// 카테고리 관리 (설정 → 카테고리).
/// 지출/수입을 고르고, 카테고리마다 이번 달에 쓴(들어온) 금액을 보여 준다.
/// 순서 편집, 추가·수정은 CategoryEditorView 시트, 밀어서 보관·삭제, 보관함 구역.
/// 기록에 쓴 카테고리는 지울 수 없으므로 이유를 알려 주고 보관하기를 권한다.
/// 종류마다 카테고리가 하나는 남아 있어야 해서 마지막 하나는 보관·삭제하지 않는다.
struct CategoriesView: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router

    @State private var kind: TransactionKind = .expense
    @State private var editMode: EditMode = .inactive
    @State private var sheet: ManageCategorySheet? = nil
    /// 지워도 되는 카테고리 (삭제 확인 중)
    @State private var deleteCandidate: LedgerCategory? = nil
    /// 지울 수 없거나 보관할 수 없는 이유 안내
    @State private var notice: ManageCategoryNotice? = nil

    var body: some View {
        List {
            pickerSection
            Group {
                activeSection
                archivedSection
            }
            .listRowBackground(Theme.card)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .tint(Theme.accentText)
        .environment(\.editMode, $editMode)
        .navigationTitle("카테고리")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            toolbarContent
        }
        .shellClosesLocalSheets {
            sheet = nil
            deleteCandidate = nil
            notice = nil
        }
        .sheet(item: $sheet) { target in
            CategoryEditorView(categoryID: target.categoryID, kind: target.kind)
                .manageSheetChrome(store: store, router: router)
        }
        .alert(notice?.title ?? "", isPresented: noticeBinding, presenting: notice) { notice in
            noticeActions(for: notice)
        } message: { notice in
            Text(notice.message)
        }
        .onChange(of: canReorder) { _, newValue in
            if !newValue && editMode.isEditing {
                editMode = .inactive
            }
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            if canReorder {
                Button(editButtonTitle) {
                    toggleEditMode()
                }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                sheet = ManageCategorySheet.create(kind)
            } label: {
                Image(systemName: "plus")
            }
            .disabled(editMode.isEditing)
            .accessibilityLabel("카테고리 추가")
        }
    }

    private var canReorder: Bool {
        store.categories(for: kind).count > 1
    }

    private var editButtonTitle: String {
        editMode.isEditing ? "완료" : "순서 편집"
    }

    private func toggleEditMode() {
        withAnimation(Theme.snappy) {
            editMode = editMode.isEditing ? .inactive : .active
        }
    }

    // MARK: - Sections

    private var pickerSection: some View {
        Section {
            SegmentedPicker(selection: $kind, options: TransactionKind.allCases, trackColor: Theme.track) { option in
                option.displayName
            }
            .frame(maxWidth: .infinity)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    private var activeSection: some View {
        let categories = store.categories(for: kind)
        let totals = monthTotals
        let monthName = DateText.monthShort(store.currentMonth)
        return Section {
            if categories.isEmpty {
                Text("아직 카테고리가 없어요. 아래에서 추가해 주세요.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(categories) { category in
                categoryRow(category, total: totals[category.id])
            }
            .onMove { source, destination in
                store.moveCategories(kind: kind, fromOffsets: source, toOffset: destination)
            }
            addRow
        } header: {
            ManageCategoryHeader(
                title: kind.displayName + " 카테고리",
                trailing: categories.isEmpty ? nil : monthName + " " + kind.displayName
            )
        } footer: {
            Text(activeFooter(count: categories.count))
        }
    }

    private func activeFooter(count: Int) -> String {
        if editMode.isEditing {
            return "오른쪽 손잡이를 끌어서 순서를 바꾸고, 다 바꿨으면 완료를 눌러 주세요."
        }
        if count > 1 {
            return "기록할 때 이 순서대로 보여요. 오른쪽 위 순서 편집으로 자주 쓰는 카테고리를 앞으로 옮겨 보세요."
        }
        return "기록할 때 이 순서대로 보여요."
    }

    @ViewBuilder
    private var archivedSection: some View {
        let archived = store.categories(for: kind, includeArchived: true).filter { $0.isArchived }
        if !archived.isEmpty {
            let totals = monthTotals
            Section {
                ForEach(archived) { category in
                    categoryRow(category, total: totals[category.id])
                }
            } header: {
                Text("보관함")
            } footer: {
                Text("보관한 카테고리는 새로 기록할 때 보이지 않아요. 지난 내역에는 그대로 남아 있어요.")
            }
        }
    }

    private var addRow: some View {
        Button {
            sheet = ManageCategorySheet.create(kind)
        } label: {
            ManageAddRowLabel(kind.displayName + " 카테고리 추가", iconWidth: 34)
        }
        .disabled(editMode.isEditing)
    }

    /// 이번 달 카테고리별 합계 (보고 있는 종류)
    private var monthTotals: [UUID: MonthLedger.CategoryTotal] {
        var result: [UUID: MonthLedger.CategoryTotal] = [:]
        for total in store.ledger(for: store.currentMonth).categoryTotals(kind: kind) {
            if let id = total.categoryID {
                result[id] = total
            }
        }
        return result
    }

    // MARK: - Row

    private func categoryRow(_ category: LedgerCategory, total: MonthLedger.CategoryTotal?) -> some View {
        Button {
            sheet = ManageCategorySheet.edit(category)
        } label: {
            ManageCategoryRow(
                category: category,
                amount: total?.amount ?? 0,
                count: total?.count ?? 0
            )
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            // 확인 창을 띄우므로 destructive role 은 쓰지 않는다 (행이 먼저 사라지는 애니메이션 방지)
            Button {
                requestDelete(category)
            } label: {
                Label("삭제", systemImage: "trash")
            }
            .tint(Theme.danger)
            if category.isArchived {
                Button {
                    unarchive(category)
                } label: {
                    Label("꺼내기", systemImage: "tray.and.arrow.up")
                }
                .tint(Theme.accentDeep)
            } else {
                Button {
                    archive(category)
                } label: {
                    Label("보관", systemImage: "archivebox")
                }
                .tint(Theme.warning)
            }
        }
        // 확인 창은 밀었던 그 줄에 붙인다
        .confirmationDialog(
            "카테고리를 삭제할까요?",
            isPresented: deleteDialogBinding(for: category),
            titleVisibility: .visible
        ) {
            Button("삭제", role: .destructive) {
                delete(category)
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text("아직 기록에 쓰지 않은 카테고리라 바로 지울 수 있어요.")
        }
    }

    // MARK: - Actions

    /// 보관하지 않은 카테고리 중 마지막 하나인지 (마지막 하나는 보관·삭제하지 않는다)
    private func isLastActive(_ category: LedgerCategory) -> Bool {
        !category.isArchived && store.categories(for: category.kind).count <= 1
    }

    private func requestDelete(_ category: LedgerCategory) {
        Haptics.warning()
        if isLastActive(category) {
            notice = .lastOne(category.kind)
        } else if store.isCategoryInUse(category.id) {
            notice = category.isArchived ? .archivedInUse(category) : .inUse(category)
        } else {
            deleteCandidate = category
        }
    }

    private func delete(_ category: LedgerCategory) {
        let appStore = store
        let id = category.id
        withAnimation(Theme.snappy) {
            _ = appStore.deleteCategory(id)
        }
    }

    private func archive(_ category: LedgerCategory) {
        guard !isLastActive(category) else {
            Haptics.warning()
            notice = .lastOne(category.kind)
            return
        }
        let appStore = store
        let id = category.id
        withAnimation(Theme.snappy) {
            appStore.setArchived(true, category: id)
        }
        Haptics.selection()
        appStore.showToast("보관함으로 옮겼어요", systemImage: "archivebox", undo: {
            appStore.setArchived(false, category: id)
        })
    }

    private func unarchive(_ category: LedgerCategory) {
        let appStore = store
        let id = category.id
        withAnimation(Theme.snappy) {
            appStore.setArchived(false, category: id)
        }
        Haptics.selection()
        appStore.showToast("보관함에서 꺼냈어요", systemImage: "tray.and.arrow.up", undo: {
            appStore.setArchived(true, category: id)
        })
    }

    @ViewBuilder
    private func noticeActions(for notice: ManageCategoryNotice) -> some View {
        switch notice {
        case .inUse(let category):
            Button("보관함으로 옮기기") {
                archive(category)
            }
            Button("취소", role: .cancel) {}
        case .archivedInUse, .lastOne:
            Button("확인", role: .cancel) {}
        }
    }

    // MARK: - Dialog bindings

    private func deleteDialogBinding(for category: LedgerCategory) -> Binding<Bool> {
        Binding(
            get: { deleteCandidate?.id == category.id },
            set: { isPresented in
                if !isPresented && deleteCandidate?.id == category.id {
                    deleteCandidate = nil
                }
            }
        )
    }

    private var noticeBinding: Binding<Bool> {
        Binding(
            get: { notice != nil },
            set: { isPresented in
                if !isPresented {
                    notice = nil
                }
            }
        )
    }
}

// MARK: - Sheet target

private struct ManageCategorySheet: Identifiable {
    let id: String
    /// nil = 새 카테고리
    let categoryID: UUID?
    let kind: TransactionKind

    static func create(_ kind: TransactionKind) -> ManageCategorySheet {
        ManageCategorySheet(id: "new-" + kind.rawValue, categoryID: nil, kind: kind)
    }

    static func edit(_ category: LedgerCategory) -> ManageCategorySheet {
        ManageCategorySheet(id: category.id.uuidString, categoryID: category.id, kind: category.kind)
    }
}

// MARK: - Notice

/// 지우거나 보관할 수 없을 때의 안내
private enum ManageCategoryNotice: Identifiable {
    /// 기록에 쓰고 있어서 지울 수 없음 → 보관함으로 옮기기를 권한다
    case inUse(LedgerCategory)
    /// 보관함에 있지만 기록에 쓰고 있어서 지울 수 없음
    case archivedInUse(LedgerCategory)
    /// 그 종류의 마지막 카테고리
    case lastOne(TransactionKind)

    var id: String {
        switch self {
        case .inUse(let category):
            return "in-use-" + category.id.uuidString
        case .archivedInUse(let category):
            return "archived-in-use-" + category.id.uuidString
        case .lastOne(let kind):
            return "last-" + kind.rawValue
        }
    }

    var title: String {
        switch self {
        case .inUse, .archivedInUse:
            return "기록에 쓴 카테고리는 지울 수 없어요"
        case .lastOne:
            return "카테고리가 하나는 있어야 해요"
        }
    }

    var message: String {
        switch self {
        case .inUse:
            return "이 카테고리로 기록한 내역이나 고정 지출·수입이 있어요. 보관함으로 옮기면 새로 기록할 때만 숨기고, 지난 내역은 그대로 남겨요."
        case .archivedInUse:
            return "이 카테고리로 기록한 내역이나 고정 지출·수입이 있어서 보관함에 남겨 둘게요."
        case .lastOne(let kind):
            return kind.displayName + " 카테고리가 이것 하나뿐이라 보관하거나 지울 수 없어요. 새 카테고리를 먼저 추가해 주세요."
        }
    }
}

// MARK: - Header

/// 구역 머리글: "지출 카테고리 ············ 12월 지출"
private struct ManageCategoryHeader: View {
    let title: String
    let trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .lineLimit(1)
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing)
                    .shrinksOnlyIfNeeded(0.8)
                    .layoutPriority(1)
            }
        }
        .textCase(nil)
    }
}

// MARK: - Row content

/// 카테고리 한 줄: [아이콘] 식비 ············ 412,000원
private struct ManageCategoryRow: View {
    let category: LedgerCategory
    let amount: Won
    let count: Int

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: category, kind: category.kind, size: 34)
            Text(displayName)
                .font(.body)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 8)
            if amount > 0 {
                AmountText(amount, size: 15, weight: .medium, color: Theme.textSecondary, keepsSize: true)
                    .layoutPriority(1)
            }
        }
        .padding(.vertical, 2)
        .opacity(category.isArchived ? 0.65 : 1)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(usageText)
    }

    private var displayName: String {
        let trimmed = category.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "이름 없음" : trimmed
    }

    private var usageText: String {
        count > 0 ? "이번 달 " + String(count) + "건" : "이번 달 기록 없음"
    }
}
