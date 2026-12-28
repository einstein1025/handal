import SwiftUI

/// 카테고리 추가·수정 화면: 맨 위 미리보기 + 이름(6자) + 색 + 아이콘.
///
/// - 수정할 때: 쓰지 않는 카테고리는 삭제, 쓰고 있는 카테고리는 보관(지난 내역에는 그대로 보인다).
/// - 보관한 카테고리는 "보관함에서 꺼내기"로 다시 쓸 수 있다.
///
/// - Parameters:
///   - categoryID: nil 이면 새 카테고리
///   - kind: 지출/수입 (새 카테고리의 종류. 수정할 때는 원래 종류를 쓴다)
///   - onSaved: 저장한 뒤 그 카테고리의 ID 로 불린다 (편집 화면에서 "추가" 후 바로 선택할 때)
struct CategoryEditorView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let categoryID: UUID?
    private let kind: TransactionKind
    private let onSaved: ((UUID) -> Void)?

    @State private var draft = EditorCategoryDraft()
    @State private var baseline = EditorCategoryDraft()
    @State private var didLoad = false
    @State private var isMissing = false
    @State private var isClosing = false

    @FocusState private var isNameFocused: Bool
    @State private var isConfirmingDelete = false

    private static let nameLimit = 6

    init(categoryID: UUID?, kind: TransactionKind, onSaved: ((UUID) -> Void)? = nil) {
        self.categoryID = categoryID
        self.kind = kind
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(navigationTitle)
                .navigationBarTitleDisplayMode(.inline)
                .editorDiscardGuard(isDirty: isDirty) {
                    dismiss()
                }
        }
        // 딥링크를 막았을 때의 안내처럼 이 시트가 떠 있는 동안 뜨는 토스트를 보이게
        .toastOverlay(bottomPadding: 84, isHidden: isClosing)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .onAppear(perform: loadIfNeeded)
    }

    // MARK: - Mode

    private var isEditMode: Bool { categoryID != nil }

    private var originalCategory: LedgerCategory? {
        store.category(categoryID)
    }

    /// 수정할 때는 원래 카테고리의 종류
    private var resolvedKind: TransactionKind {
        originalCategory?.kind ?? kind
    }

    private var isRecordMissing: Bool {
        if isClosing { return false }
        if isMissing { return true }
        guard didLoad, categoryID != nil else { return false }
        return originalCategory == nil
    }

    private var isDirty: Bool {
        didLoad && !isClosing && !isRecordMissing && draft != baseline
    }

    private var navigationTitle: String {
        isEditMode ? "카테고리 수정" : "새 카테고리"
    }

    private var saveTitle: String {
        isEditMode ? "저장" : "카테고리 추가"
    }

    private var trimmedName: String {
        EditorDefaults.trimmed(draft.name)
    }

    private var canSave: Bool {
        didLoad && !trimmedName.isEmpty
    }

    private var isDuplicateName: Bool {
        let name = trimmedName.lowercased()
        guard !name.isEmpty else { return false }
        return store.categories(for: resolvedKind, includeArchived: true).contains { category in
            category.id != categoryID && EditorDefaults.trimmed(category.name).lowercased() == name
        }
    }

    private var isArchived: Bool {
        originalCategory?.isArchived ?? false
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if isRecordMissing {
            EmptyStateView(
                symbol: "square.grid.2x2",
                title: "카테고리를 찾을 수 없어요",
                message: "이미 삭제된 카테고리예요",
                actionTitle: "닫기"
            ) {
                dismiss()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background.ignoresSafeArea())
        } else if didLoad {
            form
        } else {
            Theme.background
                .ignoresSafeArea()
        }
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.cardSpacing) {
                preview
                if isArchived {
                    NoticeCallout(
                        "보관한 카테고리예요. 새 기록에서는 보이지 않고 지난 내역에는 그대로 보여요",
                        systemImage: "archivebox.fill",
                        tone: .accent,
                        actionTitle: "보관함에서 꺼내기"
                    ) {
                        unarchive()
                    }
                }
                nameCard
                colorCard
                symbolCard
                if isEditMode {
                    actionsSection
                }
            }
            .padding(.horizontal, Theme.screenPadding)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background.ignoresSafeArea())
        // 다른 편집 화면과 같은 자리의 저장 버튼. 이것이 없으면 만든 카테고리를 저장할 길이 없다
        .safeAreaInset(edge: .bottom, spacing: 0) {
            EditorSaveBar(title: saveTitle, isEnabled: canSave, action: save)
        }
    }

    // MARK: - Preview

    private var preview: some View {
        VStack(spacing: 10) {
            CategoryIcon(symbol: draft.symbol, color: draft.color, size: 64, style: .selected)
                .pops(on: draft.symbol)
            Text(trimmedName.isEmpty ? "새 카테고리" : trimmedName)
                .font(.title3.weight(.bold))
                .foregroundStyle(trimmedName.isEmpty ? Theme.textTertiary : Theme.textPrimary)
                .shrinksOnlyIfNeeded(0.8)
            TagLabel(resolvedKind == .expense ? "지출 카테고리" : "수입 카테고리")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .animation(Motion.settle, value: draft.color)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(previewAccessibilityText)
    }

    private var previewAccessibilityText: String {
        let name = trimmedName.isEmpty ? "새 카테고리" : trimmedName
        return "미리보기, " + name + ", " + draft.color.displayName
    }

    // MARK: - Name

    private var nameCard: some View {
        Card(spacing: 12) {
            EditorFieldLabel("이름", trailing: String(draft.name.count) + "/" + String(Self.nameLimit))
            TextField(namePlaceholder, text: nameBinding)
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
                .focused($isNameFocused)
                .submitLabel(.done)
                .onSubmit {
                    isNameFocused = false
                }
                .frame(minHeight: 44)
            if isDuplicateName {
                Label("같은 이름의 카테고리가 이미 있어요", systemImage: "exclamationmark.circle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.warningText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var namePlaceholder: String {
        resolvedKind == .expense ? "예: 카페" : "예: 부수입"
    }

    private var nameBinding: Binding<String> {
        Binding(
            get: { draft.name },
            set: { newValue in
                draft.name = newValue.count > Self.nameLimit ? String(newValue.prefix(Self.nameLimit)) : newValue
            }
        )
    }

    // MARK: - Color & symbol

    private var colorCard: some View {
        Card(spacing: 14) {
            CardHeader(title: "색상", trailingText: draft.color.displayName)
            ColorSwatchPicker(selection: $draft.color)
        }
    }

    private var symbolCard: some View {
        Card(spacing: 14) {
            CardHeader(title: "아이콘")
            SymbolPicker(selection: $draft.symbol, palette: draft.color)
        }
    }

    // MARK: - Actions

    private var isInUse: Bool {
        guard let id = categoryID else { return false }
        return store.isCategoryInUse(id)
    }

    /// 이미 보관했는데 쓰고 있으면 삭제도 보관도 할 수 없으므로 동작 줄을 숨긴다
    private var showsDeleteRow: Bool {
        !(isArchived && isInUse)
    }

    private var actionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showsDeleteRow {
                Card(padding: 8, spacing: 0) {
                    // 보관은 언제든 되돌릴 수 있어 갈색, 삭제만 빨간색
                    EditorActionRow(
                        title: isInUse ? "보관함으로 옮기기" : "카테고리 삭제",
                        systemImage: isInUse ? "archivebox" : "trash",
                        tint: isInUse ? Theme.accentText : Theme.dangerText
                    ) {
                        isNameFocused = false
                        if !isInUse {
                            Haptics.warning()
                        }
                        isConfirmingDelete = true
                    }
                    .confirmationDialog(deleteTitle, isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                        if isInUse {
                            Button("보관하기") {
                                deleteCategory()
                            }
                        } else {
                            Button("삭제", role: .destructive) {
                                deleteCategory()
                            }
                        }
                        Button("취소", role: .cancel) {}
                    } message: {
                        Text(deleteMessage)
                    }
                }
            }
            Text(actionsFootnote)
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)
        }
    }

    private var actionsFootnote: String {
        if isInUse && isArchived {
            return "이 카테고리로 기록한 내역이 있어서 삭제할 수 없어요"
        }
        if isInUse {
            return "이 카테고리로 기록한 내역이 있어서 삭제할 수 없어요. 보관하면 새 기록에서는 숨겨지고 지난 내역에는 그대로 보여요"
        }
        return "아직 이 카테고리로 기록한 내역이 없어서 지워도 괜찮아요"
    }

    private var deleteTitle: String {
        isInUse ? "이 카테고리를 보관할까요?" : "이 카테고리를 삭제할까요?"
    }

    private var deleteMessage: String {
        isInUse
            ? "보관하면 새 기록에서는 보이지 않아요. 언제든 보관함에서 꺼낼 수 있어요"
            : "삭제한 뒤 바로 되돌릴 수 있어요"
    }

    // MARK: - Loading

    private func loadIfNeeded() {
        guard !didLoad else { return }
        load()
        didLoad = true
    }

    private func load() {
        if let id = categoryID {
            guard let category = store.category(id) else {
                isMissing = true
                return
            }
            let loaded = EditorCategoryDraft(category: category)
            draft = loaded
            baseline = loaded
        } else {
            var new = EditorCategoryDraft()
            new.symbol = kind == .expense ? "cart.fill" : "banknote.fill"
            new.color = firstUnusedColor
            draft = new
            baseline = new
        }
    }

    /// 같은 종류의 다른 카테고리가 아직 쓰지 않은 첫 번째 색 (모두 쓰였으면 파랑)
    private var firstUnusedColor: PaletteColor {
        let used = Set(store.categories(for: kind).map { $0.color })
        return PaletteColor.allCases.first { !used.contains($0) } ?? .blue
    }

    // MARK: - Saving

    private func buildCategory(isArchived archived: Bool) -> LedgerCategory {
        let original = originalCategory
        return LedgerCategory(
            id: original?.id ?? UUID(),
            kind: resolvedKind,
            name: trimmedName,
            symbol: draft.symbol,
            color: draft.color,
            sortOrder: original?.sortOrder ?? 0,
            isArchived: archived
        )
    }

    private func save() {
        guard canSave, !isClosing else { return }
        isNameFocused = false
        // 바꾼 것이 없으면 조용히 닫는다
        if isEditMode && draft == baseline {
            isClosing = true
            dismiss()
            return
        }
        let category = buildCategory(isArchived: isArchived)
        isClosing = true
        store.save(category)
        onSaved?(category.id)
        Haptics.success()
        store.showToast(isEditMode ? "저장했어요" : "카테고리를 추가했어요", systemImage: "checkmark.circle.fill")
        dismiss()
    }

    private func unarchive() {
        guard !isClosing, let id = categoryID else { return }
        isNameFocused = false
        isClosing = true
        if canSave {
            // 고치던 이름·색·아이콘도 함께 저장한다
            store.save(buildCategory(isArchived: false))
        } else {
            // 이름을 지운 채로 누르면 고친 내용은 버리고 보관만 푼다
            store.setArchived(false, category: id)
        }
        onSaved?(id)
        Haptics.success()
        store.showToast("보관함에서 꺼냈어요", systemImage: "tray.and.arrow.up")
        dismiss()
    }

    private func deleteCategory() {
        guard let id = categoryID else { return }
        isClosing = true
        store.deleteCategory(id)
        dismiss()
    }
}

// MARK: - Draft

private struct EditorCategoryDraft: Equatable {
    var name: String = ""
    var symbol: String = "cart.fill"
    var color: PaletteColor = .blue
}

private extension EditorCategoryDraft {
    init(category: LedgerCategory) {
        self.init()
        name = category.name
        symbol = category.symbol
        color = category.color
    }
}
