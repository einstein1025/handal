import SwiftUI

/// 빠른 입력: "오늘 점심 12000원 아빠카드"처럼 한 줄로 적으면 날짜·금액·카테고리·결제수단을 알아서 나눠 적는다
/// (사용자 요청 2026-12-26, 머니차곡의 빠른 입력 참고).
///
/// - 줄마다 한 건씩. 적는 동안 바로 아래에 어떻게 알아들었는지 보여 주고, 저장은 눌러야 한다.
/// - 이름과 금액은 글을 고치면 되고, 날짜·카테고리·결제수단은 눌러서 바꾼다.
struct QuickEntryView: View {
    @Environment(AppStore.self) private var store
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
            .font(.title3.weight(.medium))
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
            VStack(alignment: .leading, spacing: 10) {
                example("오늘 점심 12000원 " + (cards.first?.name ?? "현금"))
                example("어제 택시 1만 8천원")
                example("12월 3일 영화 14000")
                example("월급 250만")
            }
            Text(guideNote)
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
    }

    private func example(_ line: String) -> some View {
        Text(line)
            .font(.callout)
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var guideNote: String {
        let lines = "여러 건은 줄을 바꿔서 적으면 돼요."
        guard defaultDay != store.today else { return lines }
        return lines + " 날짜를 안 적으면 " + DateText.monthDayLong(defaultDay) + "로 적어요."
    }

    // MARK: - Preview

    private func preview(_ items: [QuickEntryItem]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("이렇게 적을게요")
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    InsetHairline(leadingInset: 52)
                }
                row(item)
            }
        }
        .padding(.horizontal, 4)
    }

    private func row(_ item: QuickEntryItem) -> some View {
        let category = store.category(item.categoryID)
        return HStack(alignment: .top, spacing: 12) {
            LedgerIcon(title: item.title, category: category, kind: item.kind, size: 40)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title(of: item, category: category))
                        .font(.callout.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    amount(of: item)
                        .layoutPriority(1)
                }
                let layout = ShellFlowLayout(spacing: 6, lineSpacing: 0)
                layout {
                    dayMenu(item)
                    categoryMenu(item, category: category)
                    if item.kind == .expense {
                        methodMenu(item)
                    }
                }
                if let note = installmentNote(item) {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 12)
    }

    private func title(of item: QuickEntryItem, category: LedgerCategory?) -> String {
        if !item.title.isEmpty { return item.title }
        return category?.name ?? item.kind.displayName
    }

    @ViewBuilder
    private func amount(of item: QuickEntryItem) -> some View {
        if let amount = item.amount {
            AmountText(amount, kind: item.kind, showsSign: true, size: 17, weight: .semibold, keepsSize: true)
        } else {
            Text("금액을 적어 주세요")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.accentText)
                .lineLimit(1)
                .fixedSize()
        }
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

    private func dayMenu(_ item: QuickEntryItem) -> some View {
        let today = store.today
        var days = [0, -1, -2, -3].map { today.adding(days: $0, calendar: store.calendar) }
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
        let missing = items.filter { $0.amount == nil }.count
        let title: String
        if missing > 0 {
            title = items.count == 1 ? "금액을 적어 주세요" : "금액이 없는 줄이 있어요"
        } else {
            title = items.count > 1 ? WonFormat.number(items.count) + "건 저장" : "저장"
        }
        return EditorSaveBar(title: title, isEnabled: !items.isEmpty && missing == 0) {
            save(items)
        }
    }

    private func save(_ items: [QuickEntryItem]) {
        guard !isClosing else { return }
        let records = items.compactMap { record(for: $0) }
        guard !records.isEmpty, records.count == items.count else { return }
        isClosing = true
        if records.count == 1, let record = records.first {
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
            store.save(newTransactions: records)
        }
        Haptics.success()
        dismiss()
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
            maxAmount: EditorDefaults.maxAmount
        )
        return QuickEntryParser.items(from: text, context: context).map { item in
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
            text = "점심 12000원 아빠카드\n어제 스타벅스 6100\nCU 3,200원 현금\n에어팟 30만 3개월 할부 국민카드\n용돈 50만"
            return
        }
        if ScreenshotMode.scene == .quickTyping {
            text = "점심 12000 아빠카드"
        }
        #endif
        isFocused = true
    }
}

// MARK: - Fix

/// 알아들은 것 가운데 눌러서 바꾼 것
struct QuickEntryFix: Equatable {
    var day: DayKey? = nil
    var categoryID: UUID? = nil
    var paymentMethodID: UUID? = nil

    /// - Parameter categoryKind: 바꾼 카테고리의 종류. 수입 카테고리를 고르면 수입으로 바뀐다
    func applied(to item: QuickEntryItem, categoryKind: TransactionKind?, defaultMethodID: UUID?) -> QuickEntryItem {
        var result = item
        if let day { result.day = day }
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
