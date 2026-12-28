import SwiftUI

// MARK: - CalendarScreen

/// 캘린더 탭.
/// - 머리글: "2026년 12월"(누르면 달 고르기, 가계부와 같은 모양) 옆에 "오늘", 오른쪽에 보기 방식·검색·추가(+)를 한데 담은
///   둥근 막대. 그 아래 그 달 지출·수입 한 줄과 "구독" (사용자가 준 시안 v4.3, 2026-12-29).
///   추가 버튼은 떠 있는 + 대신 머리글에 둔다. 떠 있는 버튼은 마지막 주의 칸(날짜·일정·금액)을 가리기 때문이다
///   (Apple 캘린더와 같은 자리).
/// - 요일 줄(설정의 한 주 시작 요일 반영) 아래의 월 격자와 고른 날의 내용. 카드로 감싸지 않고 화면 양 끝까지
///   편다 (사용자 요청 2026-12-23). 보기 방식은 상세형·스택형·목록 셋이고 고른 것을 기억한다.
/// - 좌우로 넘기면 달이 바뀐다 (`MonthPager` 가 `router.month` 와 맞춘다).
/// - 날짜를 한 번 누르면 아래에 그 날이 나오고, 고른 날을 또 누르면 하루 창이 열린다. 길게 누르면 그 날에 바로 추가.
struct CalendarScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showsMonthPicker = false

    init() {}

    var body: some View {
        VStack(spacing: 0) {
            header
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            monthPages
        }
        .background(Theme.calendarBackground.ignoresSafeArea())
        .sheet(isPresented: $showsMonthPicker) {
            MonthPickerSheet(month: monthSelection, currentMonth: store.currentMonth)
                .shellSecurityCurtain()
        }
        .shellClosesLocalSheets {
            showsMonthPicker = false
        }
    }

    // MARK: Month pages

    /// 탭 바 밑으로 내용이 비치도록 화면 맨 아래까지 펴고, 탭 바에 가리는 높이는 페이지에 넘긴다 (가계부와 같다).
    /// 요일 줄은 페이지 위에 얹는다. 보기 방식을 바꿔도 넘기는 영역의 크기가 그대로라 달이 흔들리지 않는다.
    private var monthPages: some View {
        let style = calendarStyle
        return GeometryReader { geometry in
            let bottomInset = geometry.safeAreaInsets.bottom
            MonthPager(
                tab: .calendar,
                initialMonth: router.month,
                currentMonth: store.currentMonth,
                contentKey: CalendarStyle.allCases.firstIndex(of: style) ?? 0
            ) { month in
                CalMonthPage(month: month, style: style, bottomInset: bottomInset, textSize: textSize)
                    .equatable()
            }
            .overlay(alignment: .top) {
                if style != .list {
                    CalWeekdayRow(weekdays: store.weekdayOrder)
                        .transition(.opacity)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .ignoresSafeArea(.container, edges: .bottom)
        }
    }

    // MARK: View style

    private var calendarStyle: CalendarStyle { store.calendarStyle }

    private var styleSelection: Binding<CalendarStyle> {
        Binding(
            get: { calendarStyle },
            set: { newStyle in show(newStyle) }
        )
    }

    private func show(_ style: CalendarStyle) {
        guard style != calendarStyle else { return }
        Lab.mark("style tap " + style.rawValue)
        Haptics.selection()
        Lab.time("style update") {
            withAnimation(reduceMotion ? Theme.quick : Motion.settle) {
                store.updateSettings { $0.calendarStyle = style }
            }
        }
        Lab.mark("style done")
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            titleRow
            HStack(spacing: 8) {
                if store.settings.showAmountsInCalendar {
                    CalMonthSummaryLine(
                        month: router.month,
                        parts: monthParts,
                        emptyText: monthEmptyText
                    )
                } else {
                    Spacer(minLength: 0)
                }
                subscriptionButton
            }
            .padding(.top, 6)
            .padding(.horizontal, 20)
        }
        .padding(.top, 4)
    }

    /// 왼쪽에 달 이름과 "오늘", 오른쪽에 둥근 막대 하나. 자리가 모자라면 달 이름이 조금 작아진다.
    private var titleRow: some View {
        HStack(alignment: .center, spacing: 6) {
            MonthTitleButton(month: router.month) {
                showsMonthPicker = true
            }
            if isAwayFromToday {
                JumpToTodayButton("오늘") {
                    goToToday()
                }
                .transition(todayTransition)
            }
            Spacer(minLength: 0)
            toolbar
        }
        .padding(.horizontal, 20)
        .animation(reduceMotion ? Theme.quick : Motion.settle, value: isAwayFromToday)
    }

    private var todayTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.8, anchor: .leading))
    }

    /// 같은 달 안에서는 고른 날이 부드럽게 옮겨 가고, 다른 달이면 `MonthPager` 가 넘겨 준다
    private func goToToday() {
        guard router.month == store.currentMonth else {
            router.goToToday(now: store.now)
            return
        }
        withAnimation(reduceMotion ? Theme.quick : Motion.settle) {
            router.goToToday(now: store.now)
        }
    }

    /// 보기 방식 · 검색 · 추가. 흰 화면 위에서 살짝 떠 보이는 둥근 막대
    private var toolbar: some View {
        HStack(spacing: 0) {
            CalStyleMenu(selection: styleSelection)
            GlyphCircleButton("magnifyingglass", label: "검색", style: .plain, diameter: 38) {
                router.present(.search)
            }
            HeaderAddButton { kind in
                router.quickAdd(kind)
            }
        }
        .padding(.leading, 2)
        .background {
            CalToolbarSurface()
        }
    }

    /// 구독이 언제 나가는지만 따로 보는 달력을 연다. 원래 달력에는 섞지 않는다 (사용자 요청 2026-12-27)
    private var subscriptionButton: some View {
        let touchOutset = EdgeInsets(top: 5, leading: 8, bottom: 11, trailing: 8)
        return Button {
            router.present(.subscriptions(month: router.month))
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "repeat")
                    .font(.caption2.weight(.bold))
                Text("구독")
                    .font(.footnote.weight(.semibold))
            }
            .foregroundStyle(Theme.textPrimary)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(Theme.elevated, in: Capsule())
            // 눌리는 자리는 보이는 것보다 넓게 (높이 44pt). 바로 위 + 버튼을 가리지 않게 아래로 더 넓힌다
            .padding(touchOutset)
        }
        .buttonStyle(SoftPressButtonStyle())
        .padding(.top, -touchOutset.top)
        .padding(.bottom, -touchOutset.bottom)
        .padding(.horizontal, -touchOutset.leading)
        .accessibilityLabel("구독 달력")
        .accessibilityHint("구독이 며칠에 나가는지 봐요")
    }

    /// 다른 달을 보고 있거나 오늘이 아닌 날을 골랐을 때만 "오늘" 버튼을 보여 준다 (가계부와 같다)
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
}

// MARK: - Weekday row

/// 월 격자 위의 요일 한 줄. 달을 넘겨도 제자리에 있다. 높이는 페이지가 비워 둔 자리와 같다
private struct CalWeekdayRow: View {
    /// 1 = 일요일 … 7 = 토요일, 왼쪽부터
    let weekdays: [Int]

    @ScaledMetric(relativeTo: .caption2) private var height: CGFloat = CalPageLayout.weekdayRowHeight

    init(weekdays: [Int]) {
        self.weekdays = weekdays
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(weekdays, id: \.self) { weekday in
                Text(DateText.weekdaySymbol(weekday))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(weekday == 1 || weekday == 7 ? Theme.weekend : Theme.textSecondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.bottom, 4)
        .frame(height: height, alignment: .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Header pieces

/// 보기 방식 고르기: 상세형 · 스택형 · 목록. 지금 방식의 그림을 보여 주고, 메뉴에는 체크 표시가 붙는다
private struct CalStyleMenu: View {
    @Binding var selection: CalendarStyle

    var body: some View {
        Menu {
            Picker("보기 방식", selection: $selection) {
                ForEach(CalendarStyle.allCases) { style in
                    Label(style.displayName, systemImage: style.systemImage)
                        .tag(style)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: selection.systemImage)
                .symbolRenderingMode(.monochrome)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .menuOrder(.fixed)
        // 옆의 + 단추처럼 눌리면 작아졌다 튕긴다
        .menuStyle(.button)
        .buttonStyle(SoftPressButtonStyle(scale: 0.86))
        .accessibilityLabel("보기 방식")
        .accessibilityValue(selection.displayName)
        .accessibilityHint("상세형, 스택형, 목록 가운데 골라요")
    }
}

/// 머리글 단추들을 담는 흰 막대: 옅은 그림자와 머리카락 테두리만
private struct CalToolbarSurface: View {
    var body: some View {
        Capsule()
            // 흰 화면과 같은 흰색, 어두운 화면에서는 한 단계 밝은 회색
            .fill(Theme.widgetBackground)
            .shadow(color: Theme.floatingShadow, radius: 9, x: 0, y: 3)
            .overlay {
                Capsule()
                    .strokeBorder(Theme.floatingStroke, lineWidth: 0.5)
            }
            .padding(.vertical, 1)
            .accessibilityHidden(true)
    }
}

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

    /// 그 날을 고르고, 그 날짜로 적는 창을 연다 (날짜 칸을 길게 눌렀을 때, 달력 아래의 "지출 +")
    @MainActor
    static func present(_ kind: QuickAddKind, on day: DayKey, store: AppStore, router: AppRouter) {
        router.selectedDay = day
        router.present(AppRouter.createSheet(for: kind, date: date(for: day, calendar: store.calendar)))
    }
}
