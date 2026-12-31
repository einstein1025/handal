import SwiftUI

/// 구독 달력: 매달 나가는 구독이 며칠에 나가는지 달력과 목록으로 본다 (사용자 요청 2026-12-27, 배치는 사용자가 만든 그림 2026-12-31).
/// 원래 달력과 섞이지 않게 따로 뜨는 창이다. 캘린더의 "구독" 버튼에서 열면 구독만, 가계부의 고정 지출·수입에서 열면
/// 고정 지출을 모두 보여 준다. 창 안에서 둘을 바꾸는 단추는 없다.
///
/// 위에서부터: "12월 구독 달력" ‹ › → 날짜 칸에 정확한 금액과 서비스 로고가 있는 달력 → "이번 달 구독 4건"과 "총 38,390원" → 날짜순 목록.
/// 이미 나간 것이 보통이라 아무 말도 적지 않고, 아직 안 나간 것만 "결제 예정"이라고 적는다 (사용자 요청 2026-12-31).
/// 날짜를 누르면 목록에 그날 것만 남는다. 줄을 누르면 고칠 수 있다.
struct SubscriptionCalendarView: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss

    /// 보고 있는 달 (좌우로 넘기면 바뀐다)
    @State private var position: MonthKey?
    @State private var selectedDay: DayKey? = nil
    @State private var nestedSheet: AppSheet?

    @ScaledMetric(relativeTo: .headline) private var titleSize: CGFloat = 18

    private let initialMonth: MonthKey
    private let showsAll: Bool

    /// - Parameters:
    ///   - month: 처음 보여 줄 달
    ///   - showsAll: 구독이 아닌 고정 지출까지 모두 보여 줄지
    init(month: MonthKey, showsAll: Bool = false) {
        self.initialMonth = month
        self.showsAll = showsAll
        self._position = State(initialValue: month)
    }

    private var month: MonthKey { position ?? initialMonth }

    var body: some View {
        VStack(spacing: 0) {
            header
            if hasAnyRule {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        weekdayRow
                            .padding(.horizontal, CalPageLayout.sidePadding)
                        pager
                        list
                            .padding(.horizontal, 20)
                            .padding(.top, 14)
                    }
                    .padding(.top, 14)
                    .padding(.bottom, 32)
                }
                .overlay(alignment: .top) {
                    // 내리면 제목 밑에서 뚝 잘리지 않고 옅어지게
                    LinearGradient(colors: [Theme.background, Theme.background.opacity(0)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 8)
                        .allowsHitTesting(false)
                }
            } else {
                emptyState
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .background(Theme.background.ignoresSafeArea())
        .toastOverlay()
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .sheet(item: $nestedSheet) { sheet in
            AppSheetView(sheet: sheet)
                .environment(store)
                .environment(router)
        }
        .onChange(of: month) {
            selectedDay = nil
        }
    }

    // MARK: - Data

    /// 고정 지출이 하나라도 있는지 (쉬는 것 포함)
    private var hasAnyRule: Bool {
        store.data.recurringRules.contains { $0.kind == .expense }
    }

    private func isSubscription(title: String, categoryID: UUID?) -> Bool {
        SubscriptionFinder.isSubscription(title: title, categoryName: store.category(categoryID)?.name)
    }

    private var hasSubscription: Bool {
        store.data.recurringRules.contains {
            $0.kind == .expense && isSubscription(title: $0.title, categoryID: $0.categoryID)
        }
    }

    /// 구독만 보여 줄지. 구독이 하나도 없으면 고정 지출을 모두 보여 준다.
    private var showsSubscriptionsOnly: Bool {
        !showsAll && hasSubscription
    }

    private var scopeName: String {
        showsSubscriptionsOnly || !hasAnyRule ? "구독" : "고정 지출"
    }

    /// 그 달에 나가는 것들 (날짜순). 멈춰 둔 것은 빼고, 이번 달만 건너뛴 것은 목록에만 흐리게 남긴다.
    private func items(in month: MonthKey) -> [RecurringMonthItem] {
        store.recurringEntries(in: month).filter { item in
            guard item.kind == .expense, item.status != .paused else { return false }
            return !showsSubscriptionsOnly || isSubscription(title: item.title, categoryID: item.categoryID)
        }
    }

    private var bounds: ClosedRange<MonthKey> {
        let first = min(store.currentMonth.adding(months: -12), initialMonth)
        let last = max(store.currentMonth.adding(months: 12), initialMonth)
        return first...last
    }

    // MARK: - Header

    /// "12월 구독 달력" ‹ ›  +  ✕. 하루 창의 머리글과 같은 배치
    private var header: some View {
        HStack(spacing: 0) {
            Text(title)
                .font(.system(size: titleSize, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText(value: Double(month.index)))
                .animation(Motion.settle, value: month)
                .accessibilityAddTraits(.isHeader)
                .layoutPriority(1)
            if hasAnyRule {
                HStack(spacing: -8) {
                    stepButton("chevron.left", label: "이전 달", delta: -1)
                    stepButton("chevron.right", label: "다음 달", delta: 1)
                }
            }
            Spacer(minLength: 0)
            GlyphCircleButton("plus", label: "고정 지출 추가", diameter: 32) {
                nestedSheet = .recurring(.create(kind: .expense))
            }
            GlyphCircleButton("xmark", label: "닫기", diameter: 32) {
                dismiss()
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 14)
        .padding(.top, 18)
    }

    /// "12월 구독 달력", 다른 해면 "2027년 1월 구독 달력"
    private var title: String {
        guard hasAnyRule else { return scopeName + " 달력" }
        return DateText.monthTitle(month, hidingYear: store.currentMonth.year) + " " + scopeName + " 달력"
    }

    private func stepButton(_ systemImage: String, label: String, delta: Int) -> some View {
        let target = month.adding(months: delta)
        return GlyphCircleButton(systemImage, label: label, style: .plain, diameter: 32) {
            move(to: target)
        }
        .disabled(!bounds.contains(target))
    }

    private func move(to target: MonthKey) {
        guard bounds.contains(target) else { return }
        withAnimation(.smooth(duration: 0.34)) {
            position = target
        }
    }

    // MARK: - Calendar

    private var weekdayRow: some View {
        HStack(spacing: 0) {
            ForEach(store.weekdayOrder, id: \.self) { weekday in
                Text(DateText.weekdaySymbol(weekday))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.weekdayLabelColor(weekday))
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.bottom, 4)
        .accessibilityHidden(true)
    }

    /// 좌우로 넘기는 달력. 보고 있는 달과 앞뒤 한 달만 그린다.
    private var pager: some View {
        let months = MonthKey.range(from: bounds.lowerBound, through: bounds.upperBound)
        let shown = month
        // 다섯 줄인 달과 여섯 줄인 달 사이에 빈 자리가 남지 않게 보고 있는 달에 맞춘다
        let height = CGFloat(store.weeks(of: shown).count) * SubscriptionGridStyle.rowHeight
        return ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(months, id: \.self) { page in
                        Group {
                            if abs(shown.months(to: page)) <= 1 {
                                SubscriptionMonthGrid(
                                    weeks: store.weeks(of: page),
                                    items: items(in: page).filter { $0.status != .skipped },
                                    holidays: Set(store.holidaysByDay(in: page).keys),
                                    today: store.today,
                                    selectedDay: selectedDay,
                                    onSelect: select
                                )
                            } else {
                                Color.clear
                            }
                        }
                        .padding(.horizontal, CalPageLayout.sidePadding)
                        .containerRelativeFrame(.horizontal)
                        .frame(height: height, alignment: .top)
                        .accessibilityHidden(page != shown)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $position, anchor: .center)
            .scrollIndicators(.hidden)
            .frame(height: height)
            .animation(Theme.snappy, value: height)
            .sensoryFeedback(.selection, trigger: shown)
            .onAppear {
                position = initialMonth
                proxy.scrollTo(initialMonth, anchor: .center)
            }
        }
    }

    private func select(_ day: DayKey) {
        Haptics.selection()
        withAnimation(Theme.snappy) {
            selectedDay = selectedDay == day ? nil : day
        }
    }

    // MARK: - List

    private var list: some View {
        let all = items(in: month)
        let visible = selectedDay.map { day in all.filter { $0.day == day } } ?? all
        // 이번만 건너뛴 것은 줄은 보이지만 나가지 않으니 세지 않는다
        let counted = visible.filter { $0.status != .skipped }
        return VStack(alignment: .leading, spacing: 0) {
            SectionTotalHeader(listTitle, count: counted.count, total: counted.reduce(0) { $0 + $1.amount })
                .padding(.bottom, 6)
            if visible.isEmpty {
                Text("이 달에 나가는 " + scopeName + "이 없어요")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.vertical, 12)
            }
            ForEach(visible) { item in
                SubscriptionRow(
                    item: item,
                    category: store.category(item.categoryID),
                    methodName: store.paymentMethod(item.paymentMethodID).map { LedgerCopy.methodName($0) }
                ) {
                    open(item)
                }
            }
            if selectedDay != nil {
                Button {
                    withAnimation(Theme.snappy) {
                        selectedDay = nil
                    }
                } label: {
                    Text(monthListTitle + " 모두 보기")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SoftPressButtonStyle())
            }
        }
    }

    private var listTitle: String {
        selectedDay.map { DateText.monthDayLong($0) } ?? monthListTitle
    }

    /// "이번 달 구독", 다른 달이면 "1월 구독"
    private var monthListTitle: String {
        (month == store.currentMonth ? "이번 달" : DateText.monthShort(month)) + " " + scopeName
    }

    private func open(_ item: RecurringMonthItem) {
        if let transactionID = item.transactionID {
            nestedSheet = .transaction(.edit(id: transactionID))
        } else {
            nestedSheet = .recurring(.edit(id: item.ruleID))
        }
    }

    // MARK: - Empty

    private var emptyState: some View {
        VStack {
            Spacer(minLength: 0)
            EmptyStateView(
                symbol: "calendar",
                title: "아직 등록한 구독이 없어요",
                message: "넷플릭스나 유튜브처럼 매달 나가는 돈을 등록하면 언제 나가는지 달력에 보여 드려요",
                actionTitle: "구독 추가"
            ) {
                nestedSheet = .recurring(.create(kind: .expense))
            }
            Spacer(minLength: 0)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
    }
}

// MARK: - Month grid

/// 캘린더 탭과 같은 칸 너비와 숫자 크기. 세로는 그 안에 든 것에 맞춰 줄였다 (사용자 요청 2026-12-31)
private enum SubscriptionGridStyle {
    static let rowHeight: CGFloat = 70
    /// 로고 자리의 한 변. 로고는 여기서 조금 작게 그려져 20이 된다 (`LedgerIcon.logoShare`)
    static let iconSize: CGFloat = 23
}

/// 한 달 달력. 나가는 날에는 숫자 아래에 금액과 서비스 로고가 있다.
private struct SubscriptionMonthGrid: View {
    let weeks: [[DayKey?]]
    let items: [RecurringMonthItem]
    let holidays: Set<DayKey>
    let today: DayKey
    let selectedDay: DayKey?
    let onSelect: (DayKey) -> Void

    @Environment(AppStore.self) private var store

    var body: some View {
        let byDay = Dictionary(grouping: items, by: \.day)
        VStack(spacing: 0) {
            ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                HStack(spacing: 0) {
                    ForEach(Array(week.enumerated()), id: \.offset) { _, day in
                        if let day {
                            cell(day, items: byDay[day] ?? [])
                        } else {
                            Color.clear
                        }
                    }
                }
                .frame(height: SubscriptionGridStyle.rowHeight)
            }
        }
    }

    @ViewBuilder
    private func cell(_ day: DayKey, items: [RecurringMonthItem]) -> some View {
        if items.isEmpty {
            cellContent(day, items: [])
                .accessibilityHidden(true)
        } else {
            Button {
                onSelect(day)
            } label: {
                cellContent(day, items: items)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SoftPressButtonStyle(scale: 0.94))
            .accessibilityLabel(label(day, items: items))
            .accessibilityAddTraits(day == selectedDay ? .isSelected : [])
        }
    }

    private func cellContent(_ day: DayKey, items: [RecurringMonthItem]) -> some View {
        VStack(spacing: 0) {
            // 오늘과 고른 날은 캘린더 탭과 같은 동그라미
            CalDayBadge(
                day: day.day,
                isToday: day == today,
                isSelected: day == selectedDay,
                numberColor: numberColor(day),
                fontSize: 12,
                height: 20,
                diameter: 22
            )
            if !items.isEmpty {
                Text(amountText(items))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(items.contains { $0.isApplied } ? Theme.textSecondary : Theme.textTertiary)
                    .shrinksOnlyIfNeeded(0.7)
                    .frame(height: 14)
                    .padding(.bottom, 1)
                icons(items)
                    .frame(height: SubscriptionGridStyle.iconSize)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 4)
    }

    private func numberColor(_ day: DayKey) -> Color {
        Theme.dayNumberColor(weekday: day.weekday(calendar: store.calendar), isHoliday: holidays.contains(day))
    }

    /// 줄이지 않은 금액: "-23,200" (사용자 요청 2026-12-31. 아직 나가지 않은 날은 색이 옅다)
    private func amountText(_ items: [RecurringMonthItem]) -> String {
        TransactionKind.expense.sign + WonFormat.number(items.reduce(0) { $0 + $1.amount })
    }

    /// 둘까지는 겹치지 않게 나란히, 셋부터는 하나와 남은 수 "+2" (사용자 요청 2026-12-31)
    private func icons(_ items: [RecurringMonthItem]) -> some View {
        HStack(spacing: 1) {
            ForEach(items.prefix(items.count > 2 ? 1 : 2)) { item in
                icon(item, size: SubscriptionGridStyle.iconSize)
            }
            if items.count > 2 {
                Text(verbatim: "+" + String(items.count - 1))
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize()
            }
        }
    }

    private func icon(_ item: RecurringMonthItem, size: CGFloat) -> some View {
        LedgerIcon(
            title: item.title,
            category: store.category(item.categoryID),
            kind: item.kind,
            size: size,
            isUpcoming: !item.isApplied
        )
    }

    private func label(_ day: DayKey, items: [RecurringMonthItem]) -> String {
        let names: [String] = items.map { item in
            let name = LedgerCopy.title(item.title, category: store.category(item.categoryID), kind: item.kind)
            return name + " " + WonFormat.full(item.amount) + (!item.isApplied ? " 예정" : "")
        }
        return DateText.monthDayLong(day) + ", " + names.joined(separator: ", ")
    }
}

// MARK: - Row

/// [아이콘] 넷플릭스                 -17,000원
///          25일 · 국민카드
/// 가계부의 한 줄(`TransactionRow`)과 같은 배치. 아직이면 뒤에 "결제 예정"을 붙인다
private struct SubscriptionRow: View {
    let item: RecurringMonthItem
    let category: LedgerCategory?
    let methodName: String?
    let action: () -> Void

    private var isSkipped: Bool { item.status == .skipped }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                LedgerIcon(
                    title: item.title,
                    category: category,
                    kind: item.kind,
                    isUpcoming: !item.isApplied
                )
                    .opacity(isSkipped ? 0.45 : 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(LedgerCopy.title(item.title, category: category, kind: item.kind))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(isSkipped ? Theme.textSecondary : Theme.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    detail
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .shrinksOnlyIfNeeded(0.8)
                }
                Spacer(minLength: 8)
                AmountText(
                    item.amount,
                    kind: item.kind,
                    showsSign: true,
                    size: Theme.rowAmountSize,
                    weight: .regular,
                    isPending: !item.isApplied,
                    color: isSkipped ? Theme.textTertiary : nil,
                    keepsSize: true
                )
                .layoutPriority(1)
            }
            .padding(.vertical, 7)
            .frame(minHeight: 51)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(RowPressButtonStyle())
    }

    /// "23일 · 현금", 아직이면 "23일 · 현금 · 결제 예정"
    private var detail: Text {
        let place = Text([String(item.day.day) + "일", methodName].compactMap { $0 }.joined(separator: " · "))
        if isSkipped {
            return place + Text(verbatim: " · ") + Text("이번만 건너뜀")
        }
        guard !item.isApplied else { return place }
        return place + Text(verbatim: " · ")
            + Text("결제 예정").fontWeight(.semibold).foregroundStyle(Theme.accentText)
    }
}
