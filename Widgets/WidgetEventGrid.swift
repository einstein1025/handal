import SwiftUI
import WidgetKit

// 이번 달 달력 위젯과 이번 주 위젯이 함께 쓰는 한 주 그림: 날짜 숫자 아래에 일정 이름을 띠로 적는다.
// 띠를 놓는 계산은 앱의 달력과 같다 (CalendarGridLayout). 이어진 날의 같은 일정은 한 띠로, 긴 이름은 두 줄로 보인다.

// MARK: - Week row

/// 한 주: 아래층은 일정 띠, 위층은 날짜 숫자와 누르는 자리 7칸.
struct WidgetWeekRow: View {
    let week: CalWeekLayout
    let metrics: CalGridMetrics
    let size: CGSize
    let today: DayKey
    let ink: WidgetInk

    var body: some View {
        let plan = CalLayoutBuilder.resolve(
            week: week,
            metrics: metrics,
            cellWidth: cellWidth,
            rowHeight: size.height
        ).plan
        return ZStack(alignment: .topLeading) {
            lanes(plan)
            cells
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private var cellWidth: CGFloat { max(size.width, 0) / 7 }

    private func lanes(_ plan: CalRowPlan) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(plan.pieces) { piece in
                let rect = metrics.rect(for: piece, cellWidth: cellWidth)
                WidgetEventChip(piece: piece, metrics: metrics, ink: ink)
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
            }
            ForEach(plan.overflow) { mark in
                let rect = metrics.rect(for: mark, cellWidth: cellWidth)
                Text(verbatim: "+" + String(mark.count))
                    .font(.system(size: metrics.chipFontSize, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(ink.secondary)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
            }
            // 띠가 한 줄도 안 들어가는 아주 낮은 칸은 점 하나로 알린다
            ForEach(plan.dotColumns, id: \.self) { column in
                Circle()
                    .fill(ink.secondary)
                    .frame(width: 4, height: 4)
                    .offset(x: (CGFloat(column) + 0.5) * cellWidth - 2, y: metrics.topBlock)
            }
        }
        .accessibilityHidden(true)
    }

    private var cells: some View {
        HStack(spacing: 0) {
            ForEach(week.days, id: \.column) { info in
                if let day = info.day {
                    Link(destination: HandalDeepLink.day(day).url) {
                        number(info, day: day)
                    }
                    .accessibilityLabel(info.accessibilityText)
                } else {
                    Color.clear
                        .frame(width: cellWidth, height: size.height)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    private func number(_ info: CalDayInfo, day: DayKey) -> some View {
        let isToday = day == today
        return Text(verbatim: String(day.day))
            .font(.system(size: metrics.numberFontSize, weight: isToday ? .bold : .medium))
            .monospacedDigit()
            .foregroundStyle(numberColor(info, isToday: isToday))
            .lineLimit(1)
            .fixedSize()
            .frame(width: metrics.badgeHeight * 1.4, height: metrics.badgeHeight)
            .background {
                if isToday {
                    todayMark
                }
            }
            .padding(.top, metrics.topPadding)
            .frame(width: cellWidth, height: size.height, alignment: .top)
            .contentShape(Rectangle())
    }

    /// 노란 알약. 줄 사이가 좁은 위젯에는 앱 달력의 동그라미가 들어가지 않는다. 색을 뺀 위젯에서는 테두리로 바꾼다
    @ViewBuilder
    private var todayMark: some View {
        if ink.isFullColor {
            Capsule()
                .fill(Theme.today)
        } else {
            Capsule()
                .strokeBorder(Color.primary, lineWidth: 1.2)
                .widgetAccentable()
        }
    }

    private func numberColor(_ info: CalDayInfo, isToday: Bool) -> Color {
        guard ink.isFullColor else { return ink.primary }
        if isToday { return Theme.textOnAccent }
        return Theme.dayNumberColor(weekday: info.weekday, isHoliday: !info.holidayNames.isEmpty)
    }
}

// MARK: - Chip

/// 일정 띠 한 조각 (공휴일은 바탕 없이 빨간 이름만). 앱 달력과 같은 옅은 바탕에 밝은 글자.
private struct WidgetEventChip: View {
    let piece: CalLanePiece
    let metrics: CalGridMetrics
    let ink: WidgetInk

    var body: some View {
        if piece.item.isHoliday {
            Text(verbatim: piece.item.title)
                .font(.system(size: metrics.holidayFontSize, weight: .semibold))
                .foregroundStyle(ink.tinted(Theme.dangerText))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Text(verbatim: piece.showsTitle ? piece.item.title : "")
                .font(.system(size: metrics.chipFontSize, weight: CalGridStyle.chipFontWeight))
                .foregroundStyle(ink.tinted(piece.item.palette.eventText))
                .lineLimit(piece.extraLanes + 1)
                .truncationMode(.tail)
                .multilineTextAlignment(.leading)
                .padding(.leading, metrics.chipTextLeading)
                .padding(.trailing, metrics.chipTextTrailing)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(fill, in: shape)
                .clipShape(shape)
        }
    }

    private var fill: Color {
        ink.isFullColor ? piece.item.palette.eventFill : Color.primary.opacity(0.2)
    }

    private var shape: UnevenRoundedRectangle {
        let leading: CGFloat = piece.roundsLeading ? 3 : 0
        let trailing: CGFloat = piece.roundsTrailing ? 3 : 0
        return UnevenRoundedRectangle(
            topLeadingRadius: leading,
            bottomLeadingRadius: leading,
            bottomTrailingRadius: trailing,
            topTrailingRadius: trailing,
            style: .continuous
        )
    }
}

// MARK: - Weekday row

/// 일 월 화 수 목 금 토 (주의 시작 요일을 따른다)
struct WidgetWeekdayRow: View {
    let weekdayOrder: [Int]
    let ink: WidgetInk

    var body: some View {
        HStack(spacing: 0) {
            ForEach(weekdayOrder, id: \.self) { weekday in
                Text(verbatim: DateText.weekdaySymbol(weekday))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(color(weekday))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private func color(_ weekday: Int) -> Color {
        guard ink.isFullColor else { return ink.secondary }
        if weekday == 1 { return Theme.sunday }
        if weekday == 7 { return Theme.saturday }
        return Theme.textSecondary
    }
}

// MARK: - Layout

extension WidgetSnapshot {
    /// 달력 줄마다의 띠 배치 (금액은 넣지 않는다)
    func weekLayouts(_ rows: [[DayKey?]]) -> [CalWeekLayout] {
        CalLayoutBuilder.weeks(
            rows: rows,
            weekdayOrder: CalendarMath.weekdayOrder(weekStartsOnMonday: weekStartsOnMonday),
            today: today,
            occurrencesByDay: occurrencesByDay,
            holidaysByDay: holidaysByDay,
            dailyTotals: [:],
            showsAmounts: false,
            calendar: .app
        )
    }
}
