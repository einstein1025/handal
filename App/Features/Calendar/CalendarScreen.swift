import SwiftUI
import UIKit

// MARK: - CalendarScreen

/// 캘린더 탭 (사용자가 만든 그림, 2026-12-31).
/// - 머리글: 달 이름 알약, 검색, 노란 + (`MonthBar`). 그 아래 그 달의 수입과 지출 (`MonthTotalsRow`). 둘 다 가계부와 똑같다.
///   추가는 + 하나로 한다. 고른 날에 적히고, 어느 날인지 메뉴 맨 위에 나온다.
/// - 그 아래 단추 줄: 월·주, 구독, 일정명 표시.
/// - "오늘" 버튼은 없다 (사용자 요청 2026-12-29). 열려 있는 캘린더 탭을 또 누르거나 달 고르기의 "이번 달"을 누르면
///   오늘로 돌아간다 (`CalToday`).
/// - 요일 줄(설정의 한 주 시작 요일 반영) 아래의 격자와 고른 날의 내용. 카드로 감싸지 않고 화면 양 끝까지
///   편다 (사용자 요청 2026-12-23). 늘 상세형으로 보여 준다. 보기 방식을 고르는 단추는 필요 없다는 의견으로 없앴으니
///   다시 넣지 않는다 (사용자 요청 2026-12-29). 전에 스택형이나 목록을 골라 둔 폰에서도 상세형이 나온다.
/// - 좌우로 넘기면 달(`MonthPager`)이나 주(`CalWeekPage`)가 바뀐다. 둘 다 `router.month` 와 맞춘다.
/// - 날짜를 한 번 누르면 아래에 그 날이 나오고, 고른 날을 또 누르면 하루 창이 열린다. 길게 누르면 그 날에 바로 추가.
struct CalendarScreen: View {
    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var textSize

    @State private var showsMonthPicker = false

    init() {}

    var body: some View {
        VStack(spacing: 0) {
            header
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            pages
        }
        .background(Theme.calendarBackground.ignoresSafeArea())
        .sheet(isPresented: $showsMonthPicker) {
            MonthPickerSheet(
                month: monthSelection,
                currentMonth: store.currentMonth,
                isAwayFromToday: router.selectedDay != store.today,
                onCurrentMonth: { CalToday.show(store: store, router: router) }
            )
            .shellSecurityCurtain()
        }
        .shellClosesLocalSheets {
            showsMonthPicker = false
        }
    }

    // MARK: Pages

    /// 탭 바 밑으로 내용이 비치도록 화면 맨 아래까지 펴고, 탭 바에 가리는 높이는 페이지에 넘긴다 (가계부와 같다).
    /// 요일 줄은 페이지 위에 얹는다.
    private var pages: some View {
        let showsNames = store.showsEventNamesInCalendar
        return GeometryReader { geometry in
            let bottomInset = geometry.safeAreaInsets.bottom
            ZStack(alignment: .top) {
                switch router.calendarScope {
                case .month:
                    monthPages(showsNames: showsNames, bottomInset: bottomInset)
                        .transition(.opacity)
                case .week:
                    CalWeekPage(showsNames: showsNames, bottomInset: bottomInset, textSize: textSize)
                        .transition(.opacity)
                }
            }
            .overlay(alignment: .top) {
                CalWeekdayRow(weekdays: store.weekdayOrder)
            }
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .ignoresSafeArea(.container, edges: .bottom)
        }
    }

    private func monthPages(showsNames: Bool, bottomInset: CGFloat) -> some View {
        MonthPager(
            tab: .calendar,
            initialMonth: router.month,
            currentMonth: store.currentMonth,
            contentKey: showsNames ? 1 : 0
        ) { month in
            CalMonthPage(
                month: month,
                style: .detail,
                showsNames: showsNames,
                bottomInset: bottomInset,
                textSize: textSize
            )
            .equatable()
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            MonthBar(
                month: monthSelection,
                dayTitle: DateText.monthDayLong(router.quickAddDay(now: store.now)),
                onTitleTap: { showsMonthPicker = true }
            ) { kind in
                router.quickAdd(kind)
            }
            if store.settings.showAmountsInCalendar {
                MonthTotalsRow(MonthTotals(store.ledger(for: router.month)))
                    .padding(.horizontal, 20)
                    .padding(.top, 14)
            }
            controls
                .padding(.horizontal, 20)
                .padding(.top, 8)
        }
    }

    /// 월·주, 구독, 일정명 표시. 보이는 높이는 28, 눌리는 높이는 44
    private var controls: some View {
        HStack(spacing: 8) {
            SegmentedPicker(selection: scopeSelection, options: CalendarScope.allCases, isCompact: true) { $0.title }
                .fixedSize()
            subscriptionButton
            Spacer(minLength: 4)
            Toggle("일정명 표시", isOn: showsNames)
                .toggleStyle(SmallSwitchStyle())
                .accessibilityHint("끄면 일정이 색 점으로 보여요")
        }
    }

    private var scopeSelection: Binding<CalendarScope> {
        Binding(
            get: { router.calendarScope },
            set: { scope in router.calendarScope = scope }
        )
    }

    private var showsNames: Binding<Bool> {
        Binding(
            get: { store.showsEventNamesInCalendar },
            set: { isOn in store.updateSettings { $0.showEventNamesInCalendar = isOn } }
        )
    }

    /// 구독이 언제 나가는지만 따로 보는 달력을 연다. 원래 달력에는 섞지 않는다 (사용자 요청 2026-12-27)
    private var subscriptionButton: some View {
        Button {
            router.present(.subscriptions(month: router.month))
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "repeat")
                    .font(.caption2.weight(.bold))
                Text("구독")
                    .font(.footnote.weight(.semibold))
            }
            .foregroundStyle(Theme.accentText)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 11)
            .frame(height: 28)
            .background(Theme.accentSoft, in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
        .accessibilityLabel("구독 달력")
        .accessibilityHint("구독이 며칠에 나가는지 봐요")
    }

    /// 달 고르기 결과는 `goTo(month:)` 로 넘겨 선택한 날도 함께 맞춘다.
    private var monthSelection: Binding<MonthKey> {
        Binding(
            get: { router.month },
            set: { newMonth in router.goTo(month: newMonth, now: store.now) }
        )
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
                    .foregroundStyle(Theme.weekdayLabelColor(weekday))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, CalPageLayout.sidePadding)
        .padding(.bottom, 4)
        .frame(height: height, alignment: .bottom)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Back to today

/// 오늘로 돌아가기: 열려 있는 캘린더 탭을 또 눌렀을 때(`ShellTabSelection`)와 달 고르기의 "이번 달".
/// 같은 달 안에서는 고른 날이 부드럽게 옮겨 가고, 다른 달이면 `MonthPager` 가 넘겨 준다.
enum CalToday {
    @MainActor
    static func show(store: AppStore, router: AppRouter) {
        guard router.month == store.currentMonth else {
            router.goToToday(now: store.now)
            return
        }
        guard router.selectedDay != store.today else { return }
        withAnimation(UIAccessibility.isReduceMotionEnabled ? Theme.quick : Motion.settle) {
            router.goToToday(now: store.now)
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

    /// 그 날을 고르고, 그 날짜로 적는 창을 연다 (날짜 칸을 길게 눌렀을 때)
    @MainActor
    static func present(_ kind: QuickAddKind, on day: DayKey, store: AppStore, router: AppRouter) {
        router.show(day: day)
        router.present(AppRouter.createSheet(for: kind, date: date(for: day, calendar: store.calendar)))
    }
}
