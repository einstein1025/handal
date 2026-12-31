import SwiftUI

/// 결제수단 관리 (설정 → 결제수단).
/// 신용카드 / 체크카드 / 현금 / 보관함 구역. 카드마다 이번 달 쓴 돈과 실적 진행을 보여 준다.
/// 순서 편집(종류 안에서), 추가·수정은 PaymentMethodEditorView 시트, 밀어서 보관·삭제.
/// 기록에 쓴 카드는 지울 수 없으므로 이유를 알려 주고 보관함으로 옮기기를 권한다.
struct PaymentMethodsView: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router

    @State private var editMode: EditMode = .inactive
    @State private var sheet: ManageMethodSheet? = nil
    /// 지워도 되는 카드 (삭제 확인 중)
    @State private var deleteCandidate: PaymentMethod? = nil
    /// 기록에 쓴 카드 (지울 수 없다는 안내 중)
    @State private var inUseCandidate: PaymentMethod? = nil

    var body: some View {
        List {
            Group {
                if store.activeCards.isEmpty {
                    emptySection
                }
                cardSection(kind: .credit)
                cardSection(kind: .debit)
                if !store.activeCards.isEmpty {
                    addSection
                }
                cashSection
                archivedSection
            }
            .listRowBackground(Theme.card)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .tint(Theme.accentText)
        .environment(\.editMode, $editMode)
        .navigationTitle("결제수단")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            toolbarContent
        }
        .shellClosesLocalSheets {
            sheet = nil
            deleteCandidate = nil
            inUseCandidate = nil
        }
        .sheet(item: $sheet) { target in
            PaymentMethodEditorView(methodID: target.methodID)
                .manageSheetChrome(store: store, router: router)
        }
        .alert(
            "기록에 쓴 카드는 지울 수 없어요",
            isPresented: inUseAlertBinding,
            presenting: inUseCandidate
        ) { method in
            if method.isArchived {
                Button("확인", role: .cancel) {}
            } else {
                Button("보관함으로 옮기기") {
                    archive(method)
                }
                Button("취소", role: .cancel) {}
            }
        } message: { method in
            Text(inUseMessage(for: method))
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
                sheet = ManageMethodSheet.create
            } label: {
                Image(systemName: "plus")
            }
            .disabled(editMode.isEditing)
            .accessibilityLabel("카드 추가")
        }
    }

    private var canReorder: Bool {
        store.paymentMethods(kind: .credit).count > 1 || store.paymentMethods(kind: .debit).count > 1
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

    private var emptySection: some View {
        Section {
            EmptyStateView(
                symbol: "creditcard",
                title: "아직 등록한 카드가 없어요",
                message: "카드를 등록하면 카드별로 얼마나 썼는지, 실적은 얼마나 채웠는지 알려 드려요",
                isCompact: true,
                actionTitle: "카드 추가하기"
            ) {
                sheet = ManageMethodSheet.create
            }
        }
    }

    /// 카드 목록 바로 아래 "카드 추가" 줄 (오른쪽 위 + 버튼과 같은 동작)
    private var addSection: some View {
        Section {
            Button {
                sheet = ManageMethodSheet.create
            } label: {
                ManageAddRowLabel("카드 추가", iconWidth: 27, spacing: 14)
            }
            .disabled(editMode.isEditing)
        }
    }

    @ViewBuilder
    private func cardSection(kind: PaymentKind) -> some View {
        let methods = store.paymentMethods(kind: kind)
        if !methods.isEmpty {
            Section {
                ForEach(methods) { method in
                    methodRow(method)
                }
                .onMove { source, destination in
                    store.movePaymentMethods(kind: kind, fromOffsets: source, toOffset: destination)
                }
            } header: {
                Text(kind.displayName)
            } footer: {
                if kind == .credit && methods.contains(where: { ($0.monthlyTarget ?? 0) > 0 }) {
                    Text("할부는 산 달에 전체 금액을 실적에 넣고, 다음 달부터는 넣지 않아요.")
                }
            }
        }
    }

    @ViewBuilder
    private var cashSection: some View {
        let cash = store.paymentMethods(kind: .cash)
        if !cash.isEmpty {
            Section {
                ForEach(cash) { method in
                    methodRow(method)
                }
            } header: {
                Text(PaymentKind.cash.displayName)
            }
        }
    }

    @ViewBuilder
    private var archivedSection: some View {
        let archived = store.archivedPaymentMethods
        if !archived.isEmpty {
            Section {
                ForEach(archived) { method in
                    methodRow(method)
                }
            } header: {
                Text("보관함")
            } footer: {
                Text("보관한 카드는 새로 기록할 때 보이지 않아요. 지난 내역에는 그대로 남아 있어요.")
            }
        }
    }

    // MARK: - Row

    private func methodRow(_ method: PaymentMethod) -> some View {
        Button {
            sheet = ManageMethodSheet.edit(method.id)
        } label: {
            ManagePaymentMethodRow(
                method: method,
                usage: usage(for: method),
                performance: performance(for: method),
                monthName: DateText.monthShort(store.currentMonth)
            )
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !method.isCash {
                // 확인 창을 띄우므로 destructive role 은 쓰지 않는다 (행이 먼저 사라지는 애니메이션 방지)
                Button {
                    requestDelete(method)
                } label: {
                    Label("삭제", systemImage: "trash")
                }
                .tint(Theme.danger)
                if method.isArchived {
                    Button {
                        unarchive(method)
                    } label: {
                        Label("꺼내기", systemImage: "tray.and.arrow.up")
                    }
                    .tint(Theme.accentDeep)
                } else {
                    Button {
                        archive(method)
                    } label: {
                        Label("보관", systemImage: "archivebox")
                    }
                    .tint(Theme.warning)
                }
            }
        }
        // 확인 창은 밀었던 그 줄에 붙인다
        .confirmationDialog(
            "카드를 삭제할까요?",
            isPresented: deleteDialogBinding(for: method),
            titleVisibility: .visible
        ) {
            Button("삭제", role: .destructive) {
                delete(method)
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text("아직 기록에 쓰지 않은 카드라 바로 지울 수 있어요.")
        }
    }

    private func usage(for method: PaymentMethod) -> MonthLedger.PaymentMethodTotal? {
        store.ledger(for: store.currentMonth).expenseByPaymentMethod.first { $0.paymentMethodID == method.id }
    }

    private func performance(for method: PaymentMethod) -> CardPerformance? {
        guard !method.isCash, (method.monthlyTarget ?? 0) > 0 else { return nil }
        return store.cardPerformance(for: method, in: store.currentMonth)
    }

    // MARK: - Actions

    private func requestDelete(_ method: PaymentMethod) {
        Haptics.warning()
        if store.isPaymentMethodInUse(method.id) {
            inUseCandidate = method
        } else {
            deleteCandidate = method
        }
    }

    private func delete(_ method: PaymentMethod) {
        let appStore = store
        withAnimation(Theme.snappy) {
            _ = appStore.deletePaymentMethod(method.id)
        }
    }

    private func archive(_ method: PaymentMethod) {
        let appStore = store
        let id = method.id
        withAnimation(Theme.snappy) {
            appStore.setArchived(true, paymentMethod: id)
        }
        Haptics.selection()
        appStore.showToast("보관함으로 옮겼어요", systemImage: "archivebox", undo: {
            appStore.setArchived(false, paymentMethod: id)
        })
    }

    private func unarchive(_ method: PaymentMethod) {
        let appStore = store
        let id = method.id
        withAnimation(Theme.snappy) {
            appStore.setArchived(false, paymentMethod: id)
        }
        Haptics.selection()
        appStore.showToast("보관함에서 꺼냈어요", systemImage: "tray.and.arrow.up", undo: {
            appStore.setArchived(true, paymentMethod: id)
        })
    }

    private func inUseMessage(for method: PaymentMethod) -> String {
        if method.isArchived {
            return "이 카드로 기록한 내역이나 고정 지출·수입이 있어서 보관함에 남겨 둘게요."
        }
        return "이 카드로 기록한 내역이나 고정 지출·수입이 있어요. 보관함으로 옮기면 새로 기록할 때만 숨기고, 지난 내역은 그대로 남겨요."
    }

    // MARK: - Dialog bindings

    private func deleteDialogBinding(for method: PaymentMethod) -> Binding<Bool> {
        Binding(
            get: { deleteCandidate?.id == method.id },
            set: { isPresented in
                if !isPresented && deleteCandidate?.id == method.id {
                    deleteCandidate = nil
                }
            }
        )
    }

    private var inUseAlertBinding: Binding<Bool> {
        Binding(
            get: { inUseCandidate != nil },
            set: { isPresented in
                if !isPresented {
                    inUseCandidate = nil
                }
            }
        )
    }
}

// MARK: - Sheet target

private struct ManageMethodSheet: Identifiable {
    let id: String
    /// nil = 새 카드
    let methodID: UUID?

    static var create: ManageMethodSheet {
        ManageMethodSheet(id: "new", methodID: nil)
    }

    static func edit(_ methodID: UUID) -> ManageMethodSheet {
        ManageMethodSheet(id: methodID.uuidString, methodID: methodID)
    }
}

// MARK: - Row content

/// 결제수단 한 줄:
/// [카드] 국민카드 노리2                  152,300원
///        끝 1234 · 실적까지 45,000원 남았어요
///        ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
/// 끝 4자리는 둘째 줄로 내려서 카드 이름(최대 12자)이 첫 줄을 넉넉하게 쓰게 한다.
private struct ManagePaymentMethodRow: View {
    let method: PaymentMethod
    let usage: MonthLedger.PaymentMethodTotal?
    let performance: CardPerformance?
    let monthName: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 14) {
            PaymentMethodIcon(method: method, size: 42)
            VStack(alignment: .leading, spacing: 4) {
                titleLine
                Text(detailLine)
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(detailColor)
                    .shrinksOnlyIfNeeded(0.8)
                if let performance, performance.hasTarget {
                    ProgressBar(
                        progress: performance.progress,
                        tint: performance.isAchieved ? Theme.success : Theme.accentStrong,
                        height: 4
                    )
                    .padding(.top, 2)
                    .accessibilityLabel("실적 달성률")
                }
            }
        }
        .opacity(method.isArchived ? 0.7 : 1)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var titleLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(displayName)
                .font(.callout.weight(.medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .truncationMode(.tail)
                .fixedSize(horizontal: false, vertical: true)
            if method.isArchived {
                TagLabel(method.kind.shortName)
            }
            Spacer(minLength: 8)
            // 금액은 줄이지 않는다 (실적 막대가 있는 줄에서 금액만 작아 보이던 문제). 이름이 두 줄로 내려간다.
            // 손쉬운 사용의 아주 큰 글자에서는 줄 밖으로 넘치지 않게 다시 줄어들 수 있게 둔다
            AmountText(
                spent,
                size: Theme.rowAmountSize,
                weight: .semibold,
                color: amountColor,
                minimumScale: dynamicTypeSize.isAccessibilitySize ? 0.6 : 1
            )
            .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: true)
            .layoutPriority(1)
        }
    }

    /// "끝 1234 · 12월에 5번 썼어요" (끝자리가 없으면 안내만)
    private var detailLine: String {
        guard !digits.isEmpty else { return detailText }
        return "끝 " + digits + " · " + detailText
    }

    private var displayName: String {
        let trimmed = method.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? method.kind.displayName : trimmed
    }

    private var digits: String {
        String(method.lastDigits.filter { $0.isNumber }.suffix(4))
    }

    private var spent: Won { usage?.amount ?? 0 }

    private var amountColor: Color? {
        spent > 0 ? nil : Theme.textTertiary
    }

    private var detailText: String {
        if let performance, performance.hasTarget {
            if performance.isAchieved {
                return monthName + " 실적을 채웠어요"
            }
            return "실적까지 " + WonFormat.full(performance.remainingToTarget) + " 남았어요"
        }
        let count = usage?.count ?? 0
        if count > 0 {
            return monthName + "에 " + String(count) + "번 썼어요"
        }
        if method.isArchived {
            return "새로 기록할 때는 보이지 않아요"
        }
        return monthName + "엔 아직 안 썼어요"
    }

    private var detailColor: Color {
        if let performance, performance.isAchieved {
            return Theme.successText
        }
        return Theme.textSecondary
    }
}
