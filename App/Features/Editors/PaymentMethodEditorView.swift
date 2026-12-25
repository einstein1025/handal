import SwiftUI

/// 결제수단(카드) 추가·수정 화면. 맨 위에 실제 카드처럼 보이는 미리보기가 입력에 따라 바로 바뀐다.
///
/// - 카드: 이름(12자), 신용/체크, 카드 그림(단색이면 색), 끝 4자리(선택), 전월 실적 목표(선택), 메모.
/// - 현금: 메모만 바꿀 수 있다 (그림은 늘 지폐).
/// - 수정할 때: 보관함으로 옮기기/꺼내기, 쓰지 않는 카드만 삭제.
///
/// - Parameters:
///   - methodID: nil 이면 새 카드
///   - onSaved: 저장한 뒤 그 결제수단의 ID 로 불린다 (편집 화면에서 "카드 추가" 후 바로 선택할 때)
struct PaymentMethodEditorView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let methodID: UUID?
    private let onSaved: ((UUID) -> Void)?

    @State private var draft = EditorMethodDraft()
    @State private var baseline = EditorMethodDraft()
    @State private var didLoad = false
    @State private var isMissing = false
    @State private var isClosing = false

    @FocusState private var focusedField: EditorMethodField?
    @State private var isEditingTarget = false
    @State private var isConfirmingDelete = false

    private static let nameLimit = 12

    init(methodID: UUID?, onSaved: ((UUID) -> Void)? = nil) {
        self.methodID = methodID
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(navigationTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    // 숫자 키패드·메모에는 리턴으로 닫는 키가 없어서 키보드 위에 "완료"를 둔다
                    ToolbarItemGroup(placement: .keyboard) {
                        if focusedField == .digits || focusedField == .memo {
                            Spacer()
                            Button("완료") {
                                focusedField = nil
                            }
                            .fontWeight(.semibold)
                        }
                    }
                }
                .editorDiscardGuard(isDirty: isDirty) {
                    dismiss()
                }
                .sheet(isPresented: $isEditingTarget) {
                    AmountInputSheet(
                        title: "전월 실적 목표",
                        message: "카드 혜택을 받으려면 한 달에 얼마를 써야 하나요? 0원으로 두면 목표 없이 써요",
                        initialAmount: draft.monthlyTarget,
                        confirmTitle: "확인",
                        allowsZero: true,
                        quickAmounts: [100_000, 300_000, 500_000, 1_000_000]
                    ) { amount in
                        draft.monthlyTarget = amount
                    }
                    .shellSecurityCurtain()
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

    private var isEditMode: Bool { methodID != nil }

    private var originalMethod: PaymentMethod? {
        store.paymentMethod(methodID)
    }

    private var isCash: Bool {
        originalMethod?.isCash ?? false
    }

    private var isRecordMissing: Bool {
        if isClosing { return false }
        if isMissing { return true }
        guard didLoad, methodID != nil else { return false }
        return originalMethod == nil
    }

    private var isDirty: Bool {
        didLoad && !isClosing && !isRecordMissing && draft != baseline
    }

    private var navigationTitle: String {
        if !isEditMode { return "새 카드" }
        return isCash ? "현금" : "카드 수정"
    }

    private var saveTitle: String {
        isEditMode ? "저장" : "카드 추가"
    }

    private var canSave: Bool {
        didLoad && (isCash || !EditorDefaults.trimmed(draft.name).isEmpty)
    }

    private var isDuplicateName: Bool {
        let name = EditorDefaults.trimmed(draft.name).lowercased()
        guard !name.isEmpty, !isCash else { return false }
        return store.allPaymentMethods.contains { method in
            method.id != methodID && EditorDefaults.trimmed(method.name).lowercased() == name
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if isRecordMissing {
            EmptyStateView(
                symbol: "creditcard",
                title: "결제수단을 찾을 수 없어요",
                message: "이미 삭제된 결제수단이에요",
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
                if isCash {
                    NoticeCallout("현금은 이름과 그림을 바꿀 수 없어요. 메모만 고칠 수 있어요", systemImage: "banknote.fill", tone: .accent)
                } else {
                    nameCard
                    kindCard
                    artCard
                }
                if !isCash {
                    detailsCard
                    if isEditMode {
                        performanceCard
                    }
                }
                memoCard
                if isEditMode && !isCash {
                    actionsCard
                }
            }
            .padding(.horizontal, Theme.screenPadding)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // 숫자·메모를 쓰는 동안에는 키보드 위에 "완료"가 있으므로 버튼을 두 겹으로 쌓지 않는다
            if focusedField != .digits && focusedField != .memo {
                EditorSaveBar(title: saveTitle, isEnabled: canSave, action: save)
            }
        }
    }

    // MARK: - Preview

    /// 왼쪽에 카드, 오른쪽에 이름·종류·끝 4자리. 아래에서 고치는 대로 바로 바뀐다.
    private var preview: some View {
        let name = EditorDefaults.trimmed(draft.name)
        let kind: PaymentKind = isCash ? .cash : draft.kind
        return HStack(spacing: 20) {
            PaymentCardFace(
                name: name,
                kind: kind,
                color: draft.color,
                art: draft.art,
                isArchived: originalMethod?.isArchived ?? false
            )
            .frame(width: 108)
            VStack(alignment: .leading, spacing: 4) {
                Text(name.isEmpty ? "새 카드" : name)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(name.isEmpty ? Theme.textTertiary : Theme.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if !isCash {
                    Text(draft.lastDigits.isEmpty ? kind.displayName : kind.displayName + " · 끝 " + draft.lastDigits)
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(Theme.textSecondary)
                        .shrinksOnlyIfNeeded(0.8)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(previewAccessibilityText)
    }

    private var previewAccessibilityText: String {
        let name = EditorDefaults.trimmed(draft.name)
        var parts: [String] = ["카드 미리보기"]
        parts.append(name.isEmpty ? (isCash ? PaymentKind.cash.displayName : draft.kind.displayName) : name)
        if !isCash {
            parts.append(draft.kind.displayName)
        }
        if !isCash {
            parts.append(draft.color.displayName + " " + draft.art.displayName + " 무늬")
        }
        return parts.joined(separator: ", ")
    }

    // MARK: - Name

    private var nameCard: some View {
        Card(spacing: 12) {
            EditorFieldLabel("카드 이름", trailing: String(draft.name.count) + "/" + String(Self.nameLimit))
            TextField("예: 신한 Deep Dream", text: nameBinding)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .focused($focusedField, equals: .name)
                .submitLabel(.done)
                .onSubmit {
                    focusedField = nil
                }
                .frame(minHeight: 44)
            if isDuplicateName {
                Label("같은 이름의 결제수단이 이미 있어요", systemImage: "exclamationmark.circle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.warningText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !isEditMode && !availableBrands.isEmpty {
                brandChips
            }
        }
    }

    private var nameBinding: Binding<String> {
        Binding(
            get: { draft.name },
            set: { newValue in
                draft.name = newValue.count > Self.nameLimit ? String(newValue.prefix(Self.nameLimit)) : newValue
            }
        )
    }

    /// 이미 같은 이름이 있는 카드사는 빼고 보여 준다
    private var availableBrands: [EditorCardBrand] {
        let existing = Set(store.allPaymentMethods.map { EditorDefaults.trimmed($0.name).lowercased() })
        return EditorCardBrand.all.filter { !existing.contains($0.name.lowercased()) }
    }

    private var brandChips: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("자주 쓰는 카드사")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(availableBrands) { brand in
                        ChipButton(brand.name, isSelected: EditorDefaults.trimmed(draft.name) == brand.name) {
                            Circle()
                                .fill(brand.color.color)
                                .frame(width: 10, height: 10)
                        } action: {
                            applyBrand(brand)
                        }
                    }
                }
                .padding(.horizontal, Theme.cardPadding)
            }
            .padding(.horizontal, -Theme.cardPadding)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }

    private func applyBrand(_ brand: EditorCardBrand) {
        focusedField = nil
        withAnimation(Theme.snappy) {
            draft.name = brand.name
            draft.color = brand.color
            draft.art = CardArt.suggested(for: brand.color, used: usedArts)
            // 인터넷은행 카드는 대부분 체크카드라 종류도 함께 맞춰 준다
            if let kind = brand.suggestedKind {
                draft.kind = kind
            }
        }
    }

    // MARK: - Kind

    private var kindCard: some View {
        Card(spacing: 12) {
            CardHeader(title: "종류")
            SegmentedPicker(selection: $draft.kind, options: [PaymentKind.credit, PaymentKind.debit]) { kind in
                kind.displayName
            }
            Text(kindCaption)
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var kindCaption: String {
        draft.kind == .debit
            ? "통장에서 바로 빠져나가는 카드예요"
            : "할부를 기록할 수 있고, 다음 달에 한꺼번에 결제되는 카드예요"
    }

    // MARK: - Style

    private var artCard: some View {
        Card(spacing: 12) {
            CardHeader(title: "카드 꾸미기")
            CardStylePicker(
                art: $draft.art,
                color: $draft.color,
                name: EditorDefaults.trimmed(draft.name),
                inset: Theme.cardPadding
            )
            .padding(.horizontal, -Theme.cardPadding)
        }
    }

    // MARK: - Details

    private var detailsCard: some View {
        Card(padding: 0, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                digitsRow
                InsetHairline()
                targetRow
            }
            .padding(.horizontal, Theme.cardPadding)
            .padding(.vertical, 4)
        }
    }

    private var digitsRow: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text("카드 끝 4자리")
                    .font(.body)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text("같은 카드사 카드끼리 구분할 때 좋아요")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            TextField("선택", text: digitsBinding)
                .font(.body.monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .focused($focusedField, equals: .digits)
                .frame(width: 72)
                .frame(minHeight: 44)
                .accessibilityLabel("카드 끝 4자리")
        }
        .padding(.vertical, 10)
    }

    private var digitsBinding: Binding<String> {
        Binding(
            get: { draft.lastDigits },
            set: { newValue in
                let digits = newValue.filter { $0.isASCII && $0.isNumber }
                draft.lastDigits = String(digits.prefix(4))
            }
        )
    }

    private var targetRow: some View {
        Button {
            focusedField = nil
            isEditingTarget = true
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("전월 실적 목표")
                        .font(.body)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    Text("혜택을 받는 데 필요한 한 달 사용 금액")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Text(draft.monthlyTarget > 0 ? WonFormat.full(draft.monthlyTarget) : "없음")
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(draft.monthlyTarget > 0 ? Theme.textPrimary : Theme.textTertiary)
                    .shrinksOnlyIfNeeded(0.7)
                    .layoutPriority(1)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.textTertiary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 10)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("전월 실적 목표")
        .accessibilityValue(draft.monthlyTarget > 0 ? WonFormat.full(draft.monthlyTarget) : "없음")
        .accessibilityHint("두 번 탭하면 금액을 정해요")
    }

    // MARK: - Performance

    @ViewBuilder
    private var performanceCard: some View {
        if let performance = livePerformance, draft.monthlyTarget > 0 {
            Card(spacing: 12) {
                CardHeader(
                    title: "이번 달 실적",
                    trailingText: WonFormat.percent(min(performance.progress, 9.99))
                )
                ProgressBar(
                    progress: min(max(performance.progress, 0), 1),
                    tint: performance.remainingToTarget == 0 ? Theme.success : Theme.accentStrong
                )
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(WonFormat.full(performance.amount))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                        .shrinksOnlyIfNeeded(0.7)
                        .layoutPriority(1)
                    Spacer(minLength: 8)
                    Text(performanceMessage(performance))
                        .font(.footnote)
                        .foregroundStyle(performance.remainingToTarget == 0 ? Theme.successText : Theme.textSecondary)
                        .shrinksOnlyIfNeeded(0.75)
                }
            }
        }
    }

    /// 아직 저장하지 않은 목표 금액으로 계산한 이번 달 실적
    private var livePerformance: CardPerformance? {
        guard var method = originalMethod else { return nil }
        method.monthlyTarget = draft.monthlyTarget > 0 ? draft.monthlyTarget : nil
        return store.cardPerformance(for: method, in: store.currentMonth)
    }

    private func performanceMessage(_ performance: CardPerformance) -> String {
        if performance.remainingToTarget == 0 {
            return "목표를 채웠어요"
        }
        return "목표까지 " + WonFormat.full(performance.remainingToTarget) + " 남았어요"
    }

    // MARK: - Memo

    private var memoCard: some View {
        Card(spacing: 8) {
            EditorFieldLabel("메모")
            TextField(memoPlaceholder, text: $draft.memo, axis: .vertical)
                .font(.body)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1...5)
                .focused($focusedField, equals: .memo)
        }
    }

    private var memoPlaceholder: String {
        isCash ? "예: 비상금 봉투" : "예: 교통비 10% 할인, 연회비 1만 원"
    }

    // MARK: - Actions

    private var isInUse: Bool {
        guard let id = methodID else { return false }
        return store.isPaymentMethodInUse(id)
    }

    private var actionsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Card(padding: 8, spacing: 0) {
                if originalMethod?.isArchived == true {
                    EditorActionRow(title: "보관함에서 꺼내기", systemImage: "tray.and.arrow.up") {
                        setArchived(false)
                    }
                } else {
                    EditorActionRow(title: "보관함으로 옮기기", systemImage: "archivebox") {
                        setArchived(true)
                    }
                }
                if !isInUse {
                    InsetHairline(leadingInset: 48)
                    EditorActionRow(title: "카드 삭제", systemImage: "trash", tint: Theme.danger) {
                        focusedField = nil
                        Haptics.warning()
                        isConfirmingDelete = true
                    }
                    .confirmationDialog("이 카드를 삭제할까요?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                        Button("카드 삭제", role: .destructive) {
                            deleteMethod()
                        }
                        Button("취소", role: .cancel) {}
                    } message: {
                        Text("삭제한 뒤 바로 되돌릴 수 있어요")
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
        if isInUse {
            return "이 카드로 기록한 내역이 있어서 삭제할 수 없어요. 보관하면 새 기록에서는 숨겨지고 지난 내역에는 그대로 보여요"
        }
        return "보관하면 새 기록에서는 숨겨지고 지난 내역에는 그대로 보여요"
    }

    // MARK: - Loading

    private func loadIfNeeded() {
        guard !didLoad else { return }
        load()
        didLoad = true
    }

    private func load() {
        if let id = methodID {
            guard let method = store.paymentMethod(id) else {
                isMissing = true
                return
            }
            let loaded = EditorMethodDraft(method: method)
            draft = loaded
            baseline = loaded
        } else {
            var new = EditorMethodDraft()
            new.color = firstUnusedColor
            new.art = CardArt.suggested(for: new.color, used: usedArts)
            draft = new
            baseline = new
        }
    }

    /// 다른 카드가 아직 쓰지 않은 첫 번째 색 (모두 쓰였으면 파랑)
    private var firstUnusedColor: PaletteColor {
        let used = Set(store.activePaymentMethods.filter { !$0.isCash }.map { $0.color })
        return PaletteColor.allCases.first { !used.contains($0) } ?? .blue
    }

    /// 다른 카드가 이미 쓰는 무늬
    private var usedArts: Set<CardArt> {
        Set(store.activePaymentMethods.filter { !$0.isCash && $0.id != methodID }.map { $0.shownArt })
    }

    // MARK: - Saving

    private func buildMethod() -> PaymentMethod {
        let original = originalMethod
        let cash = isCash
        return PaymentMethod(
            id: original?.id ?? UUID(),
            name: cash ? (original?.name ?? PaymentKind.cash.displayName) : EditorDefaults.trimmed(draft.name),
            kind: cash ? .cash : draft.kind,
            color: draft.color,
            art: cash ? original?.art : draft.art,
            lastDigits: cash ? "" : draft.lastDigits,
            monthlyTarget: (cash || draft.monthlyTarget <= 0) ? nil : draft.monthlyTarget,
            memo: EditorDefaults.trimmed(draft.memo),
            isArchived: original?.isArchived ?? false,
            sortOrder: original?.sortOrder ?? 0,
            createdAt: original?.createdAt ?? Date()
        )
    }

    private func save() {
        guard canSave, !isClosing else { return }
        focusedField = nil
        // 바꾼 것이 없으면 조용히 닫는다
        if isEditMode && draft == baseline {
            isClosing = true
            dismiss()
            return
        }
        let method = buildMethod()
        isClosing = true
        store.save(method)
        onSaved?(method.id)
        Haptics.success()
        store.showToast(isEditMode ? "저장했어요" : "카드를 추가했어요", systemImage: "checkmark.circle.fill")
        dismiss()
    }

    private func setArchived(_ archived: Bool) {
        guard let id = methodID, !isClosing else { return }
        focusedField = nil
        isClosing = true
        let appStore = store
        if canSave {
            // 고치던 내용(색·메모 등)도 함께 저장한다
            var method = buildMethod()
            method.isArchived = archived
            appStore.save(method)
        } else {
            // 이름을 지운 채로 누르면 고친 내용은 버리고 보관 상태만 바꾼다
            appStore.setArchived(archived, paymentMethod: id)
        }
        Haptics.success()
        appStore.showToast(
            archived ? "보관함으로 옮겼어요" : "보관함에서 꺼냈어요",
            systemImage: archived ? "archivebox" : "tray.and.arrow.up",
            undo: {
                appStore.setArchived(!archived, paymentMethod: id)
            }
        )
        dismiss()
    }

    private func deleteMethod() {
        guard let id = methodID else { return }
        isClosing = true
        store.deletePaymentMethod(id)
        dismiss()
    }
}

// MARK: - Draft

private struct EditorMethodDraft: Equatable {
    var name: String = ""
    var kind: PaymentKind = .credit
    var color: PaletteColor = .blue
    var art: CardArt = .tiles
    var lastDigits: String = ""
    /// 0 = 목표 없음
    var monthlyTarget: Won = 0
    var memo: String = ""
}

private extension EditorMethodDraft {
    init(method: PaymentMethod) {
        self.init()
        name = method.name
        kind = method.isCash ? .credit : method.kind
        color = method.color
        art = method.shownArt
        lastDigits = method.lastDigits
        monthlyTarget = max(0, method.monthlyTarget ?? 0)
        memo = method.memo
    }
}

private enum EditorMethodField: Hashable {
    case name
    case digits
    case memo
}

/// 새 카드를 만들 때 이름·색(·종류)을 한 번에 채우는 카드사 목록
private struct EditorCardBrand: Identifiable {
    let name: String
    let color: PaletteColor
    /// nil 이면 지금 고른 종류를 그대로 둔다
    let suggestedKind: PaymentKind?

    init(name: String, color: PaletteColor, suggestedKind: PaymentKind? = nil) {
        self.name = name
        self.color = color
        self.suggestedKind = suggestedKind
    }

    var id: String { name }

    static let all: [EditorCardBrand] = [
        EditorCardBrand(name: "국민카드", color: .yellow),
        EditorCardBrand(name: "신한카드", color: .blue),
        EditorCardBrand(name: "삼성카드", color: .indigo),
        EditorCardBrand(name: "현대카드", color: .gray),
        EditorCardBrand(name: "롯데카드", color: .red),
        EditorCardBrand(name: "우리카드", color: .cyan),
        EditorCardBrand(name: "하나카드", color: .teal),
        EditorCardBrand(name: "농협카드", color: .green),
        EditorCardBrand(name: "BC카드", color: .pink),
        EditorCardBrand(name: "카카오뱅크", color: .yellow, suggestedKind: .debit),
        EditorCardBrand(name: "토스뱅크", color: .blue, suggestedKind: .debit),
    ]
}
