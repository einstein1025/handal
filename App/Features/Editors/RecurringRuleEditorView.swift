import SwiftUI

/// 반복 내역(고정 지출·고정 수입) 추가·수정 화면.
///
/// - 금액은 거래 편집 화면과 같은 큰 숫자 + 아래 키패드.
/// - 매달 며칠(1–31), 시작 월(이번 달 / 다음 달 / 직접), 종료 월(선택), 하루 전 알림, 사용 중.
/// - 저장하면 날짜가 지난 달은 바로 기록된다. 이미 기록된 내역은 바뀌지 않는다.
struct RecurringRuleEditorView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let mode: RecurringEditorMode

    @State private var draft = EditorRuleDraft()
    @State private var baseline = EditorRuleDraft()
    @State private var didLoad = false
    @State private var isMissing = false
    @State private var isClosing = false

    @State private var isKeypadVisible = false
    @FocusState private var focusedField: EditorRuleField?
    @State private var shakeCount = 0
    @State private var limitToken = 0
    @State private var showsLimitWarning = false

    @State private var isCustomStart = false
    @State private var isConfirmingDelete = false

    private let dayColumns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

    init(mode: RecurringEditorMode) {
        self.mode = mode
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

    private var originalRule: RecurringRule? {
        guard let id = editingID else { return nil }
        return store.rule(id)
    }

    private var isRecordMissing: Bool {
        if isClosing { return false }
        if isMissing { return true }
        guard didLoad, let id = editingID else { return false }
        return store.rule(id) == nil
    }

    private var isDirty: Bool {
        didLoad && !isClosing && !isRecordMissing && draft != baseline
    }

    private var currentMonth: MonthKey { store.currentMonth }

    // MARK: - Toolbar

    @ViewBuilder
    private var principalTitle: some View {
        if isEditMode || isRecordMissing {
            Text(isRecordMissing ? RecurringRule.groupName : draft.kind.fixedName + " 수정")
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
        } else {
            SegmentedPicker(selection: kindBinding, options: TransactionKind.allCases, trackColor: Theme.track) { kind in
                kind == .expense ? "고정 지출" : "고정 수입"
            }
            .frame(width: 208)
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
            }
        )
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if isRecordMissing {
            EmptyStateView(
                symbol: "repeat",
                title: RecurringRule.groupName + "을 찾을 수 없어요",
                message: "이미 삭제된 항목이에요",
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
                amountHeader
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
            titleCard
            EditorCategorySection(kind: draft.kind, selection: $draft.categoryID, onInteract: hideKeypad)
            if draft.kind == .expense {
                paymentCard
            }
            dayCard
            periodCard
            scheduleNotices
            optionsCard
            if isEditMode {
                footnote("이미 기록된 내역은 바뀌지 않아요. 바꾼 내용은 다음 기록부터 적용돼요")
                deleteCard
            }
        }
    }

    // MARK: - Amount

    private var amountHeader: some View {
        EditorAmountHeader(
            label: draft.kind == .expense ? "매달 얼마가 나가나요?" : "매달 얼마가 들어오나요?",
            amount: draft.amount,
            kind: draft.kind,
            isActive: isKeypadVisible,
            shakeCount: shakeCount,
            warning: showsLimitWarning ? EditorDefaults.limitMessage : nil,
            // 새로 적을 때는 날짜를 아직 고르기 전이라 금액만 보여 준다
            detail: isKeypadVisible && !isEditMode ? nil : amountDetail
        ) {
            showKeypad()
        }
        .padding(.horizontal, 4)
    }

    private var amountDetail: String {
        var text = "매달 " + String(draft.dayOfMonth) + "일"
        if isEditMode && !draft.isActive {
            return text + " · 일시정지"
        }
        if let next = nextRecordDay {
            text += " · 다음 기록 " + nextRecordText(next)
        } else if draft.hasEndMonth {
            text += " · 종료됨"
        }
        return text
    }

    /// 다음에 기록될 날. 이번 달 회차가 이미 기록됐으면 저장한 뒤 그 기록이 놓일 날을 본다:
    /// 규칙 날짜를 따라가는 기록이면 새 예정일, 날짜를 손으로 옮긴 기록이면 그 날짜.
    /// 그날이 아직 오지 않았으면 그날이 다음 기록이고, 지났거나 오늘이면 다음 달부터 찾는다.
    private var nextRecordDay: DayKey? {
        let calendar = store.calendar
        let rule = previewRule
        guard let next = RecurringEngine.nextDueDay(for: rule, today: store.now, calendar: calendar) else { return nil }
        guard next.monthKey == currentMonth, let record = currentMonthRecord else { return next }
        let recordDay = RecurringEngine.followsRuleDay(record, previous: originalRule, calendar: calendar)
            ? next
            : DayKey(date: record.date, calendar: calendar)
        if recordDay > store.today { return recordDay }
        let nextMonthStart = currentMonth.next.firstDay(calendar: calendar)
        return RecurringEngine.nextDueDay(for: rule, today: nextMonthStart, calendar: calendar)
    }

    /// 이번 달에 이미 기록된 회차 (편집할 때만)
    private var currentMonthRecord: TransactionRecord? {
        guard let id = editingID else { return nil }
        let month = currentMonth
        return store.data.transactions.first { $0.recurringRuleID == id && $0.recurringMonth == month }
    }

    /// "오늘" / "내일" / "12월 25일"
    private func nextRecordText(_ day: DayKey) -> String {
        let offset = store.today.days(to: day, calendar: store.calendar)
        if offset == 0 { return "오늘" }
        if offset == 1 { return "내일" }
        return DateText.monthDayLong(day)
    }

    // MARK: - Title

    private var titleCard: some View {
        Card(spacing: 12) {
            EditorFieldLabel("이름")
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
                    .accessibilityLabel("이름 지우기")
                    // 보이는 ✕ 가 아래 글자들의 오른쪽 끝과 줄이 맞게
                    .padding(.trailing, -14)
                }
            }
            .frame(minHeight: 44)
        }
    }

    private var titlePlaceholder: String {
        draft.kind == .expense ? "예: 넷플릭스" : "예: 월급"
    }

    // MARK: - Payment

    private var paymentCard: some View {
        Card(padding: 0, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                CardHeader(title: "결제수단")
                    .padding(.horizontal, Theme.cardPadding)
                EditorPaymentChipsRow(selection: $draft.paymentMethodID, onInteract: hideKeypad)
            }
            .padding(.vertical, Theme.cardPadding)
        }
    }

    // MARK: - Day of month

    private var dayCard: some View {
        Card(spacing: 12) {
            CardHeader(title: draft.kind == .expense ? "나가는 날" : "들어오는 날", trailingText: "매달 " + String(draft.dayOfMonth) + "일")
            LazyVGrid(columns: dayColumns, spacing: 2) {
                ForEach(1...31, id: \.self) { day in
                    dayCell(day)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            if draft.dayOfMonth >= 29 {
                Text("31일처럼 없는 날은 짧은 달엔 말일로 기록돼요")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.dropIn)
            }
        }
        .animation(Motion.settle, value: draft.dayOfMonth >= 29)
    }

    private func dayCell(_ day: Int) -> some View {
        let isSelected = draft.dayOfMonth == day
        return Button {
            selectDay(day)
        } label: {
            Text(verbatim: String(day))
                .font(.callout.weight(isSelected ? .bold : .regular))
                .monospacedDigit()
                .foregroundStyle(isSelected ? Theme.textOnAccent : Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    // 고른 날의 동그라미는 가운데에서 톡 커지며 나타난다
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 38, height: 38)
                        .scaleEffect(isSelected || reduceMotion ? 1 : 0.5)
                        .opacity(isSelected ? 1 : 0)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.9))
        .accessibilityLabel("매달 " + String(day) + "일")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Period

    private var periodCard: some View {
        Card(padding: 0, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                startSection
                InsetHairline()
                EditorToggleRow(title: "종료 월 정하기", caption: endCaption, isOn: hasEndBinding)
                if draft.hasEndMonth {
                    MonthSwitcher(month: endMonthBinding, bounds: endBounds)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 8)
                        .transition(.dropIn)
                }
            }
            .padding(.horizontal, Theme.cardPadding)
            .padding(.vertical, 8)
        }
        .animation(Motion.settle, value: draft.hasEndMonth)
        .animation(Motion.settle, value: isCustomStart)
    }

    private var startSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("시작 월")
                    .font(.callout)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(DateText.monthTitle(draft.startMonth))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .shrinksOnlyIfNeeded(0.8)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ChipButton("이번 달", isSelected: !isCustomStart && draft.startMonth == currentMonth) {
                        chooseStart(currentMonth)
                    }
                    ChipButton("다음 달", isSelected: !isCustomStart && draft.startMonth == currentMonth.next) {
                        chooseStart(currentMonth.next)
                    }
                    ChipButton("직접 고르기", systemImage: "calendar", isSelected: isCustomStart) {
                        hideKeypad()
                        isCustomStart = true
                    }
                }
                .padding(.horizontal, Theme.cardPadding)
            }
            .padding(.horizontal, -Theme.cardPadding)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            if isCustomStart {
                MonthSwitcher(month: startMonthBinding, bounds: startBounds)
                    .frame(maxWidth: .infinity)
                    .transition(.dropIn)
            }
        }
        .padding(.vertical, 12)
    }

    private var startBounds: ClosedRange<MonthKey> {
        var lower = currentMonth.adding(months: -24)
        var upper = currentMonth.adding(months: 24)
        if let original = originalRule {
            lower = min(lower, original.startMonth)
            upper = max(upper, original.startMonth)
        }
        lower = min(lower, draft.startMonth)
        upper = max(upper, draft.startMonth)
        return lower...upper
    }

    private var endBounds: ClosedRange<MonthKey> {
        let lower = draft.startMonth
        let upper = max(lower.adding(months: 240), draft.endMonth)
        return lower...upper
    }

    private var startMonthBinding: Binding<MonthKey> {
        Binding(
            get: { draft.startMonth },
            set: { newValue in
                draft.startMonth = newValue
                if draft.endMonth < newValue {
                    draft.endMonth = newValue
                }
            }
        )
    }

    private var endMonthBinding: Binding<MonthKey> {
        Binding(
            get: { max(draft.endMonth, draft.startMonth) },
            set: { newValue in
                draft.endMonth = max(newValue, draft.startMonth)
            }
        )
    }

    private var hasEndBinding: Binding<Bool> {
        Binding(
            get: { draft.hasEndMonth },
            set: { newValue in
                hideKeypad()
                if newValue && draft.endMonth < draft.startMonth {
                    draft.endMonth = draft.startMonth.adding(months: 11)
                }
                draft.hasEndMonth = newValue
            }
        )
    }

    private var endCaption: String {
        if draft.hasEndMonth {
            let end = max(draft.endMonth, draft.startMonth)
            let count = draft.startMonth.months(to: end) + 1
            return DateText.monthTitle(end) + "까지, 모두 " + String(count) + "번 기록해요"
        }
        return "끝나는 달 없이 매달 기록해요"
    }

    /// 카드 아래 회색 설명 (설정 앱의 구역 설명처럼)
    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8)
            .padding(.top, -4)
    }

    // MARK: - Notices

    @ViewBuilder
    private var scheduleNotices: some View {
        if showsBackfillNotice {
            NoticeCallout(
                DateText.monthTitle(draft.startMonth) + "부터 시작하면 지난달 내역도 저장할 때 한꺼번에 기록돼요",
                systemImage: "clock.arrow.circlepath",
                tone: .accent
            )
        } else if showsDuePassedNotice {
            NoticeCallout(
                duePassedMessage,
                systemImage: "clock.badge.checkmark",
                tone: .accent,
                actionTitle: "다음 달부터 시작하기"
            ) {
                chooseStart(currentMonth.next)
            }
        }
    }

    private var duePassedMessage: String {
        if dueDayThisMonth == store.today {
            return "오늘이 " + String(dueDayThisMonth.day) + "일이라, 저장하면 이번 달 내역이 바로 기록돼요"
        }
        return "이번 달 " + String(dueDayThisMonth.day) + "일이 이미 지나서, 저장하면 이번 달 내역이 바로 기록돼요"
    }

    private var startChanged: Bool {
        guard let original = originalRule else { return true }
        return original.startMonth != draft.startMonth
    }

    private var showsBackfillNotice: Bool {
        startChanged && draft.startMonth < currentMonth
    }

    private var dueDayThisMonth: DayKey {
        RecurringEngine.dueDay(for: previewRule, in: currentMonth, calendar: store.calendar)
    }

    private var showsDuePassedNotice: Bool {
        guard !isEditMode, draft.startMonth == currentMonth else { return false }
        return dueDayThisMonth <= store.today
    }

    // MARK: - Options

    private var optionsCard: some View {
        Card(padding: 0, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                EditorToggleRow(
                    title: "하루 전 알림",
                    caption: reminderCaption,
                    // 이 규칙의 알림을 켰는데 설정 탭에서 꺼 두었을 때만 주의 색
                    captionColor: draft.remindDayBefore && !store.settings.sendsRecurringReminders ? Theme.warningText : Theme.textSecondary,
                    isOn: toggleBinding(\.remindDayBefore)
                )
                if isEditMode {
                    InsetHairline()
                    EditorToggleRow(title: "사용 중", caption: activeCaption, isOn: toggleBinding(\.isActive))
                }
                InsetHairline()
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
            .padding(.horizontal, Theme.cardPadding)
            .padding(.vertical, 6)
        }
    }

    private func toggleBinding(_ keyPath: WritableKeyPath<EditorRuleDraft, Bool>) -> Binding<Bool> {
        Binding(
            get: { draft[keyPath: keyPath] },
            set: { newValue in
                hideKeypad()
                draft[keyPath: keyPath] = newValue
            }
        )
    }

    private var reminderCaption: String {
        if draft.remindDayBefore && !store.settings.notificationsEnabled {
            return "설정 탭 > 알림에서 알림 받기를 꺼 두어서 알림이 오지 않아요"
        }
        if draft.remindDayBefore && !store.settings.recurringRemindersEnabled {
            return "설정 탭 > 알림에서 " + RecurringRule.groupName + " 알림을 꺼 두어서 알림이 오지 않아요"
        }
        // 알림은 NotificationPlanner 가 예정일 전날 reminderHour(오후 8시)에 보낸다
        let verb = draft.kind == .expense ? "나가기" : "들어오기"
        return verb + " 전날 " + EditorDefaults.hourText(NotificationPlanner.reminderHour) + "에 알려 드려요"
    }

    private var activeCaption: String {
        if draft.isActive {
            return "끄면 다시 켤 때까지 기록하지 않아요"
        }
        if baseline.isActive {
            return "저장하면 다음 기록부터 멈춰요"
        }
        return "다시 켜면 이번 달부터 기록해요"
    }

    // MARK: - Delete

    private var linkedCount: Int {
        guard let id = editingID else { return 0 }
        return store.data.transactions.filter { $0.recurringRuleID == id }.count
    }

    private var deleteCard: some View {
        Card(padding: 8, spacing: 0) {
            EditorActionRow(title: draft.kind.fixedName + " 삭제", systemImage: "trash", tint: Theme.dangerText) {
                hideKeypad()
                focusedField = nil
                Haptics.warning()
                isConfirmingDelete = true
            }
        }
        .confirmationDialog(draft.kind.fixedName + "을 삭제할까요?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            if linkedCount > 0 {
                Button("기록된 내역도 삭제", role: .destructive) {
                    delete(removeRecorded: true)
                }
                Button(draft.kind.fixedName + "만 삭제", role: .destructive) {
                    delete(removeRecorded: false)
                }
            } else {
                Button("삭제", role: .destructive) {
                    delete(removeRecorded: false)
                }
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text(deleteMessage)
        }
    }

    private var deleteMessage: String {
        let count = linkedCount
        guard count > 0 else {
            return "삭제한 뒤 바로 되돌릴 수 있어요"
        }
        let name = draft.kind.fixedName
        return "이 " + draft.kind.fixedNameWithRo + " 기록된 내역이 " + String(count) + "건 있어요. '" + name
            + "만 삭제'를 고르면 그 내역은 일반 내역으로 남아요"
    }

    // MARK: - Bottom bar

    @ViewBuilder
    private var bottomBar: some View {
        if isKeypadVisible {
            EditorKeypadPanel(
                amount: $draft.amount,
                maxAmount: EditorDefaults.maxAmount,
                quickAmounts: draft.kind == .income ? EditorDefaults.incomeQuickAmounts : [1_000, 10_000, 50_000, 100_000],
                confirmTitle: isEditMode ? "확인" : "다음",
                isConfirmEnabled: draft.amount > 0,
                onExceed: handleExceed,
                onConfirm: hideKeypad
            )
            .transition(.move(edge: .bottom))
        } else if draft.amount > 0 {
            EditorSaveBar(title: isEditMode ? "저장" : draft.kind.fixedName + " 추가", isEnabled: true, action: save)
                .transition(.opacity)
        } else {
            // 비활성 버튼 대신 다음 할 일을 알려 주는 보조 버튼
            EditorSaveBar(title: "금액 입력하기", isEnabled: true, isProminent: false, action: showKeypad)
                .transition(.opacity)
        }
    }

    // MARK: - Loading

    private func loadIfNeeded() {
        guard !didLoad else { return }
        load()
        didLoad = true
    }

    private func load() {
        switch mode {
        case .create(let kind):
            var new = EditorRuleDraft()
            new.kind = kind
            new.dayOfMonth = store.today.day
            new.startMonth = currentMonth
            new.endMonth = currentMonth.adding(months: 11)
            if kind == .expense {
                new.paymentMethodID = EditorDefaults.recentPaymentMethodID(in: store)
            }
            draft = new
            baseline = new
            isKeypadVisible = true
        case .edit(let id):
            guard let rule = store.rule(id) else {
                isMissing = true
                return
            }
            var loaded = EditorRuleDraft(rule: rule)
            if !loaded.hasEndMonth {
                loaded.endMonth = max(rule.startMonth, currentMonth).adding(months: 11)
            }
            draft = loaded
            baseline = loaded
            isCustomStart = rule.startMonth != currentMonth && rule.startMonth != currentMonth.next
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

    private func selectDay(_ day: Int) {
        hideKeypad()
        guard draft.dayOfMonth != day else { return }
        withAnimation(Motion.bounce) {
            draft.dayOfMonth = day
        }
        Haptics.selection()
    }

    private func chooseStart(_ month: MonthKey) {
        hideKeypad()
        withAnimation(Motion.settle) {
            isCustomStart = false
            draft.startMonth = month
            if draft.endMonth < month {
                draft.endMonth = month
            }
        }
    }

    private func delete(removeRecorded: Bool) {
        guard let id = editingID else { return }
        isClosing = true
        store.deleteRule(id, removeRecordedTransactions: removeRecorded)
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
        // 바꾼 것이 없으면 조용히 닫는다
        if isEditMode && draft == baseline {
            isClosing = true
            dismiss()
            return
        }
        let rule = buildRule()
        let message = isEditMode ? "저장했어요" : rule.kind.fixedName + "을 추가했어요"
        isClosing = true
        Haptics.success()
        EditorClosing.close(dismiss) { [store] in
            store.save(rule)
            store.showToast(message, systemImage: "checkmark.circle.fill")
        }
    }

    // MARK: - Building

    /// 미리보기(다음 기록일, 이번 달 날짜)용 규칙. 건너뛴 달도 반영한다.
    private var previewRule: RecurringRule {
        RecurringRule(
            kind: draft.kind,
            title: draft.title,
            amount: draft.amount,
            dayOfMonth: clampedDay,
            startMonth: draft.startMonth,
            endMonth: draft.hasEndMonth ? max(draft.endMonth, draft.startMonth) : nil,
            skippedMonths: originalRule?.skippedMonths ?? []
        )
    }

    private var clampedDay: Int {
        min(max(draft.dayOfMonth, 1), 31)
    }

    private func buildRule() -> RecurringRule {
        let original = originalRule
        let isExpense = draft.kind == .expense
        return RecurringRule(
            id: original?.id ?? UUID(),
            kind: draft.kind,
            title: resolvedTitle,
            amount: min(max(draft.amount, 0), EditorDefaults.maxAmount),
            categoryID: validCategoryID,
            paymentMethodID: isExpense ? validPaymentMethodID : nil,
            dayOfMonth: clampedDay,
            startMonth: draft.startMonth,
            endMonth: draft.hasEndMonth ? max(draft.endMonth, draft.startMonth) : nil,
            isActive: isEditMode ? draft.isActive : true,
            skippedMonths: original?.skippedMonths ?? [],
            remindDayBefore: draft.remindDayBefore,
            note: EditorDefaults.trimmed(draft.note),
            createdAt: original?.createdAt ?? Date()
        )
    }

    private var resolvedTitle: String {
        let title = EditorDefaults.trimmed(draft.title)
        if !title.isEmpty { return title }
        if let name = store.category(validCategoryID)?.name, !name.isEmpty { return name }
        return draft.kind == .expense ? "고정 지출" : "고정 수입"
    }

    private var validCategoryID: UUID? {
        guard let id = draft.categoryID, let category = store.category(id), category.kind == draft.kind else { return nil }
        return id
    }

    private var validPaymentMethodID: UUID? {
        guard let id = draft.paymentMethodID, store.paymentMethod(id) != nil else { return nil }
        return id
    }
}

// MARK: - Draft

private struct EditorRuleDraft: Equatable {
    var kind: TransactionKind = .expense
    var title: String = ""
    var amount: Won = 0
    var categoryID: UUID? = nil
    var paymentMethodID: UUID? = nil
    var dayOfMonth: Int = 1
    var startMonth: MonthKey = MonthKey.current()
    var hasEndMonth: Bool = false
    var endMonth: MonthKey = MonthKey.current()
    var isActive: Bool = true
    var remindDayBefore: Bool = true
    var note: String = ""
}

private extension EditorRuleDraft {
    init(rule: RecurringRule) {
        self.init()
        kind = rule.kind
        title = rule.title
        amount = rule.amount
        categoryID = rule.categoryID
        paymentMethodID = rule.paymentMethodID
        dayOfMonth = min(max(rule.dayOfMonth, 1), 31)
        startMonth = rule.startMonth
        if let end = rule.endMonth {
            hasEndMonth = true
            endMonth = max(end, rule.startMonth)
        }
        isActive = rule.isActive
        remindDayBefore = rule.remindDayBefore
        note = rule.note
    }
}

private enum EditorRuleField: Hashable {
    case title
    case memo
}
