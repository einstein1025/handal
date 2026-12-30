import SwiftUI

/// 일정 추가·수정 화면.
///
/// - 제목(바로 입력), 색(새 일정은 돌아가며 다른 색으로 시작), 하루 종일, 시작/종료(끝은 길이를 지키며 따라
///   움직인다), 반복 + 반복 종료일, 알림, 메모.
/// - 장소 칸은 전에 장소를 적어 둔 일정을 고칠 때만 보인다. 손으로 적어야 해서 뺐다 (사용자 의견 2026-12-30).
/// - 반복 일정의 한 회차를 고치거나 지우면 "이 일정만 / 이후 모든 일정 / 모든 일정"을 묻는다.
struct EventEditorView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let mode: EventEditorMode

    @State private var draft = EditorEventDraft()
    @State private var baseline = EditorEventDraft()
    @State private var didLoad = false
    @State private var isMissing = false
    @State private var isClosing = false
    /// 반복 일정의 회차를 고칠 때 그 회차의 원래 시작 시각
    @State private var occurrenceStart: Date?
    /// 하루 종일을 켰다 끌 때 원래 시각으로 돌려놓기 위해 기억해 둔다
    @State private var timedStart: Date?
    @State private var timedEnd: Date?

    @FocusState private var focusedField: EditorEventField?
    @State private var scopeAction: EditorEventScopeAction?
    @State private var isConfirmingDelete = false

    init(mode: EventEditorMode) {
        self.mode = mode
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(navigationTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    // 여러 줄 메모는 리턴이 줄바꿈이라 키보드를 닫는 버튼을 따로 둔다
                    ToolbarItemGroup(placement: .keyboard) {
                        if focusedField == .note {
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
        }
        // 딥링크를 막았을 때의 안내처럼 이 시트가 떠 있는 동안 뜨는 토스트를 보이게
        .toastOverlay(bottomPadding: 84, isHidden: isClosing)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .onAppear(perform: loadIfNeeded)
    }

    // MARK: - Mode

    private var editingID: UUID? {
        if case .edit(let id, _) = mode { return id }
        return nil
    }

    private var isEditMode: Bool { editingID != nil }

    private var originalEvent: CalendarEvent? {
        guard let id = editingID else { return nil }
        return store.event(id)
    }

    private var isRecordMissing: Bool {
        if isClosing { return false }
        if isMissing { return true }
        guard didLoad, let id = editingID else { return false }
        return store.event(id) == nil
    }

    private var isDirty: Bool {
        didLoad && !isClosing && !isRecordMissing && draft != baseline
    }

    /// 반복 일정의 한 회차를 고치는 중인지 (저장·삭제할 때 범위를 묻는다)
    private var isEditingOccurrence: Bool {
        guard let original = originalEvent else { return false }
        return original.isRepeating && occurrenceStart != nil
    }

    private var navigationTitle: String {
        isEditMode ? "일정 수정" : "새 일정"
    }

    /// 반복 일정을 고칠 때 저장 범위를 미리 알려 준다 (저장할 때 갑자기 묻는 느낌이 없게)
    private var repeatingNotice: String? {
        guard let original = originalEvent, original.isRepeating else { return nil }
        if isEditingOccurrence {
            return "반복 일정의 한 회차예요. 저장하거나 삭제할 때 적용할 범위를 고를 수 있어요"
        }
        return "반복 일정이에요. 바꾼 내용은 모든 회차에 적용돼요"
    }

    private var saveTitle: String {
        isEditMode ? "저장" : "일정 추가"
    }

    private var canSave: Bool {
        didLoad && !EditorDefaults.trimmed(draft.title).isEmpty
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if isRecordMissing {
            EmptyStateView(
                symbol: "calendar.badge.exclamationmark",
                title: "일정을 찾을 수 없어요",
                message: "이미 삭제된 일정이에요",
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
                if let message = repeatingNotice {
                    NoticeCallout(message, systemImage: "repeat", tone: .accent)
                }
                titleCard
                timeCard
                repeatCard
                noteCard
                if isEditMode {
                    deleteCard
                }
            }
            .padding(.horizontal, Theme.screenPadding)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .background {
                // 빈 곳을 누르면 키보드가 내려간다 (지출 입력 창과 같다)
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        focusedField = nil
                    }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background.ignoresSafeArea())
        // 저장 버튼은 모든 입력 창이 같은 자리(아래 큰 버튼)를 쓴다. 키보드가 올라오면 키보드 바로 위에 붙는다.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // 메모를 쓰는 동안에는 키보드 위에 "완료"가 있으므로 버튼을 두 겹으로 쌓지 않는다
            if focusedField != .note {
                askingScope(for: .save) {
                    EditorSaveBar(title: saveTitle, isEnabled: canSave, action: requestSave)
                }
            }
        }
        .task {
            await focusTitleIfNeeded()
        }
    }

    // MARK: - Title

    /// 장소 칸을 보일지. 처음 값으로 정해서 적힌 장소를 지우는 동안 칸이 사라지지 않는다
    private var showsPlace: Bool {
        !EditorDefaults.trimmed(baseline.location).isEmpty
    }

    /// 제목 앞 색 점과 장소 아이콘이 같은 폭의 칸에 놓여 글자 시작이 맞는다
    private let leadingGlyphWidth: CGFloat = 20

    /// 입력칸 첫 줄과 높이가 같은 칸. 가운데에 색 점·아이콘을 놓으면 첫 줄 글자와 가운데가 맞는다.
    /// (여러 줄 입력칸은 글자 밑선을 위쪽으로 알려 줘서 `.firstTextBaseline` 으로 맞추면 아이콘이 떠 보인다)
    private func firstLineSlot<Glyph: View>(font: Font, @ViewBuilder glyph: () -> Glyph) -> some View {
        Text(verbatim: "가")
            .font(font)
            .lineLimit(1)
            .hidden()
            .frame(width: leadingGlyphWidth)
            .overlay { glyph() }
            .accessibilityHidden(true)
    }

    private var titleCard: some View {
        Card(padding: 0, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                // 제목이 여러 줄이 되어도 색 점·장소 아이콘은 첫 줄 옆에 둔다
                HStack(alignment: .top, spacing: 12) {
                    firstLineSlot(font: .headline) {
                        Circle()
                            .fill(draft.color.color)
                            .frame(width: 12, height: 12)
                            .animation(Theme.quick, value: draft.color)
                            .pops(on: draft.color, scale: 1.3)
                    }
                    // 길게 쓰면 옆으로 밀리지 않고 아래로 늘어나 전체가 보인다 (줄바꿈은 넣지 않는다)
                    TextField("일정 제목", text: $draft.title, axis: .vertical)
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1...4)
                        .focused($focusedField, equals: .title)
                        .submitLabel(showsPlace ? .next : .done)
                        .onSubmit {
                            focusedField = showsPlace ? .location : nil
                        }
                        .editorSingleLineText($draft.title) {
                            focusedField = showsPlace ? .location : nil
                        }
                }
                .padding(.vertical, 8)
                .frame(minHeight: 52)
                InsetHairline(leadingInset: leadingGlyphWidth + 12)
                if showsPlace {
                    placeRow
                    InsetHairline(leadingInset: leadingGlyphWidth + 12)
                }
                // 색은 제목 바로 아래에 둔다. 예전에는 맨 아래 카드라 키보드에 가려 있는 줄 몰랐다 (사용자 의견 2026-12-23)
                ColorSwatchPicker(selection: $draft.color, layout: .strip(inset: Theme.cardPadding))
                    .padding(.horizontal, -Theme.cardPadding)
                    .padding(.vertical, 6)
            }
            .padding(.horizontal, Theme.cardPadding)
            .padding(.vertical, 4)
        }
    }

    private var placeRow: some View {
        HStack(alignment: .top, spacing: 12) {
            firstLineSlot(font: .callout) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.callout)
                    .foregroundStyle(Theme.textSecondary)
            }
            TextField("장소", text: $draft.location, axis: .vertical)
                .font(.callout)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1...3)
                .focused($focusedField, equals: .location)
                .submitLabel(.done)
                .onSubmit {
                    focusedField = nil
                }
                .editorSingleLineText($draft.location) {
                    focusedField = nil
                }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 48)
    }

    // MARK: - Time

    private var timeCard: some View {
        Card(padding: 0, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                EditorToggleRow(title: "하루 종일", isOn: allDayBinding)
                InsetHairline()
                startRow
                InsetHairline()
                endRow
                if let text = durationText {
                    Text(text)
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .monospacedDigit()
                        .shrinksOnlyIfNeeded(0.8)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.bottom, 12)
                }
            }
            .padding(.horizontal, Theme.cardPadding)
            .padding(.vertical, 6)
            .datePickerStyle(.compact)
            .environment(\.locale, Locale(identifier: "ko_KR"))
            .tint(Theme.accentText)
        }
    }

    private var startRow: some View {
        pickerRow("시작") {
            if draft.isAllDay {
                DatePicker("시작", selection: startBinding, displayedComponents: .date)
                    .labelsHidden()
            } else {
                DatePicker("시작", selection: startBinding, displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
            }
        }
    }

    private var endRow: some View {
        pickerRow("종료") {
            if draft.isAllDay {
                DatePicker("종료", selection: endBinding, in: allDayLowerBound..., displayedComponents: .date)
                    .labelsHidden()
            } else {
                DatePicker("종료", selection: endBinding, in: draft.start..., displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
            }
        }
    }

    /// 아주 큰 글자에서는 날짜·시간 버튼이 카드 밖으로 넘치지 않게 제목 아래로 내린다
    private var stacksPickers: Bool {
        dynamicTypeSize >= .xxLarge
    }

    @ViewBuilder
    private func pickerRow<Control: View>(_ title: String, @ViewBuilder control: () -> Control) -> some View {
        if stacksPickers {
            VStack(alignment: .leading, spacing: 8) {
                rowTitle(title)
                control()
            }
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .padding(.vertical, 10)
        } else {
            HStack(spacing: 8) {
                rowTitle(title)
                Spacer(minLength: 8)
                control()
            }
            .frame(minHeight: 50)
        }
    }

    private func rowTitle(_ title: String) -> some View {
        Text(title)
            .font(.callout)
            .foregroundStyle(Theme.textPrimary)
            .lineLimit(1)
            .fixedSize()
    }

    private var allDayLowerBound: Date {
        store.calendar.startOfDay(for: draft.start)
    }

    private var allDayBinding: Binding<Bool> {
        Binding(
            get: { draft.isAllDay },
            set: { newValue in
                withAnimation(Theme.quick) {
                    setAllDay(newValue)
                }
            }
        )
    }

    /// 시작을 옮기면 끝도 같은 길이만큼 따라 움직인다
    private var startBinding: Binding<Date> {
        Binding(
            get: { draft.start },
            set: { newValue in
                let calendar = store.calendar
                if draft.isAllDay {
                    let oldStartDay = DayKey(date: draft.start, calendar: calendar)
                    let oldEndDay = DayKey(date: draft.end, calendar: calendar)
                    let span = max(0, oldStartDay.days(to: oldEndDay, calendar: calendar))
                    let newStartDay = DayKey(date: newValue, calendar: calendar)
                    draft.start = newStartDay.date(calendar: calendar)
                    draft.end = newStartDay.adding(days: span, calendar: calendar).date(calendar: calendar)
                } else {
                    let duration = max(0, draft.end.timeIntervalSince(draft.start))
                    draft.start = newValue
                    draft.end = newValue.addingTimeInterval(duration)
                }
            }
        )
    }

    /// 끝은 시작보다 앞설 수 없다
    private var endBinding: Binding<Date> {
        Binding(
            get: { draft.end },
            set: { newValue in
                if draft.isAllDay {
                    let calendar = store.calendar
                    draft.end = max(calendar.startOfDay(for: newValue), calendar.startOfDay(for: draft.start))
                } else {
                    draft.end = max(newValue, draft.start)
                }
            }
        )
    }

    private var durationText: String? {
        let calendar = store.calendar
        if draft.isAllDay {
            let startDay = DayKey(date: draft.start, calendar: calendar)
            let endDay = DayKey(date: draft.end, calendar: calendar)
            let days = startDay.days(to: endDay, calendar: calendar) + 1
            return days > 1 ? String(days) + "일 동안" : nil
        }
        let minutes = Int(max(0, draft.end.timeIntervalSince(draft.start)) / 60)
        guard minutes > 0 else { return nil }
        let days = minutes / (24 * 60)
        let hours = (minutes % (24 * 60)) / 60
        let rest = minutes % 60
        var parts: [String] = []
        if days > 0 { parts.append(String(days) + "일") }
        if hours > 0 { parts.append(String(hours) + "시간") }
        if rest > 0 { parts.append(String(rest) + "분") }
        return parts.joined(separator: " ") + " 동안"
    }

    // MARK: - Repeat & alert

    private var repeatCard: some View {
        Card(padding: 0, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                menuRow(title: "반복", caption: repeatSummary) {
                    Picker("반복", selection: repeatRuleBinding) {
                        ForEach(EventRepeat.allCases) { rule in
                            Text(rule.displayName)
                                .tag(rule)
                        }
                    }
                }
                if draft.repeatRule != .none {
                    InsetHairline()
                    EditorToggleRow(title: "반복 종료일", caption: repeatEndCaption, isOn: hasRepeatEndBinding)
                    if draft.hasRepeatEnd {
                        repeatEndRow
                    }
                }
                InsetHairline()
                menuRow(title: "알림", caption: alertCaption) {
                    Picker("알림", selection: $draft.alert) {
                        ForEach(alertOptions) { option in
                            Text(option.displayName(isAllDay: draft.isAllDay))
                                .tag(option)
                        }
                    }
                }
            }
            .padding(.horizontal, Theme.cardPadding)
            .padding(.vertical, 6)
        }
        .animation(Theme.quick, value: draft.repeatRule)
        .animation(Theme.quick, value: draft.hasRepeatEnd)
    }

    @ViewBuilder
    private func menuRow<Trailing: View>(
        title: String,
        caption: String?,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        if stacksPickers {
            VStack(alignment: .leading, spacing: 4) {
                menuRowLabel(title: title, caption: caption)
                trailing()
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .tint(Theme.accentText)
            }
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .padding(.vertical, 10)
        } else {
            HStack(spacing: 8) {
                menuRowLabel(title: title, caption: caption)
                Spacer(minLength: 8)
                trailing()
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .tint(Theme.textSecondary)
                    .layoutPriority(1)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 50)
        }
    }

    private func menuRowLabel(title: String, caption: String?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.callout)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .fixedSize()
            if let caption, !caption.isEmpty {
                Text(caption)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var repeatRuleBinding: Binding<EventRepeat> {
        Binding(
            get: { draft.repeatRule },
            set: { newValue in
                draft.repeatRule = newValue
                if newValue != .none && !draft.hasRepeatEnd {
                    draft.repeatEnd = defaultRepeatEnd(for: newValue, start: draft.start)
                }
            }
        )
    }

    private var hasRepeatEndBinding: Binding<Bool> {
        Binding(
            get: { draft.hasRepeatEnd },
            set: { newValue in
                if newValue && store.calendar.startOfDay(for: draft.repeatEnd) < store.calendar.startOfDay(for: draft.start) {
                    draft.repeatEnd = defaultRepeatEnd(for: draft.repeatRule, start: draft.start)
                }
                draft.hasRepeatEnd = newValue
            }
        )
    }

    private var repeatEndRow: some View {
        pickerRow("종료일") {
            DatePicker("반복 종료일", selection: $draft.repeatEnd, in: allDayLowerBound..., displayedComponents: .date)
                .labelsHidden()
                .datePickerStyle(.compact)
                .environment(\.locale, Locale(identifier: "ko_KR"))
                .tint(Theme.accentText)
        }
        .padding(.bottom, 4)
    }

    private var repeatSummary: String? {
        let calendar = store.calendar
        let day = DayKey(date: draft.start, calendar: calendar)
        let weekday = DateText.weekdayName(day.weekday(calendar: calendar))
        switch draft.repeatRule {
        case .none:
            return nil
        case .daily:
            return "매일 반복해요"
        case .weekly:
            return "매주 " + weekday + "에 반복해요"
        case .biweekly:
            return "2주마다 " + weekday + "에 반복해요"
        case .monthly:
            let base = "매월 " + String(day.day) + "일에 반복해요"
            // 29~31일은 그 날이 없는 달을 건너뛴다 (반복 내역처럼 말일로 당기지 않는다)
            return day.day >= 29 ? base + ". " + String(day.day) + "일이 없는 달은 건너뛰어요" : base
        case .yearly:
            let base = "매년 " + DateText.monthDayLong(day) + "에 반복해요"
            return day.month == 2 && day.day == 29 ? base + ". 2월 29일이 없는 해는 건너뛰어요" : base
        }
    }

    private var repeatEndCaption: String {
        if draft.hasRepeatEnd {
            let day = DayKey(date: draft.repeatEnd, calendar: store.calendar)
            return DateText.fullDate(day) + "까지 반복해요"
        }
        return "끝나는 날 없이 계속 반복해요"
    }

    private var alertOptions: [EventAlert] {
        EventAlert.options(isAllDay: draft.isAllDay)
    }

    private var alertCaption: String? {
        guard draft.alert != .none else { return nil }
        // 설정 탭에서 알림을 꺼 두었으면 알림은 저장되지만 오지 않는다
        if !store.settings.notificationsEnabled {
            return "설정 탭 > 알림에서 알림 받기를 꺼 두어서 알림이 오지 않아요"
        }
        if !store.settings.eventAlertsEnabled {
            return "설정 탭 > 알림에서 일정 알림을 꺼 두어서 알림이 오지 않아요"
        }
        let start = draft.isAllDay ? store.calendar.startOfDay(for: draft.start) : draft.start
        guard let fire = draft.alert.fireDate(forOccurrenceStart: start, isAllDay: draft.isAllDay, calendar: store.calendar),
              fire < Date(), draft.repeatRule == .none else { return nil }
        return "알림 시간이 이미 지났어요"
    }

    // MARK: - Note

    private var noteCard: some View {
        Card(spacing: 8) {
            EditorFieldLabel("메모")
            TextField("남기고 싶은 말을 적어 보세요", text: $draft.note, axis: .vertical)
                .font(.callout)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2...8)
                .focused($focusedField, equals: .note)
        }
    }

    private var deleteCard: some View {
        Card(padding: 8, spacing: 0) {
            askingScope(for: .delete) {
                EditorActionRow(title: "일정 삭제", systemImage: "trash", tint: Theme.dangerText) {
                    requestDelete()
                }
            }
        }
        .confirmationDialog("이 일정을 삭제할까요?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("일정 삭제", role: .destructive) {
                deleteAll()
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text(deleteMessage)
        }
    }

    private var deleteMessage: String {
        if originalEvent?.isRepeating == true {
            return "반복되는 일정이 모두 삭제돼요. " + linkedExpensesNote + "삭제한 뒤 바로 되돌릴 수 있어요"
        }
        return linkedExpensesNote + "삭제한 뒤 바로 되돌릴 수 있어요"
    }

    /// 일정에 지출을 연결해 두었으면, 일정을 지워도 지출은 남는다고 알려 준다
    private var linkedExpensesNote: String {
        guard let id = editingID,
              store.data.transactions.contains(where: { $0.eventLink?.eventID == id }) else { return "" }
        return "연결한 지출은 그대로 남아요. "
    }

    // MARK: - Scope dialog

    /// 반복 일정의 적용 범위를 묻는 창을 그 일을 시작한 버튼(저장 버튼·삭제 줄)에 붙인다.
    private func askingScope<Content: View>(
        for action: EditorEventScopeAction,
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .confirmationDialog(
                scopeDialogTitle(for: action),
                isPresented: isChoosingScope(for: action),
                titleVisibility: .visible
            ) {
                ForEach(scopes(for: action), id: \.self) { scope in
                    Button(scope.title, role: buttonRole(for: action)) {
                        perform(action, scope: scope)
                    }
                }
                Button("취소", role: .cancel) {}
            } message: {
                Text(scopeDialogMessage(for: action))
            }
    }

    private func isChoosingScope(for action: EditorEventScopeAction) -> Binding<Bool> {
        Binding(
            get: { scopeAction == action },
            set: { newValue in
                if !newValue && scopeAction == action {
                    scopeAction = nil
                }
            }
        )
    }

    private func scopeDialogTitle(for action: EditorEventScopeAction) -> String {
        action == .delete ? "반복 일정을 삭제할까요?" : "반복 일정을 바꿀까요?"
    }

    private func scopeDialogMessage(for action: EditorEventScopeAction) -> String {
        switch action {
        case .save:
            if repeatRuleChanged {
                return "반복을 바꾸면 이 일정부터 새 반복이 적용돼요. 지난 일정은 그대로예요"
            }
            return "바꾼 내용을 어디까지 적용할지 골라 주세요"
        case .delete:
            return "삭제할 범위를 골라 주세요. " + linkedExpensesNote + "삭제한 뒤 바로 되돌릴 수 있어요"
        }
    }

    /// 반복 규칙(매주 → 매월 등)을 바꿨는지
    private var repeatRuleChanged: Bool {
        draft.repeatRule != baseline.repeatRule
    }

    /// - 반복 규칙을 바꿨으면 "이 일정부터"만 고를 수 있다 (iOS 캘린더와 같다).
    ///   "모든 일정"은 시리즈 첫 회차 날짜를 기준으로 새 규칙을 적용해 버려서, 보고 있던 회차가 사라지거나
    ///   "매월 9일" 이라고 보여 준 반복이 다른 날로 저장된다.
    /// - 반복 종료일만 바꿨으면 "이 일정만"은 뜻이 없어 빼고 보여 준다.
    private func scopes(for action: EditorEventScopeAction) -> [EventEditScope] {
        guard action == .save, originalEvent != nil else { return EventEditScope.allCases }
        if repeatRuleChanged {
            return [.thisAndFollowing]
        }
        let repeatEndChanged = draft.hasRepeatEnd != baseline.hasRepeatEnd
            || (draft.hasRepeatEnd && draft.repeatEnd != baseline.repeatEnd)
        return repeatEndChanged ? [.thisAndFollowing, .all] : EventEditScope.allCases
    }

    private func buttonRole(for action: EditorEventScopeAction) -> ButtonRole? {
        action == .delete ? .destructive : nil
    }

    // MARK: - Loading

    private func loadIfNeeded() {
        guard !didLoad else { return }
        load()
        didLoad = true
    }

    private func load() {
        switch mode {
        case .create(let date):
            var new = EditorEventDraft()
            new.color = EventColorRotation.next(after: store.data.events)
            let times = defaultTimes(for: date)
            new.start = times.start
            new.end = times.end
            // 일정 알림을 꺼 두었으면 (기본 알림 고르기도 숨겨져 있으니) 새 일정에 알림을 넣지 않는다
            new.alert = store.settings.sendsEventAlerts ? store.settings.defaultEventAlert : .none
            new.repeatEnd = defaultRepeatEnd(for: .weekly, start: times.start)
            draft = new
            baseline = new
        case .edit(let id, let requestedStart):
            guard let event = store.event(id) else {
                isMissing = true
                return
            }
            var loaded = EditorEventDraft(event: event)
            if event.isRepeating, let requestedStart,
               let occurrence = store.occurrence(eventID: id, start: requestedStart) {
                loaded.start = occurrence.start
                loaded.end = occurrence.end
                occurrenceStart = occurrence.start
            }
            if !loaded.hasRepeatEnd {
                loaded.repeatEnd = defaultRepeatEnd(for: loaded.repeatRule, start: loaded.start)
            }
            draft = loaded
            baseline = loaded
        }
    }

    /// 오늘이면 다음 정시, 다른 날이면 오전 9시부터 한 시간.
    /// 오늘 밤 11시가 넘었으면 이미 지난 11시가 아니라 5분 단위로 올린 지금부터 (자정을 넘겨 끝날 수 있다.
    /// 끝을 자정에 자르면 시작을 옮길 때 그 짧은 길이가 그대로 따라간다).
    private func defaultTimes(for date: Date) -> (start: Date, end: Date) {
        let calendar = store.calendar
        let day = DayKey(date: date, calendar: calendar)
        var hour = 9
        var minute = 0
        if day == store.today {
            let now = Date()
            let currentHour = calendar.component(.hour, from: now)
            if currentHour < 23 {
                hour = currentHour + 1
            } else {
                hour = 23
                minute = min((calendar.component(.minute, from: now) / 5 + 1) * 5, 59)
            }
        }
        let start = CalendarMath.date(on: day, hour: hour, minute: minute, calendar: calendar)
        return (start, start.addingTimeInterval(60 * 60))
    }

    private func defaultRepeatEnd(for rule: EventRepeat, start: Date) -> Date {
        let calendar = store.calendar
        let months: Int
        switch rule {
        case .none, .daily, .weekly, .biweekly:
            months = 1
        case .monthly:
            months = 6
        case .yearly:
            months = 36
        }
        let day = calendar.startOfDay(for: start)
        return calendar.date(byAdding: .month, value: months, to: day) ?? day
    }

    private func focusTitleIfNeeded() async {
        guard !isEditMode, EditorDefaults.trimmed(draft.title).isEmpty else { return }
        try? await Task.sleep(nanoseconds: 550_000_000)
        if focusedField == nil {
            focusedField = .title
        }
    }

    // MARK: - All-day

    private func setAllDay(_ isOn: Bool) {
        guard isOn != draft.isAllDay else { return }
        let calendar = store.calendar
        if isOn {
            timedStart = draft.start
            timedEnd = draft.end
            let startDay = DayKey(date: draft.start, calendar: calendar)
            let lastDay = DayKey(date: max(draft.start, draft.end.addingTimeInterval(-1)), calendar: calendar)
            draft.start = startDay.date(calendar: calendar)
            draft.end = max(lastDay, startDay).date(calendar: calendar)
            if !EventAlert.options(isAllDay: true).contains(draft.alert) {
                draft.alert = .atTime
            }
            draft.isAllDay = true
        } else {
            let startDay = DayKey(date: draft.start, calendar: calendar)
            let lastDay = DayKey(date: draft.end, calendar: calendar)
            let startTime = timedStart ?? CalendarMath.date(on: startDay, hour: 9, minute: 0, calendar: calendar)
            let newStart = CalendarMath.combine(day: startDay, timeOf: startTime, calendar: calendar)
            var newEnd: Date
            if lastDay > startDay {
                let endTime = timedEnd ?? newStart.addingTimeInterval(60 * 60)
                newEnd = CalendarMath.combine(day: lastDay, timeOf: endTime, calendar: calendar)
            } else if let timedStart, let timedEnd, timedEnd > timedStart {
                newEnd = newStart.addingTimeInterval(timedEnd.timeIntervalSince(timedStart))
            } else {
                newEnd = newStart.addingTimeInterval(60 * 60)
            }
            if newEnd <= newStart {
                newEnd = newStart.addingTimeInterval(60 * 60)
            }
            draft.start = newStart
            draft.end = newEnd
            draft.isAllDay = false
        }
    }

    // MARK: - Saving

    private func requestSave() {
        guard canSave, !isClosing else { return }
        focusedField = nil
        if isEditMode && draft == baseline {
            dismiss()
            return
        }
        if isEditingOccurrence {
            scopeAction = .save
        } else {
            commitSave(scope: nil)
        }
    }

    private func requestDelete() {
        focusedField = nil
        Haptics.warning()
        if isEditingOccurrence {
            scopeAction = .delete
        } else {
            isConfirmingDelete = true
        }
    }

    private func perform(_ action: EditorEventScopeAction, scope: EventEditScope) {
        switch action {
        case .save:
            commitSave(scope: scope)
        case .delete:
            deleteOccurrence(scope: scope)
        }
    }

    private func commitSave(scope: EventEditScope?) {
        let event = buildEvent()
        let day = DayKey(date: event.start, calendar: store.calendar)
        let message = isEditMode ? "저장했어요" : EditorDefaults.addedEventMessage(day: day, today: store.today)
        let start = occurrenceStart
        isClosing = true
        Haptics.success()
        EditorClosing.close(dismiss) { [store] in
            if let scope, let start {
                store.save(event, scope: scope, occurrenceStart: start)
            } else {
                store.save(event)
            }
            store.showToast(message, systemImage: "checkmark.circle.fill")
        }
    }

    private func deleteOccurrence(scope: EventEditScope) {
        guard let id = editingID else { return }
        isClosing = true
        if let occurrenceStart {
            store.deleteEvent(id, scope: scope, occurrenceDay: DayKey(date: occurrenceStart, calendar: store.calendar))
        } else {
            store.deleteEvent(id)
        }
        dismiss()
    }

    private func deleteAll() {
        guard let id = editingID else { return }
        isClosing = true
        store.deleteEvent(id)
        dismiss()
    }

    private func buildEvent() -> CalendarEvent {
        let original = originalEvent
        let calendar = store.calendar
        var start = draft.start
        var end = draft.end
        if draft.isAllDay {
            start = calendar.startOfDay(for: start)
            end = max(calendar.startOfDay(for: end), start)
        } else if end < start {
            end = start
        }
        let isRepeating = draft.repeatRule != .none
        var repeatEnd: Date? = nil
        if isRepeating && draft.hasRepeatEnd {
            repeatEnd = max(calendar.startOfDay(for: draft.repeatEnd), calendar.startOfDay(for: start))
        }
        let alert = EventAlert.options(isAllDay: draft.isAllDay).contains(draft.alert) ? draft.alert : .atTime
        return CalendarEvent(
            id: original?.id ?? UUID(),
            title: EditorDefaults.trimmed(draft.title),
            start: start,
            end: end,
            isAllDay: draft.isAllDay,
            color: draft.color,
            location: EditorDefaults.trimmed(draft.location),
            note: EditorDefaults.trimmed(draft.note),
            repeatRule: draft.repeatRule,
            repeatEnd: repeatEnd,
            excludedDays: original?.excludedDays ?? [],
            alert: alert,
            createdAt: original?.createdAt ?? Date()
        )
    }
}

// MARK: - Draft

private struct EditorEventDraft: Equatable {
    var title: String = ""
    var color: PaletteColor = .blue
    var isAllDay: Bool = false
    var start: Date = Date()
    var end: Date = Date()
    var repeatRule: EventRepeat = .none
    var hasRepeatEnd: Bool = false
    var repeatEnd: Date = Date()
    var alert: EventAlert = .none
    var location: String = ""
    var note: String = ""
}

private extension EditorEventDraft {
    init(event: CalendarEvent) {
        self.init()
        title = event.title
        color = event.color
        isAllDay = event.isAllDay
        start = event.start
        end = max(event.end, event.start)
        repeatRule = event.repeatRule
        if let repeatEnd = event.repeatEnd {
            hasRepeatEnd = true
            self.repeatEnd = repeatEnd
        }
        alert = event.alert
        location = event.location
        note = event.note
    }
}

private enum EditorEventField: Hashable {
    case title
    case location
    case note
}

private enum EditorEventScopeAction {
    case save
    case delete
}
