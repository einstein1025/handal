import SwiftUI

/// 지출/수입 기록·수정 화면 (토스 송금 화면처럼 큰 금액 + 아래 키패드).
///
/// - 새로 기록: 위쪽 지출/수입 선택, 금액 키패드가 바로 열린다.
/// - 수정: 복사해서 새로 기록, (할부) 남은 할부 한 번에 갚기, 삭제.
/// - 고정 지출·수입으로 자동 기록된 건은 안내와 "고정 지출 보기"(수입이면 "고정 수입 보기")를 보여 준다.
struct TransactionEditorView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var mode: TransactionEditorMode
    @State private var draft = EditorTxDraft()
    @State private var baseline = EditorTxDraft()
    @State private var didLoad = false
    @State private var isMissing = false
    @State private var isClosing = false

    @State private var isKeypadVisible = false
    @FocusState private var focusedField: EditorTxField?
    @State private var shakeCount = 0
    @State private var limitToken = 0
    @State private var showsLimitWarning = false

    @State private var nestedSheet: AppSheet?
    @State private var isConfirmingDelete = false
    @State private var isConfirmingPayoff = false

    init(mode: TransactionEditorMode) {
        self._mode = State(initialValue: mode)
    }

    var body: some View {
        NavigationStack {
            content
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        principalTitle
                    }
                }
                .editorDiscardGuard(isDirty: isDirty) {
                    dismiss()
                }
                .sheet(item: $nestedSheet) { sheet in
                    AppSheetView(sheet: sheet)
                }
        }
        .toastOverlay(bottomPadding: 84)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .onAppear(perform: loadIfNeeded)
    }

    // MARK: - Mode

    private var editingID: UUID? {
        if case .edit(let id) = mode { return id }
        return nil
    }

    private var isEditMode: Bool { editingID != nil }

    private var isDuplicateMode: Bool {
        if case .duplicate = mode { return true }
        return false
    }

    /// 저장된 원래 내역 (수정 모드에서만)
    private var originalRecord: TransactionRecord? {
        guard let id = editingID else { return nil }
        return store.transaction(id)
    }

    private var isRecordMissing: Bool {
        if isClosing { return false }
        if isMissing { return true }
        guard didLoad, let id = editingID else { return false }
        return store.transaction(id) == nil
    }

    private var isDirty: Bool {
        didLoad && !isClosing && !isRecordMissing && draft != baseline
    }

    /// 반복 내역에서 자동으로 기록된 건이면 그 규칙
    private var linkedRule: RecurringRule? {
        guard let record = originalRecord else { return nil }
        return store.rule(record.recurringRuleID)
    }

    private var canRepeat: Bool { !isEditMode }

    // MARK: - Toolbar

    @ViewBuilder
    private var principalTitle: some View {
        if isEditMode || isRecordMissing {
            Text(isRecordMissing ? "내역" : "내역 수정")
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
        } else {
            SegmentedPicker(selection: kindBinding, options: TransactionKind.allCases, trackColor: Theme.track) { kind in
                kind.displayName
            }
            .frame(width: 176)
        }
    }

    private var kindBinding: Binding<TransactionKind> {
        Binding(
            get: { draft.kind },
            set: { newKind in
                guard newKind != draft.kind else { return }
                draft.kind = newKind
                if let id = draft.categoryID, store.category(id)?.kind != newKind {
                    draft.categoryID = nil
                }
                if newKind == .expense && draft.paymentMethodID == nil {
                    draft.paymentMethodID = EditorDefaults.recentPaymentMethodID(in: store)
                }
            }
        )
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if isRecordMissing {
            missingView
        } else if didLoad {
            form
        } else {
            Theme.background
                .ignoresSafeArea()
        }
    }

    private var missingView: some View {
        EmptyStateView(
            symbol: "doc.text.magnifyingglass",
            title: "내역을 찾을 수 없어요",
            message: "이미 삭제된 내역이에요",
            actionTitle: "닫기"
        ) {
            dismiss()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
    }

    private var form: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.cardSpacing) {
                    amountHeader
                        .id(EditorTxAnchor.top)
                    notices
                    titleCard
                    EditorCategorySection(kind: draft.kind, selection: $draft.categoryID, onInteract: hideKeypad)
                    if draft.kind == .expense {
                        paymentCard
                    }
                    detailsCard
                    if isEditMode {
                        payoffNotice
                        actionsCard
                    }
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.top, 4)
                .padding(.bottom, 24)
                .background {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture {
                            hideKeypad()
                            focusedField = nil
                        }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: mode) { _, _ in
                withAnimation(Theme.snappy) {
                    proxy.scrollTo(EditorTxAnchor.top, anchor: .top)
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomBar
        }
        .onChange(of: focusedField) { _, newValue in
            if newValue != nil {
                hideKeypad()
            }
        }
    }

    // MARK: - Amount

    private var amountHeader: some View {
        EditorAmountHeader(
            label: draft.kind == .expense ? "얼마를 썼나요?" : "얼마가 들어왔나요?",
            amount: draft.amount,
            kind: draft.kind,
            isActive: isKeypadVisible,
            shakeCount: shakeCount,
            warning: showsLimitWarning ? EditorDefaults.limitMessage : nil,
            detail: amountDetail
        ) {
            showKeypad()
        }
        .padding(.horizontal, 4)
    }

    private var amountDetail: String? {
        guard showsInstallment, draft.installmentMonths >= 2, draft.amount > 0 else { return nil }
        let portions = InstallmentCalculator.schedule(for: installmentPreviewRecord, calendar: store.calendar)
        guard let first = portions.first, let last = portions.last else { return nil }
        // 끝전이 1회차에 붙어 회차마다 금액이 다를 때만 "약"
        let prefix = first.amount == last.amount ? "매달 " : "매달 약 "
        return String(clampedMonths) + "개월 할부 · " + prefix + WonFormat.full(last.amount)
    }

    private var installmentPreviewRecord: TransactionRecord {
        TransactionRecord(
            kind: .expense,
            amount: draft.amount,
            date: draft.date,
            installment: Installment(
                months: clampedMonths,
                isInterestFree: draft.isInterestFree,
                totalFee: draft.isInterestFree ? 0 : draft.installmentFee
            )
        )
    }

    private var clampedMonths: Int {
        min(max(draft.installmentMonths, Installment.monthsRange.lowerBound), Installment.monthsRange.upperBound)
    }

    // MARK: - Notices

    @ViewBuilder
    private var notices: some View {
        if isDuplicateMode {
            NoticeCallout(
                "복사한 내용으로 새로 기록해요. 날짜는 오늘로 바꿨어요",
                systemImage: "doc.on.doc.fill",
                tone: .accent
            )
        }
        if let rule = linkedRule {
            // 회색 바탕 위라 neutral(회색) 상자는 라이트 모드에서 보이지 않는다 → accent
            NoticeCallout(
                rule.kind.fixedNameWithRo + " 자동 기록됐어요. 여기서 고치면 이번 기록만 바뀌어요",
                systemImage: "repeat",
                tone: .accent,
                actionTitle: rule.kind.fixedName + " 보기"
            ) {
                hideKeypad()
                nestedSheet = .recurring(.edit(id: rule.id))
            }
        }
    }

    // MARK: - Title

    private var titleCard: some View {
        Card(spacing: 12) {
            EditorFieldLabel("내용")
            // 여러 줄이 되어도 지우기(✕) 버튼은 첫 줄 옆에 둔다
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                // 길게 쓰면 옆으로 밀리지 않고 아래로 늘어나 전체가 보인다 (줄바꿈은 넣지 않는다)
                TextField(titlePlaceholder, text: $draft.title, axis: .vertical)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1...3)
                    .focused($focusedField, equals: .title)
                    .submitLabel(.done)
                    .onSubmit {
                        focusedField = nil
                    }
                    .editorSingleLineText($draft.title) {
                        focusedField = nil
                    }
                if !draft.title.isEmpty {
                    Button {
                        draft.title = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.body)
                            .foregroundStyle(Theme.textTertiary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("내용 지우기")
                }
            }
            .frame(minHeight: 44)
            if !isEditMode {
                EditorTxSuggestionRow(kind: draft.kind, query: draft.title, onSelect: apply)
                    .equatable()
            }
        }
    }

    private var titlePlaceholder: String {
        draft.kind == .expense ? "예: 스타벅스" : "예: 월급"
    }

    // MARK: - Payment

    private var selectedMethod: PaymentMethod? {
        store.paymentMethod(draft.paymentMethodID)
    }

    private var showsInstallment: Bool {
        guard draft.kind == .expense, selectedMethod?.kind == .credit else { return false }
        if canRepeat && draft.repeatsMonthly { return false }
        if linkedRule != nil && draft.installmentMonths < 2 { return false }
        return true
    }

    private var paymentCard: some View {
        Card(padding: 0, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                CardHeader(title: "결제수단")
                    .padding(.horizontal, Theme.cardPadding)
                EditorPaymentChipsRow(selection: $draft.paymentMethodID, onInteract: hideKeypad)
                if showsInstallment {
                    InsetHairline(leadingInset: Theme.cardPadding, trailingInset: Theme.cardPadding)
                        .padding(.vertical, 4)
                    EditorInstallmentSection(
                        amount: draft.amount,
                        purchaseDate: draft.date,
                        months: $draft.installmentMonths,
                        isInterestFree: $draft.isInterestFree,
                        fee: $draft.installmentFee,
                        onInteract: hideKeypad
                    )
                    .transition(.opacity)
                }
            }
            .padding(.vertical, Theme.cardPadding)
        }
        .animation(Theme.quick, value: showsInstallment)
    }

    // MARK: - Details

    private var detailsCard: some View {
        Card(padding: 0, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                dateRow
                if isFutureDate {
                    NoticeCallout(
                        "아직 오지 않은 날이라 그날까지는 '예정'으로 보여요",
                        systemImage: "clock",
                        tone: .neutral
                    )
                    .padding(.bottom, 12)
                }
                if canRepeat {
                    InsetHairline()
                    EditorToggleRow(title: draft.kind.fixedNameWithRo + " 등록", caption: repeatCaption, isOn: repeatBinding)
                }
                InsetHairline()
                memoField
            }
            .padding(.horizontal, Theme.cardPadding)
            .padding(.vertical, 6)
        }
        .animation(Theme.quick, value: isFutureDate)
    }

    private var selectedDay: DayKey {
        DayKey(date: draft.date, calendar: store.calendar)
    }

    private var isFutureDate: Bool {
        selectedDay > store.today
    }

    /// 아주 큰 글자에서는 날짜 선택이 카드 밖으로 넘치지 않게 세로로 쌓는다
    @ViewBuilder
    private var dateRow: some View {
        if dynamicTypeSize >= .accessibility1 {
            VStack(alignment: .leading, spacing: 10) {
                dateTitle
                quickDayChips
                datePicker
            }
            .padding(.vertical, 14)
        } else {
            HStack(spacing: 8) {
                dateTitle
                Spacer(minLength: 4)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) {
                        quickDayChips
                        datePicker
                    }
                    datePicker
                }
            }
            .frame(minHeight: 56)
        }
    }

    private var dateTitle: some View {
        Text("날짜")
            .font(.body)
            .foregroundStyle(Theme.textPrimary)
            .lineLimit(1)
            .fixedSize()
    }

    private var quickDayChips: some View {
        let today = store.today
        let yesterday = today.adding(days: -1, calendar: store.calendar)
        return HStack(spacing: 6) {
            ChipButton("어제", isSelected: selectedDay == yesterday) {
                setDay(yesterday)
            }
            ChipButton("오늘", isSelected: selectedDay == today) {
                setDay(today)
            }
        }
    }

    private var datePicker: some View {
        DatePicker("날짜", selection: dateBinding, displayedComponents: .date)
            .labelsHidden()
            .datePickerStyle(.compact)
            .environment(\.locale, Locale(identifier: "ko_KR"))
            .tint(Theme.accent)
            .fixedSize()
    }

    /// 날짜만 바꾸고 시각은 그대로 둔다 (같은 날 기록의 순서를 지키려고)
    private var dateBinding: Binding<Date> {
        Binding(
            get: { draft.date },
            set: { newValue in
                let day = DayKey(date: newValue, calendar: store.calendar)
                draft.date = CalendarMath.combine(day: day, timeOf: draft.date, calendar: store.calendar)
            }
        )
    }

    private var repeatCaption: String {
        let day = store.calendar.component(.day, from: draft.date)
        if draft.repeatsMonthly {
            let base = "매달 " + String(day) + "일에 자동으로 기록돼요"
            return day >= 29 ? base + ". 짧은 달엔 말일에 기록해요" : base
        }
        switch draft.kind {
        case .expense:
            return "구독료·월세처럼 매달 나가는 돈이면 켜 두세요"
        case .income:
            return "월급·용돈처럼 매달 들어오는 돈이면 켜 두세요"
        }
    }

    private var repeatBinding: Binding<Bool> {
        Binding(
            get: { draft.repeatsMonthly },
            set: { newValue in
                hideKeypad()
                withAnimation(Theme.quick) {
                    draft.repeatsMonthly = newValue
                }
            }
        )
    }

    private var memoField: some View {
        VStack(alignment: .leading, spacing: 8) {
            EditorFieldLabel("메모")
            TextField("남기고 싶은 말을 적어 보세요", text: $draft.note, axis: .vertical)
                .font(.body)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1...4)
                .focused($focusedField, equals: .memo)
        }
        .padding(.vertical, 14)
    }

    // MARK: - Edit actions

    private var payoffState: EditorTxPayoffState? {
        guard let record = originalRecord, record.isInstallment, let installment = record.installment else { return nil }
        if let paidOff = installment.paidOffMonth {
            return .paidOff(paidOff)
        }
        let current = store.currentMonth
        let purchaseMonth = MonthKey(date: record.date, calendar: store.calendar)
        guard purchaseMonth <= current else { return nil }
        let rounds = InstallmentCalculator.remainingRounds(for: record, after: current, calendar: store.calendar)
        guard rounds > 0 else { return nil }
        let amount = InstallmentCalculator.remainingAmount(for: record, after: current, calendar: store.calendar)
        return .payable(rounds: rounds, amount: amount)
    }

    @ViewBuilder
    private var payoffNotice: some View {
        if case .paidOff(let month)? = payoffState, let id = editingID {
            NoticeCallout(
                DateText.monthTitle(month) + "에 남은 할부를 한 번에 갚았어요",
                systemImage: "checkmark.seal.fill",
                tone: .success,
                actionTitle: "갚기 취소"
            ) {
                store.cancelInstallmentPayoff(id)
                store.showToast("할부를 다시 회차별로 나눴어요", systemImage: "arrow.uturn.backward")
                Haptics.selection()
            }
        }
    }

    private var actionsCard: some View {
        Card(padding: 8, spacing: 0) {
            EditorActionRow(title: "복사해서 새로 기록", systemImage: "doc.on.doc") {
                duplicateInPlace()
            }
            if case .payable? = payoffState {
                InsetHairline(leadingInset: 48)
                EditorActionRow(title: "남은 할부 한 번에 갚기", systemImage: "checkmark.circle") {
                    hideKeypad()
                    isConfirmingPayoff = true
                }
                .confirmationDialog("남은 할부를 한 번에 갚을까요?", isPresented: $isConfirmingPayoff, titleVisibility: .visible) {
                    Button("한 번에 갚기") {
                        payOff()
                    }
                    Button("취소", role: .cancel) {}
                } message: {
                    Text(payoffMessage)
                }
            }
            InsetHairline(leadingInset: 48)
            EditorActionRow(title: "삭제", systemImage: "trash", tint: Theme.danger) {
                hideKeypad()
                Haptics.warning()
                isConfirmingDelete = true
            }
        }
        .confirmationDialog("이 내역을 삭제할까요?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("삭제", role: .destructive) {
                deleteRecord()
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text(deleteMessage)
        }
    }

    private var payoffMessage: String {
        guard case .payable(let rounds, let amount)? = payoffState else {
            return "남은 회차를 이번 달에 모두 낸 걸로 기록해요"
        }
        return "남은 " + String(rounds) + "회차 " + WonFormat.full(amount) + "을 "
            + DateText.monthShort(store.currentMonth) + "에 모두 낸 걸로 기록해요. 다음 달부터는 할부가 나가지 않아요"
    }

    private var deleteMessage: String {
        if let rule = linkedRule {
            let name = rule.kind.fixedName
            return name + "의 이번 회차만 삭제해요. 다른 달 기록과 " + name + " 설정은 그대로예요"
        }
        if originalRecord?.isInstallment == true {
            return "할부 전체 회차가 함께 삭제돼요. 삭제한 뒤 바로 되돌릴 수 있어요"
        }
        return "삭제한 뒤 바로 되돌릴 수 있어요"
    }

    // MARK: - Bottom bar

    @ViewBuilder
    private var bottomBar: some View {
        if isKeypadVisible {
            EditorKeypadPanel(
                amount: $draft.amount,
                maxAmount: EditorDefaults.maxAmount,
                quickAmounts: draft.kind == .income ? EditorDefaults.incomeQuickAmounts : EditorDefaults.expenseQuickAmounts,
                confirmTitle: "확인",
                onExceed: handleExceed,
                onConfirm: hideKeypad
            )
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if draft.amount > 0 {
            EditorSaveBar(title: "저장", isEnabled: true, action: save)
                .transition(.opacity)
        } else {
            // 비활성 버튼 대신 다음 할 일을 알려 주는 보조 버튼 (막다른 곳이 없게)
            EditorSaveBar(title: "금액 입력하기", isEnabled: true, isProminent: false, action: showKeypad)
                .transition(.opacity)
        }
    }

    // MARK: - Loading

    private func loadIfNeeded() {
        guard !didLoad else { return }
        load(mode)
        didLoad = true
    }

    private func load(_ mode: TransactionEditorMode) {
        switch mode {
        case .create(let kind, let date):
            var new = EditorTxDraft()
            new.kind = kind
            new.date = initialDate(from: date)
            if kind == .expense {
                new.paymentMethodID = EditorDefaults.recentPaymentMethodID(in: store)
            }
            draft = new
            baseline = new
            isKeypadVisible = true
        case .edit(let id):
            guard let record = store.transaction(id) else {
                isMissing = true
                return
            }
            let loaded = EditorTxDraft(record: record)
            draft = loaded
            baseline = loaded
            isKeypadVisible = false
        case .duplicate(let id):
            guard let record = store.transaction(id) else {
                isMissing = true
                return
            }
            var copy = EditorTxDraft(record: record)
            copy.date = Date()
            draft = copy
            baseline = copy
            isKeypadVisible = false
        }
    }

    /// 고른 날 + 지금 시각 (같은 날 기록끼리 입력한 순서대로 보이게)
    private func initialDate(from date: Date) -> Date {
        let day = DayKey(date: date, calendar: store.calendar)
        return CalendarMath.combine(day: day, timeOf: Date(), calendar: store.calendar)
    }

    // MARK: - Actions

    private func showKeypad() {
        focusedField = nil
        guard !isKeypadVisible else { return }
        withAnimation(Theme.snappy) {
            isKeypadVisible = true
        }
    }

    private func hideKeypad() {
        guard isKeypadVisible else { return }
        withAnimation(Theme.snappy) {
            isKeypadVisible = false
        }
    }

    private func handleExceed() {
        withAnimation(.linear(duration: 0.4)) {
            shakeCount += 1
        }
        withAnimation(Theme.quick) {
            showsLimitWarning = true
        }
        limitToken += 1
        let token = limitToken
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if token == limitToken {
                withAnimation(Theme.quick) {
                    showsLimitWarning = false
                }
            }
        }
    }

    private func setDay(_ day: DayKey) {
        hideKeypad()
        withAnimation(Theme.quick) {
            draft.date = CalendarMath.combine(day: day, timeOf: draft.date, calendar: store.calendar)
        }
    }

    private func apply(_ template: TransactionTemplate) {
        hideKeypad()
        focusedField = nil
        withAnimation(Theme.quick) {
            if !template.title.isEmpty {
                draft.title = template.title
            }
            if template.amount > 0 {
                draft.amount = min(template.amount, EditorDefaults.maxAmount)
            }
            if let categoryID = template.categoryID {
                draft.categoryID = categoryID
            }
            if draft.kind == .expense, let methodID = template.paymentMethodID {
                draft.paymentMethodID = methodID
            }
        }
        Haptics.selection()
    }

    private func duplicateInPlace() {
        guard let id = editingID else { return }
        hideKeypad()
        focusedField = nil
        var copy = draft
        copy.date = Date()
        copy.repeatsMonthly = false
        withAnimation(Theme.snappy) {
            mode = .duplicate(id: id)
            draft = copy
            baseline = copy
        }
        Haptics.lightImpact()
    }

    private func payOff() {
        guard let id = editingID else { return }
        store.payOffInstallment(id, in: store.currentMonth)
        Haptics.success()
    }

    private func deleteRecord() {
        guard let id = editingID else { return }
        isClosing = true
        store.deleteTransaction(id)
        dismiss()
    }

    private func save() {
        guard !isClosing else { return }
        guard draft.amount > 0 else {
            showKeypad()
            withAnimation(.linear(duration: 0.4)) {
                shakeCount += 1
            }
            Haptics.warning()
            return
        }
        let record = buildRecord()
        isClosing = true
        if canRepeat && draft.repeatsMonthly {
            let rule = buildRule(for: record)
            store.save(record, creatingRule: rule)
            store.showToast("저장했어요. 매달 " + String(rule.dayOfMonth) + "일에 기록할게요", systemImage: "repeat")
        } else {
            store.save(record)
            store.showToast("저장했어요", systemImage: "checkmark.circle.fill")
        }
        Haptics.success()
        dismiss()
    }

    // MARK: - Building

    private func buildRecord() -> TransactionRecord {
        let original = originalRecord
        let now = Date()
        let isExpense = draft.kind == .expense
        return TransactionRecord(
            id: original?.id ?? UUID(),
            kind: draft.kind,
            amount: min(max(draft.amount, 0), EditorDefaults.maxAmount),
            title: EditorDefaults.trimmed(draft.title),
            date: draft.date,
            categoryID: validCategoryID,
            paymentMethodID: isExpense ? validPaymentMethodID : nil,
            installment: installmentValue(original: original),
            recurringRuleID: original?.recurringRuleID,
            recurringMonth: original?.recurringMonth,
            note: EditorDefaults.trimmed(draft.note),
            createdAt: original?.createdAt ?? now,
            updatedAt: now
        )
    }

    private var validCategoryID: UUID? {
        guard let id = draft.categoryID, let category = store.category(id), category.kind == draft.kind else { return nil }
        return id
    }

    private var validPaymentMethodID: UUID? {
        guard let id = draft.paymentMethodID, store.paymentMethod(id) != nil else { return nil }
        return id
    }

    private func installmentValue(original: TransactionRecord?) -> Installment? {
        guard showsInstallment, draft.installmentMonths >= 2 else { return nil }
        let fee = draft.isInterestFree ? 0 : max(0, draft.installmentFee)
        return Installment(
            months: clampedMonths,
            isInterestFree: draft.isInterestFree,
            totalFee: fee,
            paidOffMonth: original?.installment?.paidOffMonth
        )
    }

    private func buildRule(for record: TransactionRecord) -> RecurringRule {
        let day = store.calendar.component(.day, from: record.date)
        let month = MonthKey(date: record.date, calendar: store.calendar)
        var title = record.title
        if title.isEmpty {
            title = store.category(record.categoryID)?.name ?? record.kind.displayName
        }
        return RecurringRule(
            kind: record.kind,
            title: title,
            amount: record.amount,
            categoryID: record.categoryID,
            paymentMethodID: record.paymentMethodID,
            dayOfMonth: min(max(day, 1), 31),
            startMonth: month
        )
    }
}

// MARK: - Draft

/// 편집 중인 값 (저장하기 전까지는 저장소에 반영하지 않는다)
private struct EditorTxDraft: Equatable {
    var kind: TransactionKind = .expense
    var amount: Won = 0
    var title: String = ""
    var date: Date = Date()
    var categoryID: UUID? = nil
    var paymentMethodID: UUID? = nil
    /// 1 = 일시불
    var installmentMonths: Int = 1
    var isInterestFree: Bool = true
    var installmentFee: Won = 0
    var repeatsMonthly: Bool = false
    var note: String = ""
}

private extension EditorTxDraft {
    init(record: TransactionRecord) {
        self.init()
        kind = record.kind
        amount = record.amount
        title = record.title
        date = record.date
        categoryID = record.categoryID
        paymentMethodID = record.paymentMethodID
        if record.isInstallment, let installment = record.installment {
            installmentMonths = installment.months
            isInterestFree = installment.isInterestFree
            installmentFee = installment.totalFee
        }
        note = record.note
    }
}

private enum EditorTxField: Hashable {
    case title
    case memo
}

private enum EditorTxAnchor: Hashable {
    case top
}

private enum EditorTxPayoffState {
    case payable(rounds: Int, amount: Won)
    case paidOff(MonthKey)
}

// MARK: - Suggestions

/// "내용" 아래 추천 칩: 자주 쓴 (내용, 금액, 카테고리, 결제수단). 누르면 한 번에 채운다.
/// 금액을 누를 때마다 다시 계산하지 않도록 종류와 검색어가 바뀔 때만 새로 그린다.
private struct EditorTxSuggestionRow: View, Equatable {
    @Environment(AppStore.self) private var store

    let kind: TransactionKind
    let query: String
    let onSelect: (TransactionTemplate) -> Void

    nonisolated static func == (lhs: EditorTxSuggestionRow, rhs: EditorTxSuggestionRow) -> Bool {
        lhs.kind == rhs.kind && lhs.query == rhs.query
    }

    var body: some View {
        let items = store.suggestions(kind: kind, matching: EditorDefaults.trimmed(query), limit: 8)
        if !items.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(items) { item in
                        chip(item)
                    }
                }
                .padding(.horizontal, Theme.cardPadding)
            }
            .padding(.horizontal, -Theme.cardPadding)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }

    private func chip(_ item: TransactionTemplate) -> some View {
        let category = store.category(item.categoryID)
        return ChipButton(label(for: item, category: category)) {
            CategoryIcon(category: category, kind: item.kind, size: 22)
        } action: {
            onSelect(item)
        }
        .accessibilityLabel(accessibilityText(for: item, category: category))
        .accessibilityHint("두 번 탭하면 내용과 금액을 채워요")
    }

    private func label(for item: TransactionTemplate, category: LedgerCategory?) -> String {
        let name = EditorDefaults.trimmed(item.title)
        let title = name.isEmpty ? (category?.name ?? item.kind.displayName) : name
        return EditorDefaults.shortened(title, limit: 10) + " " + WonFormat.full(item.amount)
    }

    private func accessibilityText(for item: TransactionTemplate, category: LedgerCategory?) -> String {
        let name = EditorDefaults.trimmed(item.title)
        let title = name.isEmpty ? (category?.name ?? item.kind.displayName) : name
        return title + ", " + WonFormat.full(item.amount)
    }
}
