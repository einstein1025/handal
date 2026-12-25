import SwiftUI

/// 편집 화면의 "카테고리" 카드: 4열 격자 (아이콘 + 이름 한 줄) + "편집" 링크 + "추가" 칸.
/// - 다시 누르면 선택이 풀린다.
/// - 길게 누르면 그 카테고리를 바로 수정할 수 있다.
/// - "추가"로 만든 카테고리는 바로 선택된다.
struct EditorCategorySection: View {
    @Environment(AppStore.self) private var store

    private let kind: TransactionKind
    @Binding private var selection: UUID?
    private let onInteract: () -> Void

    @State private var route: EditorCategoryRoute?
    /// 새로 고른 칸의 아이콘만 한 번 튀게 하는 카운터 (선택을 풀 때는 튀지 않는다)
    @State private var bounceCounts: [UUID: Int] = [:]

    private let columns: [GridItem] = Array(
        repeating: GridItem(.flexible(), spacing: 4, alignment: .top),
        count: 4
    )

    /// - Parameters:
    ///   - kind: 지출/수입 (그 종류의 카테고리만 보여 준다)
    ///   - selection: 고른 카테고리 ID
    ///   - onInteract: 칸을 누를 때마다 (금액 키패드 닫기 등)
    init(kind: TransactionKind, selection: Binding<UUID?>, onInteract: @escaping () -> Void = {}) {
        self.kind = kind
        self._selection = selection
        self.onInteract = onInteract
    }

    var body: some View {
        Card(spacing: 14) {
            CardHeader(title: "카테고리", actionTitle: "편집") {
                onInteract()
                route = .manage
            }
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(categories) { category in
                    cell(category)
                }
                addCell
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onInteract()
        }
        .sheet(item: $route) { route in
            // 시트 위에도 잠금 화면·앱 전환기 가림막을 덮는다 (AppSheetView 와 같은 처리)
            destination(route)
                .shellSecurityCurtain()
        }
    }

    // MARK: Data

    /// 보관하지 않은 카테고리 + (수정 중인 내역이 보관한 카테고리를 쓰고 있으면) 그 카테고리
    private var categories: [LedgerCategory] {
        var list = store.categories(for: kind)
        if let id = selection,
           !list.contains(where: { $0.id == id }),
           let extra = store.category(id),
           extra.kind == kind {
            list.append(extra)
        }
        return list
    }

    // MARK: Cells

    private func cell(_ category: LedgerCategory) -> some View {
        let isSelected = selection == category.id
        return Button {
            toggle(category.id)
        } label: {
            VStack(spacing: 6) {
                CategoryIcon(category: category, kind: kind, size: 48)
                    .symbolEffect(.bounce, value: bounceCounts[category.id] ?? 0)
                    .overlay {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(Theme.accentStrong, lineWidth: 2.5)
                                .padding(-4)
                        }
                    }
                Text(category.name)
                    .font(.caption.weight(isSelected ? .bold : .medium))
                    .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
            .opacity(category.isArchived ? 0.55 : 1)
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.92))
        .contextMenu {
            Button {
                route = .edit(category.id)
            } label: {
                Label("카테고리 수정", systemImage: "pencil")
            }
        }
        .accessibilityLabel(category.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var addCell: some View {
        Button {
            onInteract()
            route = .add
        } label: {
            VStack(spacing: 6) {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 48, height: 48)
                    .background {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Theme.textTertiary.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    }
                Text("추가")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.92))
        .accessibilityLabel("카테고리 추가")
    }

    // MARK: Actions

    private func toggle(_ id: UUID) {
        onInteract()
        let isSelecting = selection != id
        withAnimation(.snappy(duration: 0.25)) {
            selection = isSelecting ? id : nil
        }
        if isSelecting {
            bounceCounts[id, default: 0] += 1
        }
        Haptics.selection()
    }

    @ViewBuilder
    private func destination(_ route: EditorCategoryRoute) -> some View {
        switch route {
        case .add:
            CategoryEditorView(categoryID: nil, kind: kind, onSaved: { newID in
                selection = newID
            })
        case .edit(let id):
            CategoryEditorView(categoryID: id, kind: kind)
        case .manage:
            EditorCategoryManagerView(kind: kind)
        }
    }
}

// MARK: - Route

private enum EditorCategoryRoute: Identifiable {
    case add
    case edit(UUID)
    case manage

    var id: String {
        switch self {
        case .add: return "add"
        case .edit(let id): return "edit-" + id.uuidString
        case .manage: return "manage"
        }
    }
}

// MARK: - Category manager

/// "편집"을 누르면 열리는 카테고리 목록: 눌러서 수정, 순서 바꾸기, 밀어서 삭제(쓰고 있으면 보관), 새로 추가.
private struct EditorCategoryManagerView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let kind: TransactionKind

    @State private var editMode: EditMode = .inactive
    // 기본값을 명시해 두어야 private @State 가 memberwise init 에 끼어들지 않는다 (init 접근 수준이 private 로 내려가지 않게)
    @State private var route: EditorCategoryRoute? = nil
    @State private var pendingDeletion: LedgerCategory? = nil

    var body: some View {
        NavigationStack {
            list
                .navigationTitle(kind == .expense ? "지출 카테고리" : "수입 카테고리")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(editMode.isEditing ? "완료" : "순서 바꾸기") {
                            withAnimation(.snappy) {
                                editMode = editMode.isEditing ? .inactive : .active
                            }
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("닫기") {
                            dismiss()
                        }
                        .fontWeight(.semibold)
                    }
                }
                .sheet(item: $route) { route in
                    destination(route)
                        .shellSecurityCurtain()
                }
        }
        .toastOverlay()
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var activeCategories: [LedgerCategory] {
        store.categories(for: kind)
    }

    private var archivedCategories: [LedgerCategory] {
        store.categories(for: kind, includeArchived: true).filter { $0.isArchived }
    }

    private var list: some View {
        List {
            Section {
                ForEach(activeCategories) { category in
                    row(category)
                }
                .onMove { source, destination in
                    store.moveCategories(kind: kind, fromOffsets: source, toOffset: destination)
                }
            } footer: {
                Text("'순서 바꾸기'를 누르면 편집 화면의 카테고리 순서를 바꿀 수 있어요")
            }

            Section {
                Button {
                    route = .add
                } label: {
                    Label {
                        Text("새 카테고리 추가")
                            .foregroundStyle(Theme.accentText)
                    } icon: {
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(Theme.accentText)
                    }
                }
                .listRowBackground(Theme.card)
            }

            if !archivedCategories.isEmpty {
                Section {
                    ForEach(archivedCategories) { category in
                        row(category)
                    }
                } header: {
                    Text("보관함")
                } footer: {
                    Text("보관한 카테고리는 새 기록에서 보이지 않지만 지난 내역에는 그대로 보여요")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .environment(\.editMode, $editMode)
    }

    private func row(_ category: LedgerCategory) -> some View {
        Button {
            route = .edit(category.id)
        } label: {
            HStack(spacing: 12) {
                CategoryIcon(category: category, kind: kind, size: 34)
                Text(category.name)
                    .font(.body)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.textTertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .listRowBackground(Theme.card)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if category.isArchived {
                Button {
                    store.setArchived(false, category: category.id)
                    store.showToast("보관함에서 꺼냈어요", systemImage: "tray.and.arrow.up")
                } label: {
                    Label("꺼내기", systemImage: "tray.and.arrow.up")
                }
                .tint(Theme.accentDeep)
            } else {
                Button {
                    requestDeletion(category)
                } label: {
                    Label("삭제", systemImage: "trash")
                }
                .tint(Theme.danger)
            }
        }
        .confirmationDialog(
            deletionTitle(for: category),
            isPresented: isConfirmingDeletion(of: category),
            titleVisibility: .visible
        ) {
            // 보관은 언제든 되돌릴 수 있어 빨간 버튼으로 두지 않는다
            if store.isCategoryInUse(category.id) {
                Button("보관하기") {
                    store.deleteCategory(category.id)
                }
            } else {
                Button("삭제", role: .destructive) {
                    store.deleteCategory(category.id)
                }
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text(deletionMessage(for: category))
        }
        .accessibilityHint("두 번 탭하면 수정해요")
    }

    /// 확인 창은 밀었던 그 줄에 붙는다
    private func isConfirmingDeletion(of category: LedgerCategory) -> Binding<Bool> {
        Binding(
            get: { pendingDeletion?.id == category.id },
            set: { isShown in
                if !isShown && pendingDeletion?.id == category.id {
                    pendingDeletion = nil
                }
            }
        )
    }

    private func deletionTitle(for category: LedgerCategory) -> String {
        if store.isCategoryInUse(category.id) {
            return "'" + category.name + "' 카테고리로 기록한 내역이 있어요"
        }
        return "'" + category.name + "' 카테고리를 삭제할까요?"
    }

    private func deletionMessage(for category: LedgerCategory) -> String {
        if store.isCategoryInUse(category.id) {
            return "이 카테고리로 기록한 내역이 있어서 삭제 대신 보관함으로 옮겨요. 지난 내역에는 그대로 보여요"
        }
        return "삭제해도 바로 되돌릴 수 있어요"
    }

    private func requestDeletion(_ category: LedgerCategory) {
        Haptics.warning()
        pendingDeletion = category
    }

    @ViewBuilder
    private func destination(_ route: EditorCategoryRoute) -> some View {
        switch route {
        case .add:
            CategoryEditorView(categoryID: nil, kind: kind)
        case .edit(let id):
            CategoryEditorView(categoryID: id, kind: kind)
        case .manage:
            EmptyView()
        }
    }
}
