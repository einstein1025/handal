import SwiftUI

// MARK: - CalendarScreen

/// 캘린더 탭.
/// - 머리글: 큰 "12월" + 연도(누르면 달 고르기)와 그 달 지출·수입 한 줄, 오른쪽에 "오늘"·검색·추가(+).
///   추가 버튼은 떠 있는 + 대신 머리글에 둔다. 높이를 꽉 채운 달력에서 떠 있는 버튼은
///   마지막 주의 금·토 칸(날짜·일정·금액)을 가리기 때문이다 (Apple 캘린더와 같은 자리).
/// - 요일 줄(설정의 한 주 시작 요일 반영) 아래, 남은 높이를 꽉 채우는 월 격자.
/// - 좌우로 넘기면 달이 바뀐다 (`router.month` 와 양방향으로 맞춘다).
/// - 날짜를 누르면 하루 상세, 길게 누르면 그 날에 바로 추가.
struct CalendarScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router

    @State private var showsMonthPicker = false

    init() {}

    var body: some View {
        VStack(spacing: 0) {
            header
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            weekdayHeader
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            CalMonthPager(initialMonth: router.month, currentMonth: store.currentMonth)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                // 카드 아래 여백은 넘기는 영역 바깥에 둔다. 넘기는 영역이 탭 바 쪽 안전 영역에 닿지 않아
                // 스크롤 뷰가 위아래 여백을 따로 붙이지 않는다 (달 페이지 높이 = 보이는 높이).
                .padding(.bottom, CalGridStyle.pageInset)
        }
        .background(Theme.background.ignoresSafeArea())
        .sheet(isPresented: $showsMonthPicker) {
            MonthPickerSheet(month: monthSelection, currentMonth: store.currentMonth)
                .shellSecurityCurtain()
        }
        .shellClosesLocalSheets {
            showsMonthPicker = false
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            titleRow
            if store.settings.showAmountsInCalendar {
                CalMonthSummaryLine(
                    month: router.month,
                    parts: monthParts,
                    emptyText: monthEmptyText
                )
                .padding(.leading, 20)
                .padding(.trailing, 16)
            }
        }
        .padding(.top, 4)
    }

    private var titleRow: some View {
        HStack(alignment: .center, spacing: 6) {
            monthTitleButton
            Spacer(minLength: 8)
            JumpToTodayButton("오늘", isActive: isAwayFromToday, inactiveBackground: Theme.card) {
                router.goToToday(now: store.now)
            }
            GlyphCircleButton("magnifyingglass", label: "검색", style: .raised) {
                router.present(.search)
            }
            CalAddMenuButton { kind in
                router.quickAdd(kind)
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
    }

    private var monthTitleButton: some View {
        Button {
            showsMonthPicker = true
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(DateText.monthShort(router.month))
                    .font(Theme.largeTitleFont)
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .contentTransition(.numericText(value: Double(router.month.index)))
                Text(verbatim: String(router.month.year))
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .contentTransition(.numericText(value: Double(router.month.year)))
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.textTertiary)
                    .accessibilityHidden(true)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
        .animation(Theme.snappy, value: router.month)
        .layoutPriority(1)
        .accessibilityLabel(DateText.monthTitle(router.month))
        .accessibilityHint("다른 달을 골라요")
    }

    /// 다른 달을 보고 있거나 오늘이 아닌 날을 골랐으면 "오늘" 버튼을 진하게
    private var isAwayFromToday: Bool {
        router.month != store.currentMonth || router.selectedDay != store.today
    }

    /// 달 고르기 결과는 `goTo(month:)` 로 넘겨 선택한 날도 함께 맞춘다.
    private var monthSelection: Binding<MonthKey> {
        Binding(
            get: { router.month },
            set: { newMonth in router.goTo(month: newMonth, now: store.now) }
        )
    }

    // MARK: Month summary

    /// 머리글 아래 한 줄: 실제 지출(·수입)이 있으면 그것, 없으면 예정 금액.
    /// (다음 달 이후는 모두 예정이라 자연스럽게 "예정 지출 · 예정 수입"이 된다.)
    private var monthParts: [CalMonthTotalsPart] {
        let ledger = store.ledger(for: router.month)
        var parts: [CalMonthTotalsPart] = []
        if ledger.expenseTotal > 0 || ledger.incomeTotal > 0 {
            parts.append(CalMonthTotalsPart(id: "expense", label: "지출", amount: ledger.expenseTotal, kind: .expense, isPending: false))
            if ledger.incomeTotal > 0 {
                parts.append(CalMonthTotalsPart(id: "income", label: "수입", amount: ledger.incomeTotal, kind: .income, isPending: false))
            }
            return parts
        }
        if ledger.pendingExpenseTotal > 0 {
            parts.append(CalMonthTotalsPart(id: "pendingExpense", label: "예정 지출", amount: ledger.pendingExpenseTotal, kind: .expense, isPending: true))
        }
        if ledger.pendingIncomeTotal > 0 {
            parts.append(CalMonthTotalsPart(id: "pendingIncome", label: "예정 수입", amount: ledger.pendingIncomeTotal, kind: .income, isPending: true))
        }
        return parts
    }

    private var monthEmptyText: String {
        let current = store.currentMonth
        if router.month > current {
            return "예정된 내역이 없어요"
        }
        if router.month == current {
            return "아직 이번 달 기록이 없어요"
        }
        return "이 달은 기록이 없어요"
    }

    // MARK: Weekday row

    private var weekdayHeader: some View {
        HStack(spacing: 0) {
            ForEach(store.weekdayOrder, id: \.self) { weekday in
                Text(DateText.weekdaySymbol(weekday))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(weekdayColor(weekday))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, CalGridStyle.pageInset)
        .padding(.top, 6)
        .padding(.bottom, 6)
        .accessibilityHidden(true)
    }

    private func weekdayColor(_ weekday: Int) -> Color {
        switch weekday {
        case 1: return Theme.sunday
        case 7: return Theme.saturday
        default: return Theme.textSecondary
        }
    }
}

// MARK: - Header pieces

/// 머리글 아래 "지출 652,300원 · 수입 +500,000원" 한 줄.
/// 길면 "65.2만원" 같은 짧은 표기로 바꾸고, 그래도 넘치면 살짝 줄인다 (잘리지 않는다).
private struct CalMonthSummaryLine: View {
    let month: MonthKey
    let parts: [CalMonthTotalsPart]
    let emptyText: String

    var body: some View {
        content
            .font(.footnote)
            .frame(maxWidth: .infinity, minHeight: 20, alignment: .leading)
            .animation(Theme.snappy, value: parts)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder
    private var content: some View {
        if parts.isEmpty {
            Text(emptyText)
                .foregroundStyle(Theme.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        } else {
            ViewThatFits(in: .horizontal) {
                partsLine(compact: false)
                partsLine(compact: true)
                    .minimumScaleFactor(0.7)
            }
        }
    }

    private func partsLine(compact: Bool) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
                if index > 0 {
                    Text(verbatim: "·")
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.horizontal, 6)
                }
                Text(part.label)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.trailing, 4)
                Text(verbatim: amountText(part, compact: compact))
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(amountColor(part))
                    .contentTransition(.numericText(value: Double(part.amount)))
            }
        }
        .lineLimit(1)
    }

    private func amountText(_ part: CalMonthTotalsPart, compact: Bool) -> String {
        let base = compact ? WonFormat.compact(part.amount) + "원" : WonFormat.full(part.amount)
        return part.kind == .income ? "+" + base : base
    }

    private func amountColor(_ part: CalMonthTotalsPart) -> Color {
        if part.isPending { return Theme.textSecondary }
        return part.kind == .income ? Theme.income : Theme.textPrimary
    }

    private var accessibilityText: String {
        let title = DateText.monthShort(month)
        guard !parts.isEmpty else { return title + ", " + emptyText }
        let spoken = parts.map { part in
            part.label + " " + WonFormat.full(part.amount)
        }
        return title + " " + spoken.joined(separator: ", ")
    }
}

private struct CalMonthTotalsPart: Identifiable, Hashable {
    var id: String
    var label: String
    var amount: Won
    var kind: TransactionKind
    var isPending: Bool
}

/// 머리글의 + 버튼: 지출 입력 / 수입 입력 / 일정 추가 (선택한 날짜로)
private struct CalAddMenuButton: View {
    let onSelect: (QuickAddKind) -> Void

    @State private var selectionCount = 0

    init(onSelect: @escaping (QuickAddKind) -> Void) {
        self.onSelect = onSelect
    }

    var body: some View {
        Menu {
            menuButton(.expense, title: "지출 입력")
            menuButton(.income, title: "수입 입력")
            Divider()
            menuButton(.event, title: "일정 추가")
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Theme.textOnAccent)
                .frame(width: 36, height: 36)
                .background(Theme.accent, in: Circle())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .menuOrder(.fixed)
        .accessibilityLabel("추가")
        .accessibilityHint("고른 날짜에 지출, 수입, 일정을 추가할 수 있어요")
        .sensoryFeedback(.impact(weight: .light), trigger: selectionCount)
    }

    private func menuButton(_ kind: QuickAddKind, title: String) -> some View {
        Button {
            selectionCount += 1
            onSelect(kind)
        } label: {
            Label(title, systemImage: kind.systemImage)
        }
    }
}

// MARK: - New entry date

/// 특정 날에 새로 추가할 때의 기본 시각: 오늘이면 지금, 다른 날이면 그 날의 지금과 같은 시·분.
enum CalQuickDate {
    static func date(for day: DayKey, calendar: Calendar, now: Date = Date()) -> Date {
        let today = DayKey(date: now, calendar: calendar)
        if day == today {
            return now
        }
        return CalendarMath.combine(day: day, timeOf: now, calendar: calendar)
    }
}

// MARK: - Month pager

/// 가로로 넘기는 달 페이지 (기준 달 ± 120개월).
///
/// `router.month` 와의 동기화:
/// - 사용자가 넘기면 `scrollPosition` 이 바뀌고 → `router.goTo(month:)`.
/// - 다른 곳(오늘 버튼, 달 고르기, 하루 상세의 ‹ ›, 가계부 탭, 딥링크)에서 `router.month` 가 바뀌면
///   → 애니메이션 없이 그 페이지로 (`scrollPosition` 과 `scrollTo` 를 함께 써서 확실히 옮긴다).
/// 두 방향 모두 값이 같으면 아무것도 하지 않으므로 서로를 계속 부르지 않고,
/// 사용자가 넘기는 중에는 위치가 이미 같아서 스크롤을 건드리지 않는다.
/// 처음 나타난 직후 잠깐은 스크롤 위치 변화를 무시한다 (첫 배치 중의 위치 보고로 달이 바뀌지 않게).
private struct CalMonthPager: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router

    static let radius = 120
    static let pageCount = radius * 2 + 1

    /// 페이지 번호 radius 에 해당하는 달
    @State private var anchor: MonthKey
    /// 보이는 페이지 번호
    @State private var position: Int?
    @State private var isSyncEnabled = false
    @State private var didSetUp = false

    init(initialMonth: MonthKey, currentMonth: MonthKey) {
        let offset = currentMonth.months(to: initialMonth)
        if abs(offset) <= CalMonthPager.radius {
            _anchor = State(initialValue: currentMonth)
            _position = State(initialValue: CalMonthPager.radius + offset)
        } else {
            _anchor = State(initialValue: initialMonth)
            _position = State(initialValue: CalMonthPager.radius)
        }
    }

    /// `scrollTo` 기준점: 세로는 페이지 위 끝을 보이는 영역 위 끝에 맞춘다.
    /// 높이가 잠깐 어긋나도(실행 직후 탭 바 여백이 정해지는 동안) 첫 주가 위로 밀려 가려지지 않게 한다.
    private static let alignAnchor: UnitPoint = .top

    var body: some View {
        let liveIndex = index(of: router.month)
        let selectedDay = router.selectedDay
        return GeometryReader { geometry in
            let pageSize = geometry.size
            // 크기를 아직 모르는 첫 배치에서는 그리지 않는다 (폭 0 페이지 241개가 한꺼번에 만들어지지 않게)
            if pageSize.width > 1, pageSize.height > 1 {
                pager(pageSize: pageSize, liveIndex: liveIndex, selectedDay: selectedDay)
            }
        }
    }

    private func pager(pageSize: CGSize, liveIndex: Int, selectedDay: DayKey) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(0..<CalMonthPager.pageCount, id: \.self) { index in
                        CalMonthPage(
                            month: month(at: index),
                            isLive: abs(index - liveIndex) <= 1,
                            selectedDay: selectedDay,
                            onSelect: { day in select(day) },
                            onAdd: { kind, day in add(kind, on: day) }
                        )
                        // 페이지 = 잰 자리 크기 그대로 (안전 영역 계산에 맡기지 않는다)
                        .frame(width: pageSize.width, height: pageSize.height)
                    }
                }
                .scrollTargetLayout()
            }
            .frame(width: pageSize.width, height: pageSize.height)
            .scrollTargetBehavior(.paging)
            .scrollBounceBehavior(.basedOnSize, axes: .vertical)
            // 가운데 기준: 앞·뒤 어느 쪽으로 넘겨도 절반을 넘겼을 때 달이 바뀐다 (살짝 끌기만 해도 바뀌지 않게).
            .scrollPosition(id: $position, anchor: .center)
            .scrollIndicators(.hidden)
            .onAppear {
                setUp(proxy: proxy)
            }
            .onChange(of: position) { _, newValue in
                handleScroll(to: newValue)
            }
            .onChange(of: router.month) { _, newMonth in
                handleRouterMonth(newMonth, proxy: proxy)
            }
            // 자리 크기가 바뀌면(실행 직후, 금액 줄 켜고 끄기, 글자 크기) 페이지를 다시 맞춘다.
            .onChange(of: pageSize) { _, _ in
                align(to: router.month, proxy: proxy, force: true)
            }
        }
    }

    // MARK: Index math

    private func month(at index: Int) -> MonthKey {
        anchor.adding(months: index - CalMonthPager.radius)
    }

    /// 범위를 벗어나도 그대로 돌려준다 (그리기 판단용)
    private func index(of month: MonthKey) -> Int {
        CalMonthPager.radius + anchor.months(to: month)
    }

    // MARK: Sync

    private func setUp(proxy: ScrollViewProxy) {
        // 다른 탭(가계부)에 있는 동안 달이 바뀌었을 수 있다 → 나타날 때마다 그 달 페이지로 다시 맞춘다.
        align(to: router.month, proxy: proxy, force: true)
        guard !didSetUp else { return }
        didSetUp = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            isSyncEnabled = true
            // 그동안 위치가 어긋났다면 router 쪽에 맞춘다.
            align(to: router.month, proxy: proxy, force: false)
        }
    }

    /// 사용자가 넘겨서 페이지가 바뀌었을 때
    private func handleScroll(to newValue: Int?) {
        guard isSyncEnabled, let newValue else { return }
        let target = month(at: newValue)
        guard target != router.month else { return }
        router.goTo(month: target, now: store.now)
    }

    /// router.month 가 바뀌었을 때 (넘김의 결과이든 다른 곳에서 바꾼 것이든)
    private func handleRouterMonth(_ newMonth: MonthKey, proxy: ScrollViewProxy) {
        if router.tab == .calendar && router.sheet == nil {
            Haptics.selection()
        }
        align(to: newMonth, proxy: proxy, force: false)
    }

    /// 그 달 페이지로 애니메이션 없이 옮긴다. 범위(±120개월)를 벗어나면 그 달을 새 기준으로 삼는다.
    /// force 면 위치 값이 같아도 스크롤 뷰를 그 페이지에 다시 맞춘다 (화면에 다시 나타날 때).
    private func align(to target: MonthKey, proxy: ScrollViewProxy, force: Bool) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            let offset = anchor.months(to: target)
            let targetIndex: Int
            if abs(offset) > CalMonthPager.radius {
                anchor = target
                targetIndex = CalMonthPager.radius
            } else {
                targetIndex = CalMonthPager.radius + offset
            }
            let changed = position != targetIndex
            if changed {
                position = targetIndex
            }
            if changed || force {
                proxy.scrollTo(targetIndex, anchor: CalMonthPager.alignAnchor)
            }
        }
    }

    // MARK: Actions

    private func select(_ day: DayKey) {
        router.showDay(day)
    }

    private func add(_ kind: QuickAddKind, on day: DayKey) {
        router.selectedDay = day
        let date = CalQuickDate.date(for: day, calendar: store.calendar)
        router.present(AppRouter.createSheet(for: kind, date: date))
    }
}
