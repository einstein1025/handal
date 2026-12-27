import SwiftUI
import UIKit

/// 빠른 입력: "오늘 점심 12000원 아빠카드"처럼 한 줄로 적으면 날짜·금액·카테고리·결제수단을 알아서 나눠 적는다
/// (사용자 요청 2026-12-26, 머니차곡의 빠른 입력 참고).
/// "매달 5일 넷플릭스 17000"은 고정 지출로, "내일 3시 치과"는 일정으로 적는다 (사용자 요청 2026-12-27).
///
/// - 줄마다 한 건씩. 적는 동안 바로 아래에 어떻게 알아들었는지 보여 주고, 저장은 눌러야 한다.
/// - 이름·금액·시각은 글을 고치면 되고, 종류·날짜·카테고리·결제수단은 눌러서 바꾼다.
struct QuickEntryView: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss

    /// 날짜를 안 적은 줄에 쓸 날
    private let date: Date

    @State private var text = ""
    /// 눌러서 바꾼 것 (줄 번호 → 바꾼 값)
    @State private var fixes: [Int: QuickEntryFix] = [:]
    @State private var memory = QuickEntryMemory()
    @State private var didLoad = false
    @State private var isClosing = false
    @FocusState private var isFocused: Bool

    init(date: Date) {
        self.date = date
    }

    var body: some View {
        let items = parsedItems
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 12) {
                        inputBox
                        methodChips
                    }
                    if items.isEmpty {
                        guide
                    } else {
                        preview(items)
                    }
                }
                .padding(.horizontal, Theme.screenPadding)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) {
                saveBar(items)
            }
            .navigationTitle("빠른 입력")
            .navigationBarTitleDisplayMode(.inline)
            .editorDiscardGuard(isDirty: !isClosing && !EditorDefaults.trimmed(text).isEmpty) {
                dismiss()
            }
        }
        .toastOverlay(bottomPadding: 84, isHidden: isClosing)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .onAppear(perform: loadIfNeeded)
        .onChange(of: store.isLocked) { _, isLocked in
            if !isLocked {
                focusWhenReady()
            }
        }
        .onChange(of: text) { oldValue, newValue in
            fixes = QuickEntryFix.carried(
                fixes,
                from: QuickEntryParser.lines(of: oldValue),
                to: QuickEntryParser.lines(of: newValue)
            )
        }
    }

    // MARK: - Input

    private var inputBox: some View {
        TextField(placeholder, text: $text, axis: .vertical)
            .font(.headline.weight(.medium))
            .foregroundStyle(Theme.textPrimary)
            .lineLimit(3...8)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .focused($isFocused)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(Rectangle())
            .onTapGesture {
                isFocused = true
            }
            .accessibilityLabel("빠른 입력")
    }

    private var placeholder: String {
        "점심 12000원 " + (cards.first?.name ?? "현금")
    }

    private var cards: [PaymentMethod] {
        store.activePaymentMethods.filter { !$0.isCash }
    }

    /// 카드 이름은 길어서 치기 귀찮으니 눌러서 넣는다
    @ViewBuilder
    private var methodChips: some View {
        let methods = store.activePaymentMethods
        if methods.count > 1 {
            let layout = ShellFlowLayout(spacing: 8, lineSpacing: 2)
            layout {
                ForEach(methods) { method in
                    ChipButton(EditorDefaults.shortened(method.name, limit: 12)) {
                        append(method.name)
                    }
                    .accessibilityHint("두 번 탭하면 적던 줄에 넣어요")
                }
            }
        }
    }

    private func append(_ word: String) {
        let needsSpace = !(text.isEmpty || text.last?.isWhitespace == true)
        text += (needsSpace ? " " : "") + word
        isFocused = true
        Haptics.selection()
    }

    // MARK: - Guide

    private var guide: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("이렇게 적어 보세요")
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 12) {
                example("점심 12000원 " + (cards.first?.name ?? "현금"), result: "지출")
                example("어제 택시 1만 8천원", result: "지출")
                example("매달 5일 넷플릭스 17000", result: "고정 지출")
                example("내일 3시 치과", result: "일정")
                example("매주 화요일 7시 스터디", result: "일정")
            }
            Text(guideNote)
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
    }

    private func example(_ line: String, result: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(line)
                .font(.callout)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Text(result)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }

    private var guideNote: String {
        let lines = "여러 건은 줄을 바꿔서 적으면 돼요."
        guard defaultDay != store.today else { return lines }
        return lines + " 날짜를 안 적으면 " + DateText.monthDayLong(defaultDay) + "로 적어요."
    }

    // MARK: - Preview

    private func preview(_ items: [QuickEntryItem]) -> some View {
        let colors = eventColors(items)
        return VStack(alignment: .leading, spacing: 4) {
            Text("이렇게 적을게요")
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    InsetHairline(leadingInset: Theme.rowTextInset)
                }
                row(item, color: colors[item.line] ?? .blue)
            }
        }
        .padding(.horizontal, 4)
    }

    private func row(_ item: QuickEntryItem, color: PaletteColor) -> some View {
        let category = store.category(item.categoryID)
        return HStack(alignment: .top, spacing: 12) {
            if item.form == .event {
                eventIcon(color)
            } else {
                LedgerIcon(
                    title: item.title,
                    category: category,
                    kind: item.kind,
                    isUpcoming: item.form == .transaction && item.day > store.today
                )
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title(of: item, category: category))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    if let problem = problem(of: item) {
                        Text(problem)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Theme.accentText)
                            .lineLimit(1)
                            .fixedSize()
                            .layoutPriority(1)
                    } else if let amount = item.amount, item.form != .event {
                        AmountText(amount, kind: item.kind, showsSign: true, size: 16, weight: .semibold, keepsSize: true)
                            .layoutPriority(1)
                    }
                }
                if let text = scheduleText(of: item) {
                    Text(text)
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                let layout = ShellFlowLayout(spacing: 6, lineSpacing: 0)
                layout {
                    choiceMenu(item)
                    switch item.form {
                    case .transaction:
                        dayMenu(item)
                    case .recurring:
                        monthDayMenu(item)
                    case .event:
                        // 요일로 되풀이하는 일정은 글에서 요일을 고친다
                        if item.schedule?.repeatRule != .weekly && item.schedule?.repeatRule != .biweekly {
                            dayMenu(item)
                        }
                    }
                    if item.form != .event {
                        categoryMenu(item, category: category)
                        if item.kind == .expense {
                            methodMenu(item)
                        }
                    }
                }
                if let note = note(of: item) {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 12)
    }

    /// 달력에 들어갈 색 그대로
    private func eventIcon(_ color: PaletteColor) -> some View {
        Circle()
            .fill(color.eventFill)
            .frame(width: Theme.rowIconSize, height: Theme.rowIconSize)
            .overlay {
                Image(systemName: "calendar")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(color.eventText)
            }
            .accessibilityHidden(true)
    }

    private func title(of item: QuickEntryItem, category: LedgerCategory?) -> String {
        if !item.title.isEmpty { return item.title }
        return item.form == .event ? "일정" : (category?.name ?? item.kind.displayName)
    }

    /// 저장하기 전에 더 적어야 할 것
    private func problem(of item: QuickEntryItem) -> String? {
        if item.form == .event {
            return item.title.isEmpty ? "이름을 적어 주세요" : nil
        }
        return item.amount == nil ? "금액을 적어 주세요" : nil
    }

    /// 일정이 언제인지: "내일 오후 3:00 – 4:00", "1월 3일 – 5일 하루 종일", "매주 월·수요일 오전 10:00 – 11:30"
    private func scheduleText(of item: QuickEntryItem) -> String? {
        guard item.form == .event, let schedule = item.schedule else { return nil }
        let calendar = store.calendar
        var parts: [String] = []
        switch schedule.repeatRule {
        case .weekly, .biweekly:
            // 월요일부터 차례로
            let indexes: [Int] = ([item.day] + schedule.moreDays).map { ($0.weekday(calendar: calendar) + 5) % 7 }
            let names: [String] = indexes.sorted().map { DateText.weekdaySymbol($0 == 6 ? 1 : $0 + 2) }
            parts.append(schedule.repeatRule.displayName + " " + names.joined(separator: "·") + "요일")
        case .monthly:
            parts.append("매달 " + String(item.day.day) + "일")
        case .yearly:
            parts.append("매년 " + DateText.monthDayLong(item.day))
        case .daily:
            parts.append(dayText(item.day) + "부터 매일")
        case .none:
            if schedule.extraDays > 0 {
                let last = item.day.adding(days: schedule.extraDays, calendar: calendar)
                let end = last.monthKey == item.day.monthKey ? String(last.day) + "일" : DateText.monthDayLong(last)
                parts.append(DateText.monthDayLong(item.day) + " – " + end)
            } else {
                parts.append(DateText.dayTitle(item.day, calendar: calendar))
            }
        }
        if schedule.startMinute == nil {
            parts.append("하루 종일")
        } else {
            parts.append(DateText.timeRange(
                start: schedule.start(on: item.day, calendar: calendar),
                end: schedule.end(from: item.day, calendar: calendar),
                calendar: calendar
            ))
        }
        return parts.joined(separator: " · ")
    }

    private func note(of item: QuickEntryItem) -> String? {
        switch item.form {
        case .transaction: return installmentNote(item)
        case .recurring: return recurringNote(item)
        case .event: return nil
        }
    }

    /// 이미 같은 이름이 있거나, 이번 달 날짜가 지나서 바로 적히는 것을 미리 알려 준다
    private func recurringNote(_ item: QuickEntryItem) -> String? {
        let name = item.title.lowercased().filter { !$0.isWhitespace }
        let isKnown = !name.isEmpty && store.data.recurringRules.contains { rule in
            rule.isActive && rule.kind == item.kind
                && ShopName.natural(rule.title).lowercased().filter { !$0.isWhitespace } == name
        }
        if isKnown {
            return "같은 이름의 " + item.kind.fixedName + "이 이미 있어요"
        }
        guard let made = rule(for: item) else { return nil }
        let due = RecurringEngine.dueDay(for: made, in: store.currentMonth, calendar: store.calendar)
        guard made.startMonth <= store.currentMonth, due <= store.today else { return nil }
        return "이번 달 " + String(due.day) + "일 것도 바로 적어요"
    }

    /// 할부는 한 달에 얼마씩인지 함께 알려 준다
    private func installmentNote(_ item: QuickEntryItem) -> String? {
        guard item.kind == .expense, let months = item.installmentMonths else { return nil }
        guard let installment = item.installment(with: store.paymentMethod(item.paymentMethodID)) else {
            return "할부는 신용카드로 쓸 때만 나눠 적어요"
        }
        guard let amount = item.amount else { return String(months) + "개월 할부" }
        let record = TransactionRecord(
            kind: .expense,
            amount: amount,
            date: CalendarMath.combine(day: item.day, timeOf: Date(), calendar: store.calendar),
            installment: installment
        )
        let portions = InstallmentCalculator.schedule(for: record, calendar: store.calendar)
        guard let first = portions.first, let last = portions.last else { return nil }
        let prefix = first.amount == last.amount ? "매달 " : "매달 약 "
        return String(months) + "개월 할부 · " + prefix + WonFormat.full(last.amount)
    }

    // MARK: - Menus

    /// 지출 / 수입 / 고정 지출 / 고정 수입 / 일정. 알아서 고른 것이 틀렸으면 눌러서 바꾼다
    private func choiceMenu(_ item: QuickEntryItem) -> some View {
        Menu {
            ForEach(QuickEntryChoice.all, id: \.self) { choice in
                Button {
                    // 종류가 바뀌면 카테고리와 날짜도 새로 읽는다
                    change(item.line) { $0 = QuickEntryFix(choice: choice, paymentMethodID: $0.paymentMethodID) }
                } label: {
                    menuLabel(choice.title, isSelected: choice == item.choice)
                }
            }
        } label: {
            pill(item.choice.title)
        }
        .accessibilityLabel("종류 " + item.choice.title)
    }

    /// 매달 며칠
    private func monthDayMenu(_ item: QuickEntryItem) -> some View {
        let current = item.dayOfMonth ?? item.day.day
        return Menu {
            ForEach(Array(1...31), id: \.self) { number in
                Button {
                    change(item.line) { $0.dayOfMonth = number }
                } label: {
                    menuLabel(monthDayText(number), isSelected: number == current)
                }
            }
        } label: {
            pill(monthDayText(current))
        }
        .accessibilityLabel(monthDayText(current))
    }

    private func monthDayText(_ number: Int) -> String {
        number >= 31 ? "매달 말일" : "매달 " + String(number) + "일"
    }

    private func dayMenu(_ item: QuickEntryItem) -> some View {
        let today = store.today
        // 지출은 지난 날, 일정은 앞으로 올 날
        let offsets = item.form == .event ? Array(0...6) : [0, -1, -2, -3]
        var days = offsets.map { today.adding(days: $0, calendar: store.calendar) }
        if !days.contains(defaultDay) {
            days.insert(defaultDay, at: 0)
        }
        return Menu {
            ForEach(days) { day in
                Button {
                    change(item.line) { $0.day = day }
                } label: {
                    menuLabel(dayText(day), isSelected: day == item.day)
                }
            }
        } label: {
            pill(dayText(item.day))
        }
        .accessibilityLabel("날짜 " + dayText(item.day))
    }

    private func dayText(_ day: DayKey) -> String {
        DateText.relativeDay(day, today: store.today, calendar: store.calendar)
    }

    private func categoryMenu(_ item: QuickEntryItem, category: LedgerCategory?) -> some View {
        let kinds: [TransactionKind] = item.kind == .expense ? [.expense, .income] : [.income, .expense]
        let name = category?.name ?? "카테고리"
        return Menu {
            ForEach(kinds, id: \.self) { kind in
                Section(kind.displayName) {
                    ForEach(store.categories(for: kind)) { option in
                        Button {
                            change(item.line) { $0.categoryID = option.id }
                        } label: {
                            menuLabel(option.name, isSelected: option.id == item.categoryID)
                        }
                    }
                }
            }
        } label: {
            pill(EditorDefaults.shortened(name, limit: 10))
        }
        .accessibilityLabel("카테고리 " + name)
    }

    private func methodMenu(_ item: QuickEntryItem) -> some View {
        let name = store.paymentMethod(item.paymentMethodID)?.name ?? "결제수단"
        return Menu {
            ForEach(store.activePaymentMethods) { method in
                Button {
                    change(item.line) { $0.paymentMethodID = method.id }
                } label: {
                    menuLabel(method.name, isSelected: method.id == item.paymentMethodID)
                }
            }
        } label: {
            pill(EditorDefaults.shortened(name, limit: 12))
        }
        .accessibilityLabel("결제수단 " + name)
    }

    @ViewBuilder
    private func menuLabel(_ title: String, isSelected: Bool) -> some View {
        if isSelected {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }

    private func pill(_ title: String) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Theme.textTertiary)
                .accessibilityHidden(true)
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(.horizontal, 10)
        .frame(minHeight: 30)
        .background(Theme.elevated, in: Capsule())
        // 보이는 것보다 넉넉하게 눌리게
        .padding(.vertical, 5)
        .contentShape(Rectangle())
        .fixedSize()
    }

    private func change(_ line: Int, _ edit: (inout QuickEntryFix) -> Void) {
        var fix = fixes[line] ?? QuickEntryFix()
        edit(&fix)
        withAnimation(Theme.quick) {
            fixes[line] = fix
        }
        Haptics.selection()
    }

    // MARK: - Save

    private func saveBar(_ items: [QuickEntryItem]) -> some View {
        let problems = items.compactMap { problem(of: $0) }
        let title: String
        if let first = problems.first {
            title = items.count == 1 ? first : "덜 적은 줄이 있어요"
        } else {
            title = items.count > 1 ? WonFormat.number(items.count) + "건 저장" : "저장"
        }
        return EditorSaveBar(title: title, isEnabled: !items.isEmpty && problems.isEmpty) {
            save(items)
        }
    }

    private func save(_ items: [QuickEntryItem]) {
        guard !isClosing, !items.isEmpty, items.allSatisfy({ problem(of: $0) == nil }) else { return }
        let records = items.filter { $0.form == .transaction }.compactMap { record(for: $0) }
        let rules = items.filter { $0.form == .recurring }.compactMap { rule(for: $0) }
        let colors = eventColors(items)
        let events = items.filter { $0.form == .event }.flatMap { self.events(for: $0, color: colors[$0.line] ?? .blue) }
        isClosing = true
        if items.count == 1, let record = records.first {
            let day = DayKey(date: record.date, calendar: store.calendar)
            let title = record.title.isEmpty
                ? (store.category(record.categoryID)?.name ?? record.kind.displayName)
                : record.title
            store.save(record)
            store.showToast(
                EditorDefaults.savedMessage(kind: record.kind, day: day, today: store.today),
                systemImage: "checkmark.circle.fill",
                receipt: ToastReceipt(title: title, amount: record.amount, kind: record.kind)
            )
        } else {
            store.save(newTransactions: records, rules: rules, events: events, message: savedMessage(items))
        }
        Haptics.success()
        dismiss()
    }

    private func savedMessage(_ items: [QuickEntryItem]) -> String {
        guard items.count == 1, let item = items.first else {
            return WonFormat.number(items.count) + "건을 저장했어요"
        }
        switch item.form {
        case .event: return EditorDefaults.addedEventMessage(day: item.day, today: store.today)
        case .recurring: return item.kind.fixedName + "을 추가했어요"
        case .transaction: return EditorDefaults.savedMessage(kind: item.kind, day: item.day, today: store.today)
        }
    }

    private func rule(for item: QuickEntryItem) -> RecurringRule? {
        guard item.form == .recurring, let amount = item.amount, amount > 0 else { return nil }
        return RecurringRule(
            kind: item.kind,
            title: item.title,
            amount: amount,
            categoryID: item.categoryID,
            paymentMethodID: item.kind == .expense ? item.paymentMethodID : nil,
            dayOfMonth: item.dayOfMonth ?? item.day.day,
            startMonth: item.startMonth ?? store.currentMonth
        )
    }

    /// 요일이 여럿이면 요일마다 반복 일정을 하나씩 만든다
    private func events(for item: QuickEntryItem, color: PaletteColor) -> [CalendarEvent] {
        let schedule = item.schedule ?? QuickSchedule()
        let calendar = store.calendar
        return ([item.day] + schedule.moreDays).map { day in
            CalendarEvent(
                title: item.title,
                start: schedule.start(on: day, calendar: calendar),
                end: schedule.end(from: day, calendar: calendar),
                isAllDay: schedule.startMinute == nil,
                color: color,
                repeatRule: schedule.repeatRule,
                alert: store.settings.sendsEventAlerts ? store.settings.defaultEventAlert : .none
            )
        }
    }

    /// 줄마다 쓸 일정 색. 전에 같은 이름으로 적은 일정이 있으면 그 색, 없으면 가장 오래 안 쓴 색부터.
    private func eventColors(_ items: [QuickEntryItem]) -> [Int: PaletteColor] {
        var known = store.data.events
        var result: [Int: PaletteColor] = [:]
        for item in items where item.form == .event {
            let same = known.filter { ShopName.natural($0.title) == item.title }.max { $0.createdAt < $1.createdAt }
            let color = same?.color ?? EventColorRotation.next(after: known)
            result[item.line] = color
            known.append(CalendarEvent(title: item.title, start: store.now, end: store.now, color: color))
        }
        return result
    }

    private func record(for item: QuickEntryItem) -> TransactionRecord? {
        guard let amount = item.amount, amount > 0 else { return nil }
        // 여러 줄을 함께 적어도 적은 순서가 남게 조금씩 띄운다
        let now = Date().addingTimeInterval(Double(item.line) * 0.001)
        return TransactionRecord(
            kind: item.kind,
            amount: amount,
            title: item.title,
            date: CalendarMath.combine(day: item.day, timeOf: now, calendar: store.calendar),
            categoryID: item.categoryID,
            paymentMethodID: item.kind == .expense ? item.paymentMethodID : nil,
            installment: item.installment(with: store.paymentMethod(item.paymentMethodID)),
            createdAt: now,
            updatedAt: now
        )
    }

    // MARK: - Reading

    private var defaultDay: DayKey {
        DayKey(date: date, calendar: store.calendar)
    }

    private var parsedItems: [QuickEntryItem] {
        guard didLoad else { return [] }
        let context = QuickEntryParser.Context(
            today: store.today,
            defaultDay: defaultDay,
            calendar: store.calendar,
            methods: store.activePaymentMethods,
            categories: store.categories(for: .expense) + store.categories(for: .income),
            memory: memory,
            defaultMethodID: EditorDefaults.recentPaymentMethodID(in: store),
            maxAmount: EditorDefaults.maxAmount,
            prefersEvents: router.tab == .calendar
        )
        let choices = fixes.compactMapValues { $0.choice }
        return QuickEntryParser.items(from: text, context: context, choices: choices).map { item in
            guard let fix = fixes[item.line] else { return item }
            return fix.applied(
                to: item,
                categoryKind: store.category(fix.categoryID)?.kind,
                defaultMethodID: context.defaultMethodID
            )
        }
    }

    private func loadIfNeeded() {
        guard !didLoad else { return }
        memory = QuickEntryMemory(transactions: store.data.transactions)
        didLoad = true
        #if DEBUG
        // 화면 캡처용: 몇 줄 적어 둔 모습 (자판은 올리지 않는다)
        if ScreenshotMode.scene == .quick {
            text = "지에스이십오 6000원 아빠\n매달 20일 티빙 구독 13,900원\n내일 3시 치과\n매주 월수 10시~11시 반 영어 수업\n에어팟 30만 3개월 할부 국민카드"
            return
        }
        if ScreenshotMode.scene == .quickTyping {
            text = "점심 12000 아빠카드"
        }
        #endif
        // 앱이 잠겨 있으면 자판이 잠금 화면 위로 올라온다. 풀린 다음에 올린다
        guard !store.isLocked else { return }
        if UIApplication.shared.applicationState == .active {
            isFocused = true
        } else {
            // 잠금 화면·제어 센터 버튼으로 열면 앱이 앞으로 다 나오기 전에 이 창이 먼저 뜬다
            focusWhenReady()
        }
    }

    /// 앱이 앞으로 나오고 앱 잠금이 풀리면 바로 적을 수 있게 자판을 올린다 (잠금 화면에서 들어왔을 때)
    private func focusWhenReady() {
        guard text.isEmpty else { return }
        Task { @MainActor in
            // 잠금 화면 창이 다 사라져야 이 창이 입력을 되찾는다. 얼굴 인식 창이 늦게 닫히면 더 걸린다 (최대 5초)
            var tries = 0
            repeat {
                try? await Task.sleep(nanoseconds: 100_000_000)
                tries += 1
            } while (ShellSecurityWindow.shared.isCovering || UIApplication.shared.applicationState != .active)
                && !store.isLocked && tries < 50
            guard !store.isLocked, !isClosing else { return }
            isFocused = true
        }
    }
}

// MARK: - Fix

/// 알아들은 것 가운데 눌러서 바꾼 것
struct QuickEntryFix: Equatable {
    /// 눌러서 정한 종류 (지출, 고정 지출, 일정 …)
    var choice: QuickEntryChoice? = nil
    var day: DayKey? = nil
    var dayOfMonth: Int? = nil
    var categoryID: UUID? = nil
    var paymentMethodID: UUID? = nil

    /// - Parameter categoryKind: 바꾼 카테고리의 종류. 수입 카테고리를 고르면 수입으로 바뀐다
    func applied(to item: QuickEntryItem, categoryKind: TransactionKind?, defaultMethodID: UUID?) -> QuickEntryItem {
        var result = item
        if let day { result.day = day }
        if let dayOfMonth, result.form == .recurring { result.dayOfMonth = dayOfMonth }
        if let categoryID, let categoryKind {
            result.categoryID = categoryID
            if categoryKind != result.kind {
                result.kind = categoryKind
                result.paymentMethodID = categoryKind == .expense ? defaultMethodID : nil
            }
        }
        if let paymentMethodID, result.kind == .expense {
            result.paymentMethodID = paymentMethodID
        }
        return result
    }

    /// 줄을 더하거나 지워도 바꾼 것이 제 줄을 따라가게 한다. 지운 줄의 것은 버린다.
    static func carried(_ fixes: [Int: QuickEntryFix], from old: [String], to new: [String]) -> [Int: QuickEntryFix] {
        guard !fixes.isEmpty, old.count != new.count else { return fixes }
        let shorter = min(old.count, new.count)
        var prefix = 0
        while prefix < shorter && old[prefix] == new[prefix] {
            prefix += 1
        }
        var suffix = 0
        while suffix < shorter - prefix && old[old.count - 1 - suffix] == new[new.count - 1 - suffix] {
            suffix += 1
        }
        var result: [Int: QuickEntryFix] = [:]
        for (line, fix) in fixes {
            if line < prefix {
                result[line] = fix
            } else if line >= old.count - suffix {
                result[line + new.count - old.count] = fix
            }
        }
        return result
    }
}
