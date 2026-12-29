import SwiftUI

/// 지출/수입 기록·수정 화면 (토스 송금 화면처럼 큰 금액 + 아래 키패드).
///
/// - 새로 기록: 금액만 적는 화면이 먼저 열리고, "다음"을 누르면 숫자판이 내려가며 내용·카테고리·결제수단이 나온다.
/// - 금액을 누르면 언제든 금액만 적는 화면으로 돌아간다 (숫자판이 다른 카드를 가리지 않게).
/// - 수정: 복사해서 새로 기록, (할부) 남은 할부 한 번에 갚기, 삭제.
/// - 고정 지출·수입으로 자동 기록된 건은 안내와 "고정 지출 보기"(수입이면 "고정 수입 보기")를 보여 준다.
/// - 일정에 연결한 지출이면 날짜 아래에 그 일정이 한 줄 나온다. 누르면 일정을 보거나 연결을 풀 수 있다.
struct TransactionEditorView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var mode: TransactionEditorMode
    @State private var draft = EditorTxDraft()
    @State private var baseline = EditorTxDraft()
    @State private var didLoad = false
    /// 새로 적을 때 최근에 쓴 결제수단을 골라 두었는지
    @State private var didPickMethod = false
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
        // 새로 적는 창은 처음부터 금액 화면으로 그린다. 빈 화면을 먼저 그렸다가 바꾸면 창이 한 박자 늦게 올라온다
        guard case .create(let kind, let date) = mode else { return }
        let new = EditorTxDraft(kind: kind, day: date)
        self._draft = State(initialValue: new)
        self._baseline = State(initialValue: new)
        self._isKeypadVisible = State(initialValue: true)
        self._didLoad = State(initialValue: true)
        #if DEBUG
        // 화면 캡처용: 금액을 적고 "다음"까지 누른 모습
        if ScreenshotMode.scene == .expenseNext {
            var typed = new
            typed.amount = 12_000
            self._draft = State(initialValue: typed)
            self._isKeypadVisible = State(initialValue: false)
        }
        #endif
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
        .toastOverlay(bottomPadding: 84, isHidden: isClosing)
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

    /// 처음부터 새로 적는 중인지 (수정·복사가 아닌)
    private var isCreateMode: Bool {
        if case .create = mode { return true }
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
            // 위쪽 막대는 이 높이 밖을 누르면 받지 않는다. 눌리는 자리 44pt 를 여기서 확보한다
            .frame(minHeight: 44)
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
                        .padding(.top, isKeypadVisible ? EditorAmountStep.topPadding : 0)
                    if !isKeypadVisible {
                        fields
                            .transition(EditorAmountStep.fieldsTransition)
                    }
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.top, 4)
                .padding(.bottom, 24)
                .background {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture {
                            focusedField = nil
                        }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: mode) { _, _ in
                withAnimation(Motion.settle) {
                    proxy.scrollTo(EditorTxAnchor.top, anchor: .top)
                }
            }
        }
        .background(EditorAmountStep.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomBar
        }
        .onChange(of: focusedField) { _, newValue in
            if newValue != nil {
                hideKeypad()
            }
        }
    }

    /// 금액 다음에 적는 것들
    private var fields: some View {
        VStack(alignment: .leading, spacing: Theme.cardSpacing) {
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
    }

    // MARK: - Amount

    private var amountHeader: some View {
        EditorAmountHeader(
            label: EditorDefaults.amountQuestion(kind: draft.kind, day: selectedDay, today: store.today),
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
                    .font(.headline)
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
                            .font(.callout)
                            .foregroundStyle(Theme.textTertiary)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("내용 지우기")
                    // 보이는 ✕ 가 아래 글자들의 오른쪽 끝과 줄이 맞게
                    .padding(.trailing, -14)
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
        .animation(Motion.settle, value: showsInstallment)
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
                    .transition(.dropIn)
                }
                if let event = linkedEvent {
                    linkedEventRow(event)
                        .transition(.opacity)
                }
                // "고정 지출로 등록" 스위치는 뺐다 (사용자 요청 2026-12-07).
                // 고정 지출·수입은 가계부 "고정 지출·수입" → 관리에서 날짜를 골라 등록한다.
                InsetHairline()
                memoField
            }
            .padding(.horizontal, Theme.cardPadding)
            .padding(.vertical, 6)
        }
        .animation(Motion.settle, value: isFutureDate)
        .animation(Motion.settle, value: linkedEvent)
    }

    /// 이 지출을 쓴 일정. 연결한 지출을 고칠 때만 있다 (연결하는 일은 일정 창에서 한다)
    private var linkedEvent: EventOccurrence? {
        guard draft.kind == .expense, let id = editingID else { return nil }
        return store.linkedOccurrence(for: id)
    }

    private func linkedEventRow(_ event: EventOccurrence) -> some View {
        let title = EditorDefaults.trimmed(event.title)
        let shownTitle = title.isEmpty ? "제목 없는 일정" : title
        return VStack(spacing: 0) {
            InsetHairline()
            Menu {
                Button {
                    hideKeypad()
                    focusedField = nil
                    nestedSheet = AppRouter.detailSheet(for: event)
                } label: {
                    Label("일정 보기", systemImage: "calendar")
                }
                Button {
                    unlinkEvent()
                } label: {
                    Label("연결 풀기", systemImage: "xmark.circle")
                }
            } label: {
                linkedEventLabel(title: shownTitle, color: event.color.color)
            }
            .menuStyle(.button)
            .buttonStyle(RowPressButtonStyle())
            .accessibilityLabel("연결한 일정, " + shownTitle)
            .accessibilityHint("두 번 탭하면 일정을 보거나 연결을 풀 수 있어요")
        }
    }

    private func linkedEventLabel(title: String, color: Color) -> some View {
        HStack(spacing: 7) {
            Text("연결한 일정")
                .font(.callout)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .layoutPriority(1)
            Spacer(minLength: 8)
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(title)
                .font(.callout)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Image(systemName: "chevron.up.chevron.down")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 50)
        .contentShape(Rectangle())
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
            .frame(minHeight: 50)
        }
    }

    private var dateTitle: some View {
        Text("날짜")
            .font(.callout)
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
            .tint(Theme.accentText)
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

    private var memoField: some View {
        VStack(alignment: .leading, spacing: 8) {
            EditorFieldLabel("메모")
            TextField("남기고 싶은 말을 적어 보세요", text: $draft.note, axis: .vertical)
                .font(.callout)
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
            EditorActionRow(title: "삭제", systemImage: "trash", tint: Theme.dangerText) {
                hideKeypad()
                Haptics.warning()
                isConfirmingDelete = true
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
                // 새로 적을 때는 이어서 내용·카테고리를 고르므로 "다음"
                confirmTitle: isCreateMode ? "다음" : "확인",
                isConfirmEnabled: draft.amount > 0,
                onExceed: handleExceed,
                onConfirm: hideKeypad
            )
            .transition(.move(edge: .bottom))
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
        Lab.mark("editor appears")
        guard !didLoad else {
            pickRecentMethod()
            return
        }
        load(mode)
        didLoad = true
    }

    /// 새로 적는 지출은 최근에 쓴 결제수단을 미리 골라 둔다. 창을 열 때 한 번만 한다 (직접 뺀 것을 되살리지 않게)
    private func pickRecentMethod() {
        guard isCreateMode, !didPickMethod else { return }
        didPickMethod = true
        guard draft.kind == .expense, let id = EditorDefaults.recentPaymentMethodID(in: store) else { return }
        draft.paymentMethodID = id
        baseline.paymentMethodID = id
    }

    private func load(_ mode: TransactionEditorMode) {
        switch mode {
        case .create:
            // `init` 에서 채웠다
            break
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

    // MARK: - Actions

    private func showKeypad() {
        focusedField = nil
        guard !isKeypadVisible else { return }
        withAnimation(Motion.settle) {
            isKeypadVisible = true
        }
    }

    private func hideKeypad() {
        guard isKeypadVisible else { return }
        LabStacks.watch("next", seconds: 2)
        withAnimation(Motion.settle) {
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

    /// 추천을 누르면 내용·카테고리·결제수단만 채운다. 금액은 건드리지 않는다
    private func apply(_ template: TransactionTemplate) {
        hideKeypad()
        focusedField = nil
        withAnimation(Motion.settle) {
            if !template.title.isEmpty {
                draft.title = template.title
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
        withAnimation(Motion.settle) {
            mode = .duplicate(id: id)
            draft = copy
            baseline = copy
        }
        Haptics.lightImpact()
    }

    /// 연결만 푼다. 되돌리기 안내는 저장소가 띄운다
    private func unlinkEvent() {
        guard let id = editingID else { return }
        hideKeypad()
        store.link(id, to: nil)
        Haptics.selection()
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
        Lab.mark("save tap")
        LabStacks.watch("save")
        guard draft.amount > 0 else {
            showKeypad()
            withAnimation(.linear(duration: 0.4)) {
                shakeCount += 1
            }
            Haptics.warning()
            return
        }
        // 바꾼 것이 없으면 조용히 닫는다
        if isEditMode && draft == baseline {
            isClosing = true
            dismiss()
            return
        }
        let message = isEditMode
            ? "저장했어요"
            : EditorDefaults.savedMessage(kind: draft.kind, day: selectedDay, today: store.today)
        let record = buildRecord()
        let toastReceipt = isEditMode ? nil : receipt(for: record)
        isClosing = true
        Haptics.success()
        EditorClosing.close(dismiss) { [store] in
            Lab.mark("save begin")
            Lab.time("save store") { store.save(record) }
            store.showToast(message, systemImage: "checkmark.circle.fill", receipt: toastReceipt)
            Lab.mark("save end")
        }
        Lab.mark("save closing")
    }

    /// 새로 적은 내역은 영수증으로 확인해 준다
    private func receipt(for record: TransactionRecord) -> ToastReceipt {
        let title = record.title.isEmpty
            ? (store.category(record.categoryID)?.name ?? record.kind.displayName)
            : record.title
        return ToastReceipt(title: title, amount: record.amount, kind: record.kind)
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
            eventLink: original?.eventLink,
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
    var note: String = ""
}

private extension EditorTxDraft {
    /// 새로 적기: 고른 날 + 지금 시각 (같은 날 기록끼리 입력한 순서대로 보이게)
    init(kind: TransactionKind, day date: Date) {
        self.init()
        self.kind = kind
        self.date = CalendarMath.combine(day: DayKey(date: date, calendar: .app), timeOf: Date(), calendar: .app)
    }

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

/// 추천 칩: 자주 쓴 이름. 누르면 내용과 그때 쓴 카테고리·결제수단을 채운다 (금액은 보이지도 채우지도 않는다).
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
        return ChipButton(EditorDefaults.shortened(item.title, limit: 12)) {
            LedgerIcon(title: item.title, category: category, kind: item.kind, size: 24)
        } action: {
            onSelect(item)
        }
        .accessibilityLabel(item.title)
        .accessibilityHint("두 번 탭하면 내용을 채워요")
    }
}
