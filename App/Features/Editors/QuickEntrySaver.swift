import Foundation

/// 빠른 입력에서 알아들은 줄(`QuickEntryItem`)을 저장할 내역·고정 지출·일정으로 바꾼다.
/// 빠른 입력 창(`QuickEntryView`)과 앱을 열지 않고 적는 단축어(`QuickAddIntent`)가 함께 써서, 어디서 적어도 똑같이 저장된다.
@MainActor
struct QuickEntrySaver {
    let store: AppStore

    // MARK: - Reading

    /// 글을 알아듣는 데 필요한 것: 오늘 날짜, 쓰는 카드와 카테고리, 전에 적은 내역
    func context(defaultDay: DayKey, memory: QuickEntryMemory, prefersEvents: Bool) -> QuickEntryParser.Context {
        QuickEntryParser.Context(
            today: store.today,
            defaultDay: defaultDay,
            calendar: store.calendar,
            methods: store.activePaymentMethods,
            categories: store.categories(for: .expense) + store.categories(for: .income),
            memory: memory,
            defaultMethodID: EditorDefaults.recentPaymentMethodID(in: store),
            maxAmount: EditorDefaults.maxAmount,
            prefersEvents: prefersEvents
        )
    }

    /// 저장하기 전에 더 적어야 할 것
    func problem(of item: QuickEntryItem) -> String? {
        if item.form == .event {
            return item.title.isEmpty ? "이름을 적어 주세요" : nil
        }
        return item.amount == nil ? "금액을 적어 주세요" : nil
    }

    /// 일정이 언제인지: "내일 오후 3:00 – 4:00", "1월 3일 – 5일 하루 종일", "매주 월·수요일 오전 10:00 – 11:30"
    func scheduleText(of item: QuickEntryItem) -> String? {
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
            parts.append(DateText.relativeDay(item.day, today: store.today, calendar: calendar) + "부터 매일")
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

    /// 같은 이름으로 매달 적는 것이 이미 있는지
    func hasSameRule(as item: QuickEntryItem) -> Bool {
        guard item.form == .recurring else { return false }
        let name = item.title.lowercased().filter { !$0.isWhitespace }
        return !name.isEmpty && store.data.recurringRules.contains { rule in
            rule.isActive && rule.kind == item.kind
                && ShopName.natural(rule.title).lowercased().filter { !$0.isWhitespace } == name
        }
    }

    /// 매달 적기로 한 날이 이번 달에 이미 지나서 저장하자마자 적히는 날 (없으면 nil)
    func dueNow(for item: QuickEntryItem) -> DayKey? {
        guard let made = rule(for: item), made.startMonth <= store.currentMonth else { return nil }
        let due = RecurringEngine.dueDay(for: made, in: store.currentMonth, calendar: store.calendar)
        return due <= store.today ? due : nil
    }

    // MARK: - Making entries

    /// 한꺼번에 저장할 것들
    func entries(from items: [QuickEntryItem]) -> (records: [TransactionRecord], rules: [RecurringRule], events: [CalendarEvent]) {
        let colors = eventColors(items)
        return (
            records: items.filter { $0.form == .transaction }.compactMap { record(for: $0) },
            rules: items.filter { $0.form == .recurring }.compactMap { rule(for: $0) },
            events: items.filter { $0.form == .event }.flatMap { events(for: $0, color: colors[$0.line] ?? .blue) }
        )
    }

    func savedMessage(_ items: [QuickEntryItem]) -> String {
        guard items.count == 1, let item = items.first else {
            return WonFormat.number(items.count) + "건을 저장했어요"
        }
        switch item.form {
        case .event: return EditorDefaults.addedEventMessage(day: item.day, today: store.today)
        case .recurring: return item.kind.fixedName + "을 추가했어요"
        case .transaction: return EditorDefaults.savedMessage(kind: item.kind, day: item.day, today: store.today)
        }
    }

    func rule(for item: QuickEntryItem) -> RecurringRule? {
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
    func events(for item: QuickEntryItem, color: PaletteColor) -> [CalendarEvent] {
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
    func eventColors(_ items: [QuickEntryItem]) -> [Int: PaletteColor] {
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

    func record(for item: QuickEntryItem) -> TransactionRecord? {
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

    // MARK: - Without the app on screen

    /// 되물은 것에 대한 답까지 이어서 저장한다.
    func add(answer: String, to question: QuickAddQuestion) -> QuickAddAnswer {
        let result = add(question.joined(with: answer))
        guard case .needsMore(let next) = result else { return result }
        // "얼마였나요?"에 "오천"이라고만 답했을 때
        if answer.range(of: "^[일이삼사오육칠팔구십백천만 ]*[백천만] *$", options: .regularExpression) != nil {
            let priced = add(question.joined(with: answer.trimmingCharacters(in: .whitespaces) + "원"))
            // 물은 줄은 알아들었고 다른 줄이 모자란 것이면 그 줄을 이어서 묻는다
            guard case .needsMore(let later) = priced, later.line == question.line else { return priced }
        }
        // 이름은 아는데 답을 못 알아들었으면 답을 버리고 다시 묻는다. 안 그러면 "점심 글쎄"가 이름이 된다
        return question.hasName && next.line == question.line ? .needsMore(question) : .needsMore(next)
    }

    /// 앱을 열지 않고 적은 한 줄을 저장한다. 모자란 것이 있으면 저장하지 않고 되묻는다.
    func add(_ text: String) -> QuickAddAnswer {
        // 재시동하고 아직 한 번도 잠금을 풀지 않았으면 파일을 읽을 수 없다. 이때 저장하면 원래 데이터를 잃는다
        guard store.canSaveToDisk else {
            return .refused("아이폰 잠금을 한 번 푼 다음에 다시 적어 주세요")
        }
        guard store.settings.hasCompletedOnboarding else {
            return .refused("한달을 열어 처음 안내를 끝낸 다음에 다시 적어 주세요")
        }
        let memory = QuickEntryMemory(transactions: store.data.transactions)
        let items = QuickEntryParser.items(
            from: text,
            context: context(defaultDay: store.today, memory: memory, prefersEvents: false)
        )
        guard !items.isEmpty else { return .needsMore(QuickAddQuestion(ask: "무엇을 적을까요?")) }
        // 매달 나가는 것이 두 번 들어가면 알아채기 어렵다. 앱에서 보고 적게 한다
        if let item = items.first(where: { hasSameRule(as: $0) }) {
            return .refused(keepsQuiet
                ? "한달을 열어 확인해 주세요"
                : "같은 이름의 " + item.kind.fixedName + "이 이미 있어요. 한달을 열어 확인해 주세요")
        }
        let lines = QuickEntryParser.lines(of: text)
        for item in items {
            guard lines.indices.contains(item.line), let missing = missingPart(of: item, written: lines[item.line]) else { continue }
            return .needsMore(QuickAddQuestion(ask: missing.ask, text: text, line: item.line, hasName: missing.hasName))
        }
        // 저장하고 나면 다음 색으로 넘어가므로 먼저 정해 둔다
        let colors = eventColors(items)
        let made = entries(from: items)
        guard !(made.records.isEmpty && made.rules.isEmpty && made.events.isEmpty) else {
            return .needsMore(QuickAddQuestion(ask: "얼마였나요?", text: text))
        }
        do {
            let budgetNotice = try store.saveFromShortcut(
                transactions: made.records,
                rules: made.rules,
                events: made.events,
                message: savedMessage(items)
            )
            return .saved(QuickAddReply(
                message: reply(items, budgetNotice: budgetNotice),
                receipt: receipt(items, text: text, colors: colors, budgetNotice: budgetNotice)
            ))
        } catch {
            return .refused("저장하지 못했어요. 저장 공간을 확인해 주세요")
        }
    }

    /// 저장하기 전에 물어볼 것 (없으면 nil). 창에서는 저장하기 전에 눈으로 보고 고치지만 여기서는 바로 저장되므로,
    /// 지출인지 일정인지 헷갈리는 것도 묻는다.
    private func missingPart(of item: QuickEntryItem, written: String) -> (ask: String, hasName: Bool)? {
        var rest = QuickText(written.precomposedStringWithCanonicalMapping)
        let found = QuickScheduleParser.take(&rest, today: store.today, calendar: store.calendar)
        if item.form == .event {
            if item.title.isEmpty { return (ask: "일정 이름이 뭔가요?", hasName: false) }
            // "회식", "모임 회비"처럼 날짜도 시각도 없으면 오늘 일정인지 금액을 빠뜨린 지출인지 알 수 없다
            let isRegular = [EventRepeat.daily, .weekly, .biweekly].contains(found.schedule.repeatRule)
            guard found.day == nil, !found.hasTime, !isRegular else { return nil }
            return (ask: item.title + ", 언제인가요? 쓴 돈이면 금액을 적어 주세요", hasName: true)
        }
        guard item.amount == nil else { return nil }
        // "내일 3시"처럼 때만 적었으면 일정을 적는 중이다
        if item.form == .transaction, found.hasTime, QuickScheduleParser.title(from: rest, meal: nil).isEmpty {
            return (ask: "무슨 일정인가요?", hasName: false)
        }
        if item.title.isEmpty { return (ask: "얼마였나요?", hasName: false) }
        return (ask: item.title + ", 얼마였나요?", hasName: true)
    }

    /// 앱을 잠그거나 위젯에서 금액을 숨긴 사람에게는 무엇을 적었는지 소리 내어 말하지 않고,
    /// 영수증에는 방금 이 화면에서 적은 것만 보여 준다
    private var keepsQuiet: Bool {
        store.settings.appLockEnabled || store.settings.hideAmountsInWidgets
    }

    /// 저장한 뒤 보여 줄 영수증. 잘못 알아들었으면 바로 알 수 있게 어떻게 적었는지 함께 보여 준다.
    private func receipt(
        _ items: [QuickEntryItem],
        text: String,
        colors: [Int: PaletteColor],
        budgetNotice: String?
    ) -> QuickAddReceipt {
        // 적지 않은 카드는 전에 쓴 내역에서 온다. 숨기기로 한 사람에게는 카드 이름을 적었을 때만 보여 준다
        var written: Set<Int>?
        if keepsQuiet {
            var bare = context(defaultDay: store.today, memory: QuickEntryMemory(), prefersEvents: false)
            bare.defaultMethodID = nil
            written = Set(QuickEntryParser.items(from: text, context: bare).filter { $0.paymentMethodID != nil }.map(\.line))
        }
        let headline: String
        if items.count == 1, let item = items.first {
            switch item.form {
            case .event: headline = "일정을 적었어요"
            case .recurring: headline = item.kind.fixedName + "을 적었어요"
            case .transaction: headline = item.kind.displayName + "을 적었어요"
            }
        } else {
            headline = WonFormat.number(items.count) + "건을 적었어요"
        }
        let shown = items.prefix(QuickAddReceipt.maxLines)
        let lines = shown.map { item in
            QuickAddReceipt.Line(
                id: item.line,
                icon: item.form == .event ? .event(colors[item.line] ?? .blue) : .ledger(store.category(item.categoryID)),
                title: name(of: item),
                amount: item.form == .event ? nil : item.amount,
                kind: item.kind,
                // 한 줄뿐이면 고정 지출이라고 위에 이미 적혀 있다
                detail: detail(of: item, showsMethod: written?.contains(item.line) ?? true, showsForm: items.count > 1)
            )
        }
        var notes: [String] = []
        for text in (shown.map { note(for: $0) } + [budgetNotice]).compactMap({ $0 }) where !notes.contains(text) {
            notes.append(text)
        }
        return QuickAddReceipt(headline: headline, lines: lines, more: items.count - lines.count, notes: notes)
    }

    /// 저장한 뒤 들려줄 말. 영수증을 볼 수 없을 때(소리로만 들을 때)도 어떻게 적었는지 알 수 있게 한다.
    /// 예산 안내는 한 달에 한 번뿐이고 금액이 없어서 언제나 붙인다.
    private func reply(_ items: [QuickEntryItem], budgetNotice: String?) -> String {
        let parts: [String?]
        if keepsQuiet {
            parts = ["적었어요"]
        } else if items.count == 1, let item = items.first {
            parts = ["적었어요", heading(of: item) + " (" + detail(of: item) + ")", note(for: item)]
        } else {
            parts = [savedMessage(items)]
        }
        return (parts + [budgetNotice]).compactMap { $0 }.joined(separator: ". ")
    }

    /// 적은 것과 다르게 저장되는 것. 창에서는 저장하기 전에 보여 주는 안내와 같다
    private func note(for item: QuickEntryItem) -> String? {
        switch item.form {
        case .event:
            return nil
        case .recurring:
            return dueNow(for: item).map { "이번 달 " + String($0.day) + "일 것도 적었어요" }
        case .transaction:
            guard item.kind == .expense, item.installmentMonths != nil,
                  item.installment(with: store.paymentMethod(item.paymentMethodID)) == nil else { return nil }
            return "할부는 신용카드로 쓸 때만 나눠 적어요"
        }
    }

    /// 이름을 안 적었으면 가계부에서처럼 카테고리 이름을 쓴다
    private func name(of item: QuickEntryItem) -> String {
        guard item.title.isEmpty else { return item.title }
        return store.category(item.categoryID)?.name ?? item.kind.displayName
    }

    /// "점심 12,000원", "치과"
    private func heading(of item: QuickEntryItem) -> String {
        guard item.form != .event, let amount = item.amount else { return item.title }
        return name(of: item) + " " + (item.kind == .income ? "+" : "") + WonFormat.full(amount)
    }

    /// "오늘 · 식비 · 아빠카드", "고정 지출 · 매달 5일 · 아빠카드", "12월 29일 화요일 · 오후 3:00 – 4:00"
    private func detail(of item: QuickEntryItem, showsMethod: Bool = true, showsForm: Bool = true) -> String {
        let method = item.kind == .expense && showsMethod ? store.paymentMethod(item.paymentMethodID)?.name : nil
        // 이름과 같은 말은 두 번 적지 않는다
        let category = store.category(item.categoryID).flatMap { $0.name == name(of: item) ? nil : $0.name }
        switch item.form {
        case .event:
            return scheduleText(of: item) ?? "일정"
        case .recurring:
            let day = item.dayOfMonth ?? item.day.day
            let when = day >= 31 ? "매달 말일" : "매달 " + String(day) + "일"
            return [showsForm ? item.kind.fixedName : nil, when, method].compactMap { $0 }.joined(separator: " · ")
        case .transaction:
            let when = DateText.relativeDay(item.day, today: store.today, calendar: store.calendar)
            let months = item.installment(with: store.paymentMethod(item.paymentMethodID)).map { String($0.months) + "개월 할부" }
            return [when, category, method, months].compactMap { $0 }.joined(separator: " · ")
        }
    }
}
