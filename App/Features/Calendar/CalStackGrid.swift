import SwiftUI

// MARK: - Layout

/// 스택형 달력의 치수. 한 주가 50pt 남짓이라 아래의 하루 내용이 넓게 보인다.
struct CalStackMetrics: Equatable {
    var numberFontSize: CGFloat
    var badgeHeight: CGFloat
    var barHeight: CGFloat = 3.5
    var barSpacing: CGFloat = 2
    var topPadding: CGFloat = 3.5
    /// 숫자와 첫 막대 사이 (동그라미가 숫자 줄보다 2pt 씩 커서 그만큼 더 띄운다)
    var badgeSpacing: CGFloat = 4
    /// 쓴 돈이 있는 날의 작은 점
    var dotSize: CGFloat = 3
    var dotSpacing: CGFloat = 2.5
    var bottomPadding: CGFloat = 3

    var barsTop: CGFloat { topPadding + badgeHeight + badgeSpacing }

    var barsHeight: CGFloat {
        CGFloat(CalStackLayout.maxLanes) * barHeight + CGFloat(CalStackLayout.maxLanes - 1) * barSpacing
    }

    var rowHeight: CGFloat { barsTop + barsHeight + dotSpacing + dotSize + bottomPadding }

    /// 막대가 놓이는 자리 (한 주의 왼쪽 위가 0, 0). 앞뒤 주로 이어지는 쪽은 끝까지 붙인다
    func rect(for bar: CalStackBar, cellWidth: CGFloat) -> CGRect {
        let inset: CGFloat = 5
        let leading: CGFloat = bar.roundsLeading ? inset : 0
        let trailing: CGFloat = bar.roundsTrailing ? inset : 0
        let columns = CGFloat(bar.endColumn - bar.startColumn + 1)
        let x: CGFloat = CGFloat(bar.startColumn) * cellWidth + leading
        let y: CGFloat = barsTop + CGFloat(bar.lane) * (barHeight + barSpacing)
        return CGRect(x: x, y: y, width: max(columns * cellWidth - leading - trailing, 0), height: barHeight)
    }
}

/// 일정 하나의 색 막대 (여러 날이면 칸을 이어 하나로)
struct CalStackBar: Identifiable, Equatable {
    var id: String
    var palette: PaletteColor
    var lane: Int
    var startColumn: Int
    var endColumn: Int
    var roundsLeading: Bool
    var roundsTrailing: Bool
}

enum CalStackLayout {
    /// 하루에 보이는 막대 수. 더 있으면 날짜를 눌러 아래에서 모두 본다
    static let maxLanes = 3

    /// 상세형과 같은 순서(여러 날 일정 먼저)로 위에서부터 채운다.
    /// 공휴일은 막대 대신 숫자 색으로 보여 주므로 빼고, 그 자리는 비워 두지 않는다.
    static func bars(for items: [CalLaneItem]) -> [CalStackBar] {
        var occupied: [Set<Int>] = []
        var bars: [CalStackBar] = []
        for item in items where !item.isHoliday && item.startColumn <= item.endColumn {
            let columns = Set(item.startColumn...item.endColumn)
            var lane = 0
            while lane < occupied.count, !occupied[lane].isDisjoint(with: columns) {
                lane += 1
            }
            guard lane < maxLanes else { continue }
            if lane == occupied.count {
                occupied.append([])
            }
            occupied[lane].formUnion(columns)
            bars.append(CalStackBar(
                id: item.id,
                palette: item.palette,
                lane: lane,
                startColumn: item.startColumn,
                endColumn: item.endColumn,
                roundsLeading: !item.continuesFromPrevious,
                roundsTrailing: !item.continuesToNext
            ))
        }
        return bars
    }
}

// MARK: - Grid

/// 스택형 달력: 숫자 아래에 일정 색 막대만 (제목과 금액은 아래 하루 내용에서 본다).
struct CalStackGrid: View {
    let weeks: [CalWeekLayout]
    let metrics: CalStackMetrics
    let width: CGFloat
    let today: DayKey
    let selectedDay: DayKey
    let calendar: Calendar
    let actions: CalDayActions

    var body: some View {
        VStack(spacing: 0) {
            ForEach(weeks) { week in
                CalStackWeekRow(
                    week: week,
                    metrics: metrics,
                    cellWidth: width / 7,
                    today: today,
                    selectedDay: week.contains(selectedDay) ? selectedDay : nil,
                    calendar: calendar,
                    actions: actions
                )
                .equatable()
            }
        }
    }
}

/// 한 주. 배치와 고른 날이 그대로면 다시 그리지 않는다.
private struct CalStackWeekRow: View, Equatable {
    let week: CalWeekLayout
    let metrics: CalStackMetrics
    let cellWidth: CGFloat
    let today: DayKey
    /// 이 주에 고른 날이 있으면 그 날, 없으면 nil
    let selectedDay: DayKey?
    let calendar: Calendar
    let actions: CalDayActions

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    nonisolated static func == (lhs: CalStackWeekRow, rhs: CalStackWeekRow) -> Bool {
        lhs.selectedDay == rhs.selectedDay
            && lhs.today == rhs.today
            && lhs.cellWidth == rhs.cellWidth
            && lhs.metrics == rhs.metrics
            && lhs.week == rhs.week
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            cells
            bars
        }
        .frame(width: cellWidth * 7, height: metrics.rowHeight, alignment: .topLeading)
        .overlay(alignment: .top) {
            CalWeekLine()
        }
    }

    private var cells: some View {
        HStack(spacing: 0) {
            ForEach(week.days, id: \.column) { info in
                CalDayButton(
                    info: info,
                    today: today,
                    isSelected: info.day != nil && info.day == selectedDay,
                    width: cellWidth,
                    height: metrics.rowHeight,
                    calendar: calendar,
                    actions: actions
                ) { day in
                    CalStackCellView(
                        info: info,
                        day: day,
                        isToday: day == today,
                        isSelected: day == selectedDay,
                        metrics: metrics,
                        width: cellWidth
                    )
                }
            }
        }
    }

    private var bars: some View {
        let list = CalStackLayout.bars(for: week.items)
        return ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(list) { bar in
                barView(bar)
                    .transition(.opacity)
            }
        }
        .frame(width: cellWidth * 7, height: metrics.rowHeight, alignment: .topLeading)
        .animation(reduceMotion ? nil : Motion.settle, value: list.map(\.id))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func barView(_ bar: CalStackBar) -> some View {
        let rect = metrics.rect(for: bar, cellWidth: cellWidth)
        let radius: CGFloat = metrics.barHeight / 2
        let leading: CGFloat = bar.roundsLeading ? radius : 0
        let trailing: CGFloat = bar.roundsTrailing ? radius : 0
        return UnevenRoundedRectangle(
            topLeadingRadius: leading,
            bottomLeadingRadius: leading,
            bottomTrailingRadius: trailing,
            topTrailingRadius: trailing,
            style: .continuous
        )
        .fill(bar.palette.color)
        .frame(width: rect.width, height: rect.height)
        .offset(x: rect.minX, y: rect.minY)
    }
}

/// 숫자와, 쓴 돈이 있는 날의 작은 점
private struct CalStackCellView: View {
    let info: CalDayInfo
    let day: DayKey
    let isToday: Bool
    let isSelected: Bool
    let metrics: CalStackMetrics
    let width: CGFloat

    var body: some View {
        CalDayBadge(
            day: day.day,
            isToday: isToday,
            isSelected: isSelected,
            numberColor: Theme.dayNumberColor(weekday: info.weekday, isHoliday: !info.holidayNames.isEmpty),
            fontSize: metrics.numberFontSize,
            height: metrics.badgeHeight,
            diameter: metrics.badgeHeight + 4
        )
        .padding(.top, metrics.topPadding)
        .frame(width: width, height: metrics.rowHeight, alignment: .top)
        .overlay(alignment: .bottom) {
            if info.expense > 0 {
                Circle()
                    .fill(Theme.textTertiary)
                    .frame(width: metrics.dotSize, height: metrics.dotSize)
                    .padding(.bottom, metrics.bottomPadding)
            }
        }
    }
}
