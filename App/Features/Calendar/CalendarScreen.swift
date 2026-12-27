import SwiftUI

// MARK: - CalendarScreen

/// 캘린더 탭.
/// - 머리글: "2026년 12월"(누르면 달 고르기, 가계부와 같은 모양)과 그 달 지출·수입 한 줄, 오른쪽에 "오늘"·검색·추가(+).
///   추가 버튼은 떠 있는 + 대신 머리글에 둔다. 높이를 꽉 채운 달력에서 떠 있는 버튼은
///   마지막 주의 금·토 칸(날짜·일정·금액)을 가리기 때문이다 (Apple 캘린더와 같은 자리).
/// - 요일 줄(설정의 한 주 시작 요일 반영) 아래, 남은 높이를 꽉 채우는 월 격자.
///   카드로 감싸지 않고 화면 양 끝까지 편다 (사용자 요청 2026-12-23).
/// - 좌우로 넘기면 달이 바뀐다 (`MonthPager` 가 `router.month` 와 맞춘다).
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
            MonthPager(tab: .calendar, initialMonth: router.month, currentMonth: store.currentMonth) { month in
                CalMonthPage(
                    month: month,
                    onSelect: { day in router.showDay(day) },
                    onAdd: { kind, day in add(kind, on: day) }
                )
                .equatable()
            }
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                // 달력 아래 여백은 넘기는 영역 바깥에 둔다. 넘기는 영역이 탭 바 쪽 안전 영역에 닿지 않아
                // 스크롤 뷰가 위아래 여백을 따로 붙이지 않는다 (달 페이지 높이 = 보이는 높이).
                .padding(.bottom, CalGridStyle.bottomInset)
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

    /// 날짜를 길게 눌러 그 날에 바로 추가
    private func add(_ kind: QuickAddKind, on day: DayKey) {
        router.selectedDay = day
        let date = CalQuickDate.date(for: day, calendar: store.calendar)
        router.present(AppRouter.createSheet(for: kind, date: date))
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
            .padding(.leading, 20)
            .padding(.trailing, 16)
        }
        .padding(.top, 4)
    }

    private var titleRow: some View {
        HStack(alignment: .center, spacing: 6) {
            MonthTitleButton(month: router.month) {
                showsMonthPicker = true
            }
            .layoutPriority(1)
            Spacer(minLength: 8)
            if isAwayFromToday {
                JumpToTodayButton("오늘") {
                    router.goToToday(now: store.now)
                }
                .transition(.opacity)
            }
            GlyphCircleButton("magnifyingglass", label: "검색") {
                router.present(.search)
            }
            HeaderAddButton { kind in
                router.quickAdd(kind)
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .animation(Theme.quick, value: isAwayFromToday)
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

    // MARK: Weekday row

    private var weekdayHeader: some View {
        HStack(spacing: 0) {
            ForEach(store.weekdayOrder, id: \.self) { weekday in
                Text(DateText.weekdaySymbol(weekday))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(weekdayColor(weekday))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 4)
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
