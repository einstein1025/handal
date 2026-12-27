import SwiftUI

/// 구독 달력: 매달 나가는 구독이 며칠에 나가는지 달력과 목록으로 본다 (사용자 요청 2026-12-27).
/// 원래 달력과 섞이지 않게 따로 뜨는 창이다. 캘린더의 "구독" 버튼과 가계부의 고정 지출 카드에서 연다.
///
/// 위에서부터: 달 넘기기 + 그 달에 나가는 돈 → 구독 / 고정 지출 전체 → 날짜 칸에 금액과 서비스 로고가 있는 달력 → 날짜순 목록.
/// 이미 나간 것은 색이 찬 동그라미, 아직 안 나간 것은 점선 동그라미 (`LedgerIcon`).
/// 날짜를 누르면 목록에 그날 것만 남는다. 줄을 누르면 고칠 수 있다.
struct SubscriptionCalendarView: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss

    /// 보고 있는 달 (좌우로 넘기면 바뀐다)
    @State private var position: MonthKey?
    @State private var scope: SubscriptionScope? = nil
    @State private var selectedDay: DayKey? = nil
    @State private var nestedSheet: AppSheet?

    private let initialMonth: MonthKey

    /// - Parameter month: 처음 보여 줄 달
    init(month: MonthKey) {
        self.initialMonth = month
        self._position = State(initialValue: month)
    }

    private var month: MonthKey { position ?? initialMonth }

    var body: some View {
        VStack(spacing: 0) {
            header
            if hasAnyRule {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        monthRow
                            .padding(.leading, 20)
                            .padding(.trailing, 12)
                        if hasBothScopes {
                            SegmentedPicker(selection: scopeBinding, options: SubscriptionScope.allCases) { $0.title }
                                .padding(.horizontal, 20)
                                .padding(.top, 14)
                        }
                        weekdayRow
                            .padding(.horizontal, SubscriptionGridStyle.sidePadding)
                            .padding(.top, 18)
                        pager
                        list
                            .padding(.horizontal, 20)
                            .padding(.top, 18)
                    }
                    .padding(.top, 8)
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

    /// 구독도 있고 구독이 아닌 고정 지출도 있을 때만 둘을 나눠 고르게 한다
    private var hasBothScopes: Bool {
        let rules = store.data.recurringRules.filter { $0.kind == .expense }
        let count = rules.filter { isSubscription(title: $0.title, categoryID: $0.categoryID) }.count
        return count > 0 && count < rules.count
    }

    /// 고른 적이 없으면 구독부터. 구독이 하나도 없으면 고정 지출을 모두 보여 준다.
    private var activeScope: SubscriptionScope {
        hasBothScopes ? (scope ?? .subscriptions) : .all
    }

    private var scopeBinding: Binding<SubscriptionScope> {
        Binding(
            get: { activeScope },
            set: { newValue in
                scope = newValue
                selectedDay = nil
            }
        )
    }

    /// 그 달에 나가는 것들 (날짜순). 멈춰 둔 것은 빼고, 이번 달만 건너뛴 것은 목록에만 흐리게 남긴다.
    private func items(in month: MonthKey) -> [RecurringMonthItem] {
        store.recurringEntries(in: month).filter { item in
            guard item.kind == .expense, item.status != .paused else { return false }
            return activeScope == .all || isSubscription(title: item.title, categoryID: item.categoryID)
        }
    }

    private var bounds: ClosedRange<MonthKey> {
        let first = min(store.currentMonth.adding(months: -12), initialMonth)
        let last = max(store.currentMonth.adding(months: 12), initialMonth)
        return first...last
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 4) {
            Text(hasSubscription || !hasAnyRule ? "구독 달력" : "고정 지출 달력")
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            GlyphCircleButton("plus", label: "고정 지출 추가", diameter: 32) {
                nestedSheet = .recurring(.create(kind: .expense))
            }
            GlyphCircleButton("xmark", label: "닫기", diameter: 32) {
                dismiss()
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .padding(.top, 18)
    }

    /// "12월에 나가는 구독 / 57,990원" + ‹ ›
    private var monthRow: some View {
        let current = items(in: month).filter { $0.status != .skipped }
        let total = current.reduce(0) { $0 + $1.amount }
        return HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(DateText.monthTitle(month, hidingYear: store.currentMonth.year) + "에 나가는 " + scopeName)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .shrinksOnlyIfNeeded(0.8)
                AmountText(total, size: 24, weight: .bold, minimumScale: 0.6)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            if month != store.currentMonth {
                JumpToTodayButton("이번 달") {
                    move(to: store.currentMonth)
                }
                .transition(.opacity)
            }
            MonthStepButtons(month: monthBinding, bounds: bounds)
        }
        .animation(Theme.quick, value: month == store.currentMonth)
    }

    private var scopeName: String {
        if hasBothScopes { return activeScope == .subscriptions ? "구독" : "고정 지출" }
        return hasSubscription ? "구독" : "고정 지출"
    }

    private var monthBinding: Binding<MonthKey> {
        Binding(get: { month }, set: { move(to: $0) })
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
                    .foregroundStyle(weekday == 1 ? Theme.sunday : (weekday == 7 ? Theme.saturday : Theme.textSecondary))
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
                        .padding(.horizontal, SubscriptionGridStyle.sidePadding)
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
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(listTitle(count: visible.count))
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if selectedDay != nil {
                    Button {
                        withAnimation(Theme.snappy) {
                            selectedDay = nil
                        }
                    } label: {
                        Text("전체 보기")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.textSecondary)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(SoftPressButtonStyle())
                }
            }
            .frame(minHeight: 44)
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
                    methodName: store.paymentMethod(item.paymentMethodID).map { LedgerCopy.methodName($0) },
                    today: store.today
                ) {
                    open(item)
                }
            }
        }
    }

    private func listTitle(count: Int) -> String {
        if let selectedDay {
            return DateText.monthDayLong(selectedDay)
        }
        return count > 0 ? "나가는 날 순서" : DateText.monthShort(month)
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

// MARK: - Scope

enum SubscriptionScope: Hashable, CaseIterable {
    case subscriptions
    case all

    var title: String {
        switch self {
        case .subscriptions: return "구독"
        case .all: return "고정 지출 전체"
        }
    }
}

// MARK: - Month grid

private enum SubscriptionGridStyle {
    static let rowHeight: CGFloat = 80
    static let sidePadding: CGFloat = 10
    static let iconSize: CGFloat = 32
    static let pairedIconSize: CGFloat = 26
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
            Text(verbatim: String(day.day))
                .font(.system(size: 15, weight: day == today ? .bold : .medium))
                .monospacedDigit()
                .foregroundStyle(numberColor(day))
                .frame(width: 28, height: 21)
                .background {
                    if day == today {
                        // 캘린더 탭과 같은 동그라미
                        Circle()
                            .fill(Theme.today)
                            .frame(width: 25, height: 25)
                    }
                }
            if !items.isEmpty {
                Text(amountText(items))
                    .font(.system(size: 11.5, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .shrinksOnlyIfNeeded(0.8)
                    .frame(height: 15)
                    .padding(.bottom, 3)
                icons(items)
                    .frame(height: SubscriptionGridStyle.iconSize)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 4)
        .background {
            if day == selectedDay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.elevated)
                    .padding(.horizontal, 2)
                    .padding(.bottom, 2)
            }
        }
    }

    private func numberColor(_ day: DayKey) -> Color {
        if day == today { return Theme.textOnAccent }
        return Theme.dayNumberColor(weekday: day.weekday(calendar: store.calendar), isHoliday: holidays.contains(day))
    }

    /// 이미 나간 돈은 "-1.7만", 아직이면 "1.7만"
    private func amountText(_ items: [RecurringMonthItem]) -> String {
        let total = items.reduce(0) { $0 + $1.amount }
        let isWaiting = items.allSatisfy { !$0.isApplied }
        return isWaiting ? WonFormat.compact(total) : WonFormat.compactSigned(total, kind: .expense)
    }

    /// 하나면 크게, 둘 이상이면 앞의 둘을 겹치고 남은 수를 적는다
    @ViewBuilder
    private func icons(_ items: [RecurringMonthItem]) -> some View {
        if items.count == 1 {
            icon(items[0], size: SubscriptionGridStyle.iconSize)
        } else if items.count > 1 {
            ZStack {
                icon(items[1], size: SubscriptionGridStyle.pairedIconSize)
                    .offset(x: 9, y: 3)
                icon(items[0], size: SubscriptionGridStyle.pairedIconSize)
                    .background {
                        // 겹친 동그라미 사이를 바탕색으로 띄운다
                        Circle()
                            .fill(Theme.background)
                            .padding(-1.5)
                    }
                    .offset(x: -7, y: -2)
            }
            .overlay(alignment: .bottomTrailing) {
                if items.count > 2 {
                    Text(verbatim: "+" + String(items.count - 2))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 4)
                        .frame(height: 15)
                        .background(Theme.background, in: Capsule())
                        .offset(x: 17, y: 8)
                }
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

/// [아이콘] 넷플릭스                 17,000원
///          25일 금요일 · 3일 뒤        국민카드
private struct SubscriptionRow: View {
    let item: RecurringMonthItem
    let category: LedgerCategory?
    let methodName: String?
    let today: DayKey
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
                VStack(alignment: .leading, spacing: 3) {
                    Text(LedgerCopy.title(item.title, category: category, kind: item.kind))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(isSkipped ? Theme.textSecondary : Theme.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    dayLine
                        .font(.footnote)
                        .shrinksOnlyIfNeeded(0.8)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 3) {
                    AmountText(
                        item.amount,
                        size: 16,
                        weight: .semibold,
                        color: isSkipped ? Theme.textTertiary : Theme.textPrimary,
                        keepsSize: true
                    )
                    if let methodName {
                        Text(methodName)
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                    }
                }
                .layoutPriority(1)
            }
            .padding(.vertical, 8)
            .frame(minHeight: Theme.rowHeight)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(RowPressButtonStyle())
    }

    private var dayLine: Text {
        let day = Text(DateText.dayWithWeekday(item.day)).foregroundStyle(Theme.textSecondary)
        let dot = Text(verbatim: " · ").foregroundStyle(Theme.textTertiary)
        if isSkipped {
            return day + dot + Text("이번만 건너뜀").foregroundStyle(Theme.textSecondary)
        }
        let left = today.days(to: item.day)
        if item.isApplied {
            return day + dot + Text(left == 0 ? "오늘 나갔어요" : "나갔어요").foregroundStyle(Theme.textSecondary)
        }
        let phrase: String
        switch left {
        case 0: phrase = "오늘"
        case 1: phrase = "내일"
        default: phrase = String(left) + "일 뒤"
        }
        // 일주일 안에 나갈 것은 눈에 띄게
        return day + dot + Text(phrase)
            .fontWeight(left <= 7 ? .semibold : .regular)
            .foregroundStyle(left <= 7 ? Theme.accentText : Theme.textSecondary)
    }
}
