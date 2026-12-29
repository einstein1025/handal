import SwiftUI

// MARK: - Data

/// 목록에 나오는 하루
struct CalAgendaDay: Identifiable, Equatable {
    var day: DayKey
    var info: CalDayInfo

    var id: DayKey { day }
}

enum CalAgendaBuilder {
    /// 일정이나 공휴일, 쓴 돈·들어온 돈이 있는 날만 날짜 순서로
    static func days(from weeks: [CalWeekLayout]) -> [CalAgendaDay] {
        weeks.flatMap { $0.days }.compactMap { info -> CalAgendaDay? in
            guard let day = info.day else { return nil }
            let isEmpty = info.occurrences.isEmpty && info.holidayNames.isEmpty && info.amountLineCount == 0
            return isEmpty ? nil : CalAgendaDay(day: day, info: info)
        }
    }

    /// 처음 보여 줄 줄: 그 날이거나, 그 날이 목록에 없으면 바로 다음에 나오는 날. 뒤에 아무것도 없으면 마지막 날
    static func target(in days: [CalAgendaDay], near day: DayKey) -> DayKey? {
        let next = days.first(where: { $0.day >= day }) ?? days.last
        return next?.day
    }
}

// MARK: - CalAgendaList

/// 달력 목록: 격자 없이 그 달의 일정을 날짜별로 늘어놓는다 (사용자가 준 시안 v4.3, 2026-12-29).
/// 일정을 누르면 일정 창, 날짜나 빈 곳을 누르면 그 날의 하루 창. 오늘(고른 날)부터 보이게 연다.
struct CalAgendaList: View {
    let month: MonthKey
    let days: [CalAgendaDay]
    /// 이 달로 넘어왔을 때 고르게 되는 날
    let restDay: DayKey
    let today: DayKey
    let bottomInset: CGFloat

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.monthPagerMotion) private var pagerMotion
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(month: MonthKey, days: [CalAgendaDay], restDay: DayKey, today: DayKey, bottomInset: CGFloat) {
        self.month = month
        self.days = days
        self.restDay = restDay
        self.today = today
        self.bottomInset = bottomInset
    }

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView {
                content
                    .padding(.top, 4)
                    .padding(.bottom, 24 + bottomInset)
            }
            .scrollIndicators(.hidden)
            .monthPagerTracksScrolling("agenda-" + month.id, motion: pagerMotion)
            // 위로 올라간 줄이 이 달 금액 바로 밑에서 뚝 잘려 겹쳐 보이지 않게, 끝을 살짝 흐린다
            .overlay(alignment: .top) {
                LinearGradient(
                    colors: [Theme.calendarBackground, Theme.calendarBackground.opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 8)
                .allowsHitTesting(false)
            }
            .onAppear {
                openAtSelectedDay(scroller)
            }
            .onChange(of: router.selectedDay) { _, newDay in
                follow(newDay, scroller: scroller)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if days.isEmpty {
            EmptyStateView(
                symbol: "calendar",
                title: DateText.monthShort(month) + "은 아직 비어 있어요",
                message: "오른쪽 위 + 버튼으로 일정이나 쓴 돈을 적어 보세요"
            )
            .padding(.top, 40)
        } else {
            let selected: DayKey? = month.contains(router.selectedDay) ? router.selectedDay : nil
            VStack(spacing: 0) {
                ForEach(days) { item in
                    CalAgendaRow(
                        item: item,
                        isFirst: item.day == days.first?.day,
                        isToday: item.day == today,
                        isSelected: item.day == selected,
                        calendar: store.calendar,
                        onOpenDay: { router.showDay(item.day) },
                        onOpenEvent: { occurrence in router.present(occurrence: occurrence) }
                    )
                    .equatable()
                    .transition(reduceMotion ? .opacity : .dropIn)
                }
            }
            .animation(reduceMotion ? nil : Motion.settle, value: days.map(\.day))
        }
    }

    // MARK: Scrolling

    /// 달 첫머리부터 볼 때는 그대로 두고, 그 밖에는 그 날 줄을 맨 위로
    private func openAtSelectedDay(_ scroller: ScrollViewProxy) {
        let day = month.contains(router.selectedDay) ? router.selectedDay : restDay
        guard let target = CalAgendaBuilder.target(in: days, near: day), target != days.first?.day else { return }
        scroller.scrollTo(target, anchor: .top)
        // 처음 놓이는 순간에는 스크롤이 먹지 않을 때가 있어 한 번 더 맞춘다
        Task { @MainActor in
            scroller.scrollTo(target, anchor: .top)
        }
    }

    /// "오늘"을 눌렀을 때 그 줄로 간다. 하루 창을 열며 고른 날이 바뀐 때는 움직이지 않는다
    private func follow(_ newDay: DayKey, scroller: ScrollViewProxy) {
        guard router.sheet == nil, month.contains(newDay),
              let target = CalAgendaBuilder.target(in: days, near: newDay) else { return }
        withAnimation(reduceMotion ? nil : Motion.settle) {
            scroller.scrollTo(target, anchor: .top)
        }
    }
}

// MARK: - Row

/// 하루: 왼쪽에 큰 날짜, 오른쪽에 공휴일·일정·그 날 쓴 돈 한 줄
private struct CalAgendaRow: View, Equatable {
    let item: CalAgendaDay
    let isFirst: Bool
    let isToday: Bool
    let isSelected: Bool
    let calendar: Calendar
    let onOpenDay: () -> Void
    let onOpenEvent: (EventOccurrence) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title3) private var numberSize: CGFloat = 17
    @ScaledMetric(relativeTo: .title3) private var numberHeight: CGFloat = 25

    private static let dayWidth: CGFloat = 52

    init(
        item: CalAgendaDay,
        isFirst: Bool,
        isToday: Bool,
        isSelected: Bool,
        calendar: Calendar,
        onOpenDay: @escaping () -> Void,
        onOpenEvent: @escaping (EventOccurrence) -> Void
    ) {
        self.item = item
        self.isFirst = isFirst
        self.isToday = isToday
        self.isSelected = isSelected
        self.calendar = calendar
        self.onOpenDay = onOpenDay
        self.onOpenEvent = onOpenEvent
    }

    nonisolated static func == (lhs: CalAgendaRow, rhs: CalAgendaRow) -> Bool {
        lhs.isFirst == rhs.isFirst && lhs.isToday == rhs.isToday && lhs.isSelected == rhs.isSelected
            && lhs.item == rhs.item
    }

    private var info: CalDayInfo { item.info }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            dayButton
            VStack(alignment: .leading, spacing: 0) {
                ForEach(info.holidayNames, id: \.self) { name in
                    holidayLine(name)
                }
                ForEach(info.occurrences) { occurrence in
                    eventButton(occurrence)
                        .transition(.opacity)
                }
                if info.amountLineCount > 0 {
                    moneyLine
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(reduceMotion ? nil : Motion.settle, value: info.occurrences.map(\.id))
        }
        .padding(.vertical, 6)
        .padding(.leading, 12)
        .padding(.trailing, 20)
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpenDay)
        .overlay(alignment: .top) {
            if !isFirst {
                InsetHairline(leadingInset: 12 + Self.dayWidth + 8)
            }
        }
    }

    // MARK: Day

    private var dayButton: some View {
        Button(action: onOpenDay) {
            // 오늘 동그라미가 숫자 자리보다 커서, 요일이 닿지 않게 띄운다
            VStack(spacing: 3) {
                CalDayBadge(
                    day: item.day.day,
                    isToday: isToday,
                    isSelected: isSelected,
                    numberColor: Theme.dayNumberColor(weekday: info.weekday, isHoliday: !info.holidayNames.isEmpty),
                    fontSize: numberSize,
                    height: numberHeight,
                    diameter: numberHeight + 4
                )
                Text(DateText.weekdaySymbol(info.weekday))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(info.holidayNames.isEmpty ? Theme.textSecondary : Theme.holiday)
                    .lineLimit(1)
            }
            // 숫자 가운데를 옆의 첫 줄(일정 44, 공휴일 40, 금액만 있는 날 40) 가운데쯤에 맞춘다
            .padding(.top, 8)
            .frame(width: Self.dayWidth)
            .frame(minHeight: 50, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.92))
        .accessibilityLabel(info.accessibilityText)
        .accessibilityHint("두 번 탭하면 이 날을 크게 열어요")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: Lines

    private func holidayLine(_ name: String) -> some View {
        Text(name)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.holiday)
            .lineLimit(1)
            .frame(minHeight: 40)
            .accessibilityHidden(true)
    }

    private func eventButton(_ occurrence: EventOccurrence) -> some View {
        Button {
            onOpenEvent(occurrence)
        } label: {
            HStack(spacing: 10) {
                Capsule()
                    .fill(occurrence.color.color)
                    .frame(width: 4, height: 20)
                Text(CalLayoutBuilder.chipTitle(occurrence.title))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 6)
                Text(CalEventText.short(of: occurrence, calendar: calendar))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .layoutPriority(1)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressButtonStyle(horizontalBleed: 6))
        .accessibilityHint("두 번 탭하면 일정을 볼 수 있어요")
    }

    /// "지출 21,000원  수입 +500,000원". 날짜 단추가 VoiceOver 로 함께 읽는다
    private var moneyLine: some View {
        let prefix = info.isPending ? "예정 " : ""
        return HStack(spacing: 10) {
            if info.expense > 0 {
                Text(prefix + "지출 " + WonFormat.full(info.expense))
                    .foregroundStyle(Theme.textSecondary)
            }
            if info.income > 0 {
                Text(prefix + "수입 " + WonFormat.signed(info.income, kind: .income))
                    .foregroundStyle(info.isPending ? Theme.textSecondary : Theme.income)
            }
        }
        .font(.footnote)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        // 금액만 있는 날에는 이 줄이 첫 줄이라, 날짜 숫자와 높이를 맞춘다
        .frame(minHeight: info.holidayNames.isEmpty && info.occurrences.isEmpty ? 40 : 32)
        .accessibilityHidden(true)
    }
}
