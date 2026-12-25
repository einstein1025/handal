import SwiftUI
import UIKit

// MARK: - Shared constants

/// 달력 격자 배치 상수 (요일 줄과 격자 카드가 같은 좌우 여백을 써야 칸이 맞는다)
enum CalGridStyle {
    /// 달력과 탭 바 사이 여백
    static let bottomInset: CGFloat = 8
    /// 일정 칩과 칸 사이 여백
    static let chipInset: CGFloat = 1.5
    /// 첫 칸·마지막 칸의 칩이 화면 끝에 붙어 보이지 않게 두는 여백
    static let chipEdgeInset: CGFloat = 4
    /// 칩 안에서 제목 앞뒤 여백
    static let chipTextLeading: CGFloat = 4
    static let chipTextTrailing: CGFloat = 2

    static func leadingInset(column: Int) -> CGFloat { column == 0 ? chipEdgeInset : chipInset }

    static func trailingInset(column: Int) -> CGFloat { column == 6 ? chipEdgeInset : chipInset }
}

// MARK: - CalMonthPage

/// 달력 한 페이지(한 달): 4~6주를 화면 폭과 남은 높이에 꽉 채운다.
/// 줄 없는 흰 바탕에 날짜 → 일정 → 금액을 위에서부터 붙여 쌓는다 (배치는 투두메이트, 일정 색은
/// 아이폰 캘린더처럼 옅은 바탕에 진한 글자. 사용자 요청 2026-12-26).
/// `isLive` 가 false 면(보이는 달의 바로 옆이 아닌 페이지) 날짜 숫자만 그려 무거운 계산을 건너뛴다.
struct CalMonthPage: View {
    let month: MonthKey
    let isLive: Bool
    let selectedDay: DayKey
    let onSelect: (DayKey) -> Void
    let onAdd: (QuickAddKind, DayKey) -> Void

    @Environment(AppStore.self) private var store

    // 격자는 상위에서 Dynamic Type 을 xLarge 까지로 묶는다.
    @ScaledMetric(relativeTo: .footnote) private var numberFontSize: CGFloat = 14
    @ScaledMetric(relativeTo: .footnote) private var badgeHeight: CGFloat = 21
    @ScaledMetric(relativeTo: .caption2) private var laneHeight: CGFloat = 17
    @ScaledMetric(relativeTo: .caption2) private var chipFontSize: CGFloat = 11
    @ScaledMetric(relativeTo: .caption2) private var holidayFontSize: CGFloat = 10.5
    @ScaledMetric(relativeTo: .caption2) private var amountFontSize: CGFloat = 11
    @ScaledMetric(relativeTo: .caption2) private var amountLineHeight: CGFloat = 14

    init(
        month: MonthKey,
        isLive: Bool,
        selectedDay: DayKey,
        onSelect: @escaping (DayKey) -> Void,
        onAdd: @escaping (QuickAddKind, DayKey) -> Void
    ) {
        self.month = month
        self.isLive = isLive
        self.selectedDay = selectedDay
        self.onSelect = onSelect
        self.onAdd = onAdd
    }

    var body: some View {
        let weeks = makeWeeks()
        let gridMetrics = metrics
        let today = store.today
        let calendar = store.calendar
        return GeometryReader { proxy in
            CalMonthGridBody(
                weeks: weeks,
                size: proxy.size,
                metrics: gridMetrics,
                today: today,
                selectedDay: selectedDay,
                calendar: calendar,
                onSelect: onSelect,
                onAdd: onAdd
            )
        }
        .clipped()
        // 아래 여백은 CalendarScreen 이 넘기는 영역 바깥에 둔다.
    }

    private var metrics: CalGridMetrics {
        CalGridMetrics(
            numberFontSize: numberFontSize,
            badgeHeight: badgeHeight,
            laneHeight: laneHeight,
            laneSpacing: 2,
            chipFontSize: chipFontSize,
            holidayFontSize: holidayFontSize,
            amountFontSize: amountFontSize,
            amountLineHeight: amountLineHeight
        )
    }

    /// 이 달의 주별 배치를 한 번에 계산한다 (일정·공휴일·하루 합계는 저장소 캐시에서 읽는다).
    private func makeWeeks() -> [CalWeekLayout] {
        let rows = store.weeks(of: month)
        let order = store.weekdayOrder
        let today = store.today
        let calendar = store.calendar
        guard isLive else {
            return CalLayoutBuilder.weeks(
                rows: rows,
                weekdayOrder: order,
                today: today,
                occurrencesByDay: [:],
                holidaysByDay: [:],
                dailyTotals: [:],
                showsAmounts: false,
                calendar: calendar
            )
        }
        let showsAmounts = store.settings.showAmountsInCalendar
        let totals: [DayKey: MonthLedger.DayTotal] = showsAmounts ? store.ledger(for: month).dailyTotals : [:]
        return CalLayoutBuilder.weeks(
            rows: rows,
            weekdayOrder: order,
            today: today,
            occurrencesByDay: occurrencesWithNeighbors(),
            holidaysByDay: store.holidaysByDay(in: month),
            dailyTotals: totals,
            showsAmounts: showsAmounts,
            calendar: calendar
        )
    }
}

extension CalMonthPage {
    /// 이 달의 일정 + 바로 앞뒤 날의 일정. 달이 바뀌는 곳에서도 같은 일정이 이어지는지 보기 위해서다 (칸은 그 달만 그린다).
    private func occurrencesWithNeighbors() -> [DayKey: [EventOccurrence]] {
        var result = store.occurrencesByDay(in: month)
        let first = DayKey(year: month.year, month: month.month, day: 1)
        let last = DayKey(year: month.year, month: month.month, day: month.numberOfDays(calendar: store.calendar))
        for day in [first.adding(days: -1, calendar: store.calendar), last.adding(days: 1, calendar: store.calendar)] {
            result[day] = store.occurrences(on: day)
        }
        return result
    }
}

// MARK: - Metrics

/// 칸 안의 세로 배치 치수
private struct CalGridMetrics {
    var numberFontSize: CGFloat
    var badgeHeight: CGFloat
    var laneHeight: CGFloat
    var laneSpacing: CGFloat
    var chipFontSize: CGFloat
    var holidayFontSize: CGFloat
    var amountFontSize: CGFloat
    var amountLineHeight: CGFloat
    var topPadding: CGFloat = 5
    var bottomPadding: CGFloat = 3

    /// 날짜 숫자 아래, 첫 줄(lane)이 시작하는 위치
    var topBlock: CGFloat { topPadding + badgeHeight + 4 }

    var laneStride: CGFloat { laneHeight + laneSpacing }

    /// 칸 아래 금액 영역 높이
    func amountBlock(lines: Int) -> CGFloat {
        guard lines > 0 else { return bottomPadding }
        return CGFloat(lines) * amountLineHeight + bottomPadding
    }

    /// 금액 줄을 빼고 남는 높이에 들어가는 일정 줄 수
    func laneCapacity(rowHeight: CGFloat, amountLines: Int) -> Int {
        let available: CGFloat = rowHeight - topBlock - amountBlock(lines: amountLines)
        guard available > 0 else { return 0 }
        let raw: CGFloat = (available + laneSpacing) / laneStride
        return max(0, Int(raw.rounded(.down)))
    }
}

// MARK: - Layout model

/// 한 칸(날짜)의 정보. 그 달이 아닌 칸은 day 가 nil.
private struct CalDayInfo {
    var column: Int
    var day: DayKey?
    /// 1 = 일요일 … 7 = 토요일
    var weekday: Int
    var holidayNames: [String]
    var occurrences: [EventOccurrence]
    /// 예정 포함 지출 (달력에 금액을 숨기면 0)
    var expense: Won
    /// 예정 포함 수입 (달력에 금액을 숨기면 0)
    var income: Won
    /// 오늘 이후 날짜 (금액이 모두 예정)
    var isPending: Bool
    var accessibilityText: String

    /// 이 칸이 금액을 보여 주려면 필요한 줄 수 (0...2)
    var amountLineCount: Int {
        (expense > 0 ? 1 : 0) + (income > 0 ? 1 : 0)
    }
}

/// 한 주에 놓이는 일정 막대·공휴일 이름. lane 은 위에서부터의 줄 번호.
private struct CalLaneItem {
    var id: String
    var title: String
    var palette: PaletteColor
    var isHoliday: Bool
    var startColumn: Int
    var endColumn: Int
    var lane: Int
    /// 실제 시작이 이 주(또는 이 달)보다 앞이다 → 왼쪽 끝을 둥글리지 않는다
    var continuesFromPrevious: Bool
    /// 실제 끝이 이 주(또는 이 달)보다 뒤다 → 오른쪽 끝을 둥글리지 않는다
    var continuesToNext: Bool
}

/// 한 주(행)의 배치
private struct CalWeekLayout: Identifiable {
    var id: Int
    /// 항상 7칸
    var days: [CalDayInfo]
    var items: [CalLaneItem]
}

/// 실제로 그릴 막대 조각 (칸이 모자라 가려진 칸에서는 끊긴다)
private struct CalLanePiece: Identifiable {
    var id: String
    var item: CalLaneItem
    /// 그릴 줄. 보통 item.lane 이고, 넘친 하루짜리 일정을 "+1" 대신 보여 줄 때는 더 위 줄로,
    /// 위 칩의 긴 제목이 두 줄을 쓸 때는 더 아래 줄로 옮긴다.
    var lane: Int
    var startColumn: Int
    var endColumn: Int
    var showsTitle: Bool
    var roundsLeading: Bool
    var roundsTrailing: Bool
    /// 바로 아래 비어 있는 줄을 더 쓰는 개수 (제목이 한 줄에 다 안 들어가는 하루짜리 일정 칩만, 0...1).
    var extraLanes: Int = 0
}

/// 칸에 다 못 넣은 일정 수 ("+2")
private struct CalOverflowMark: Identifiable {
    var id: Int { column }
    var column: Int
    var lane: Int
    var count: Int
}

private struct CalRowPlan {
    var pieces: [CalLanePiece]
    var overflow: [CalOverflowMark]
    /// 일정 줄이 하나도 안 들어가는 아주 작은 칸: 숫자 아래 점으로만 표시
    var dotColumns: [Int]
}

private struct CalRowResolved {
    /// 칸(열)마다 보여 줄 금액 줄 수 (항상 7개)
    var cellAmountLines: [Int]
    /// 칸(열)마다 금액이 시작하는 높이: 마지막 일정 바로 아래 (항상 7개)
    var amountTops: [CGFloat]
    var plan: CalRowPlan
}

/// 계산 중인 막대 (줄 배정 전)
private struct CalSpanDraft {
    var id: String
    var title: String
    var palette: PaletteColor
    var isHoliday: Bool
    var isMultiDay: Bool
    var startColumn: Int
    var endColumn: Int
    var order: Int
    var lastDay: DayKey
    var continuesFromPrevious: Bool
    var continuesToNext: Bool
    /// 다음 날의 같은 일정과 이을 때 비교하는 값 (공휴일은 nil)
    var joinKey: CalSpanJoining.Key? = nil
}

// MARK: - Layout builder

private enum CalLayoutBuilder {
    /// 달력 격자(rows)를 주별 배치로 바꾼다.
    static func weeks(
        rows: [[DayKey?]],
        weekdayOrder: [Int],
        today: DayKey,
        occurrencesByDay: [DayKey: [EventOccurrence]],
        holidaysByDay: [DayKey: [Holiday]],
        dailyTotals: [DayKey: MonthLedger.DayTotal],
        showsAmounts: Bool,
        calendar: Calendar
    ) -> [CalWeekLayout] {
        var result: [CalWeekLayout] = []
        result.reserveCapacity(rows.count)
        for (rowIndex, row) in rows.enumerated() {
            var days: [CalDayInfo] = []
            days.reserveCapacity(7)
            for column in 0..<7 {
                let day: DayKey? = column < row.count ? row[column] : nil
                let weekday = column < weekdayOrder.count ? weekdayOrder[column] : column + 1
                let info = dayInfo(
                    day: day,
                    column: column,
                    weekday: weekday,
                    today: today,
                    occurrencesByDay: occurrencesByDay,
                    holidaysByDay: holidaysByDay,
                    dailyTotals: dailyTotals,
                    showsAmounts: showsAmounts,
                    calendar: calendar
                )
                days.append(info)
            }
            let items = laneItems(for: days, occurrencesByDay: occurrencesByDay, calendar: calendar)
            result.append(CalWeekLayout(id: rowIndex, days: days, items: items))
        }
        return result
    }

    private static func dayInfo(
        day: DayKey?,
        column: Int,
        weekday: Int,
        today: DayKey,
        occurrencesByDay: [DayKey: [EventOccurrence]],
        holidaysByDay: [DayKey: [Holiday]],
        dailyTotals: [DayKey: MonthLedger.DayTotal],
        showsAmounts: Bool,
        calendar: Calendar
    ) -> CalDayInfo {
        guard let day else {
            return CalDayInfo(
                column: column,
                day: nil,
                weekday: weekday,
                holidayNames: [],
                occurrences: [],
                expense: 0,
                income: 0,
                isPending: false,
                accessibilityText: ""
            )
        }
        let holidayNames = (holidaysByDay[day] ?? []).map { $0.name }
        let occurrences = occurrencesByDay[day] ?? []
        var expense: Won = 0
        var income: Won = 0
        if showsAmounts, let total = dailyTotals[day] {
            expense = total.expense + total.pendingExpense
            income = total.income + total.pendingIncome
        }
        let isPending = day > today
        let text = accessibilityText(
            day: day,
            today: today,
            holidayNames: holidayNames,
            occurrences: occurrences,
            expense: expense,
            income: income,
            isPending: isPending,
            calendar: calendar
        )
        return CalDayInfo(
            column: column,
            day: day,
            weekday: weekday,
            holidayNames: holidayNames,
            occurrences: occurrences,
            expense: expense,
            income: income,
            isPending: isPending,
            accessibilityText: text
        )
    }

    /// "12월 4일 금요일, 오늘, 성탄절, 일정 2개: 회의, 생일, 지출 21,000원"
    private static func accessibilityText(
        day: DayKey,
        today: DayKey,
        holidayNames: [String],
        occurrences: [EventOccurrence],
        expense: Won,
        income: Won,
        isPending: Bool,
        calendar: Calendar
    ) -> String {
        var parts: [String] = [DateText.dayTitle(day, calendar: calendar)]
        if day == today {
            parts.append("오늘")
        }
        parts.append(contentsOf: holidayNames)
        if !occurrences.isEmpty {
            let shown = occurrences.prefix(5).map { chipTitle($0.title) }
            var text = "일정 " + String(occurrences.count) + "개: " + shown.joined(separator: ", ")
            if occurrences.count > 5 {
                text += " 외 " + String(occurrences.count - 5) + "개"
            }
            parts.append(text)
        }
        if expense > 0 {
            parts.append((isPending ? "예정 지출 " : "지출 ") + WonFormat.full(expense))
        }
        if income > 0 {
            parts.append((isPending ? "예정 수입 " : "수입 ") + WonFormat.full(income))
        }
        return parts.joined(separator: ", ")
    }

    static func chipTitle(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "제목 없음" : trimmed
    }

    /// 한 주의 일정·공휴일에 줄(lane)을 배정한다.
    /// 순서: 공휴일 → 여러 날 일정(먼저 시작, 더 긴 것 먼저) → 하루 일정(날짜 안 정렬 순서).
    /// 같은 일정은 주 안에서 한 줄을 유지하고, 각자 들어갈 수 있는 가장 위 줄을 차지한다.
    /// 이름과 색이 같은 일정이 다음 날에도 있으면 한 띠로 잇는다 (CalSpanJoining).
    private static func laneItems(
        for days: [CalDayInfo],
        occurrencesByDay: [DayKey: [EventOccurrence]],
        calendar: Calendar
    ) -> [CalLaneItem] {
        var drafts: [CalSpanDraft] = []
        var draftIndexByID: [String: Int] = [:]
        var order = 0

        for info in days {
            guard let day = info.day, let name = info.holidayNames.first else { continue }
            drafts.append(CalSpanDraft(
                id: "h-" + day.description,
                title: name,
                palette: .red,
                isHoliday: true,
                isMultiDay: false,
                startColumn: info.column,
                endColumn: info.column,
                order: order,
                lastDay: day,
                continuesFromPrevious: false,
                continuesToNext: false
            ))
            order += 1
        }

        for info in days {
            guard let day = info.day else { continue }
            for occurrence in info.occurrences {
                if let index = draftIndexByID[occurrence.id] {
                    drafts[index].endColumn = info.column
                    drafts[index].continuesToNext = drafts[index].lastDay > day
                } else {
                    let first = EventExpander.firstDay(of: occurrence, calendar: calendar)
                    let last = EventExpander.lastDay(of: occurrence, calendar: calendar)
                    drafts.append(CalSpanDraft(
                        id: "e-" + occurrence.id,
                        title: chipTitle(occurrence.title),
                        palette: occurrence.color,
                        isHoliday: false,
                        isMultiDay: first != last,
                        startColumn: info.column,
                        endColumn: info.column,
                        order: order,
                        lastDay: last,
                        continuesFromPrevious: first < day,
                        continuesToNext: last > day,
                        joinKey: CalSpanJoining.Key(occurrence)
                    ))
                    draftIndexByID[occurrence.id] = drafts.count - 1
                    order += 1
                }
            }
        }

        drafts = joined(drafts, days: days, occurrencesByDay: occurrencesByDay, calendar: calendar)

        let sorted = drafts.sorted { lhs, rhs in
            if lhs.isHoliday != rhs.isHoliday { return lhs.isHoliday }
            if lhs.isMultiDay != rhs.isMultiDay { return lhs.isMultiDay }
            if lhs.startColumn != rhs.startColumn { return lhs.startColumn < rhs.startColumn }
            let lhsLength = lhs.endColumn - lhs.startColumn
            let rhsLength = rhs.endColumn - rhs.startColumn
            if lhsLength != rhsLength { return lhsLength > rhsLength }
            return lhs.order < rhs.order
        }

        var occupancy: [[Bool]] = []
        var items: [CalLaneItem] = []
        items.reserveCapacity(sorted.count)
        for draft in sorted {
            var lane = 0
            while lane < occupancy.count && !isFree(occupancy[lane], from: draft.startColumn, to: draft.endColumn) {
                lane += 1
            }
            if lane == occupancy.count {
                occupancy.append(Array(repeating: false, count: 7))
            }
            for column in draft.startColumn...draft.endColumn {
                occupancy[lane][column] = true
            }
            items.append(CalLaneItem(
                id: draft.id,
                title: draft.title,
                palette: draft.palette,
                isHoliday: draft.isHoliday,
                startColumn: draft.startColumn,
                endColumn: draft.endColumn,
                lane: lane,
                continuesFromPrevious: draft.continuesFromPrevious,
                continuesToNext: draft.continuesToNext
            ))
        }
        return items
    }

    /// 이어진 날의 같은 일정을 한 띠로 합치고, 앞뒤 주(달)에도 같은 일정이 있으면 그쪽 끝을 이어 붙인다.
    private static func joined(
        _ drafts: [CalSpanDraft],
        days: [CalDayInfo],
        occurrencesByDay: [DayKey: [EventOccurrence]],
        calendar: Calendar
    ) -> [CalSpanDraft] {
        let spans = drafts.map {
            CalSpanJoining.Span(key: $0.joinKey, startColumn: $0.startColumn, endColumn: $0.endColumn)
        }

        /// 그 칸의 앞날·다음 날이 이 줄 밖이고, 거기에도 같은 일정이 있는지
        func continues(_ key: CalSpanJoining.Key, from column: Int, by offset: Int) -> Bool {
            let next = column + offset
            if days.indices.contains(next), days[next].day != nil { return false }
            guard days.indices.contains(column), let day = days[column].day else { return false }
            let neighbor = occurrencesByDay[day.adding(days: offset, calendar: calendar)] ?? []
            return neighbor.contains { CalSpanJoining.Key($0) == key }
        }

        return CalSpanJoining.groups(spans).map { group in
            var draft = drafts[group[0]]
            for index in group.dropFirst() {
                draft.endColumn = drafts[index].endColumn
                draft.lastDay = drafts[index].lastDay
                draft.continuesToNext = drafts[index].continuesToNext
                draft.isMultiDay = true
            }
            if let key = draft.joinKey {
                if !draft.continuesFromPrevious, continues(key, from: draft.startColumn, by: -1) {
                    draft.continuesFromPrevious = true
                    draft.isMultiDay = true
                }
                if !draft.continuesToNext, continues(key, from: draft.endColumn, by: 1) {
                    draft.continuesToNext = true
                    draft.isMultiDay = true
                }
            }
            return draft
        }
    }

    private static func isFree(_ lane: [Bool], from start: Int, to end: Int) -> Bool {
        for column in start...end where lane[column] {
            return false
        }
        return true
    }

    /// 행 높이에 맞춰 칸마다 금액 줄 수와 일정 줄 수를 정하고 그릴 조각을 만든다.
    /// - 금액은 마지막 일정 바로 아래에 붙고, 일정 줄은 금액 자리를 뺀 높이만큼만 쓴다 (서로 겹치지 않는다).
    ///   칸 아래가 비어서 줄을 긋지 않아도 주가 나뉘어 보인다.
    /// - 금액이 없는 칸은 그 자리까지 일정을 더 보여 준다.
    /// - 작은 화면에서는 일정이 있는 칸만 금액 줄을 하나씩 줄여(수입 먼저) 일정이 최소 한 줄은 보이게 한다.
    static func resolve(week: CalWeekLayout, metrics: CalGridMetrics, cellWidth: CGFloat, rowHeight: CGFloat) -> CalRowResolved {
        let occupied = occupiedColumns(of: week.items)
        var cellLines = Array(repeating: 0, count: 7)
        var capacities = Array(repeating: 0, count: 7)
        for info in week.days where info.column >= 0 && info.column < 7 {
            var wanted = info.amountLineCount
            // 날짜 숫자와 겹칠 만큼 낮은 칸이면 금액 줄을 줄인다.
            while wanted > 0 && metrics.topBlock + metrics.amountBlock(lines: wanted) > rowHeight {
                wanted -= 1
            }
            // 일정이 걸친 칸은 일정 한 줄이 들어갈 때까지 줄인다.
            while wanted > 0 && occupied[info.column]
                && metrics.laneCapacity(rowHeight: rowHeight, amountLines: wanted) < 1 {
                wanted -= 1
            }
            cellLines[info.column] = wanted
            capacities[info.column] = metrics.laneCapacity(rowHeight: rowHeight, amountLines: wanted)
        }
        let rowPlan = plan(items: week.items, capacities: capacities) { piece in
            let column = piece.startColumn
            let width: CGFloat = cellWidth
                - CalGridStyle.leadingInset(column: column) - CalGridStyle.trailingInset(column: column)
                - CalGridStyle.chipTextLeading - CalGridStyle.chipTextTrailing
            return textWidth(piece.item.title, fontSize: metrics.chipFontSize) > width
        }
        let filled = filledLanes(in: rowPlan)
        let amountTops = (0..<7).map { column -> CGFloat in
            let below = metrics.topBlock + CGFloat(filled[column]) * metrics.laneStride
            return min(below, rowHeight - metrics.amountBlock(lines: cellLines[column]))
        }
        return CalRowResolved(cellAmountLines: cellLines, amountTops: amountTops, plan: rowPlan)
    }

    /// 칸마다 일정과 "+N"이 차지한 줄 수
    private static func filledLanes(in plan: CalRowPlan) -> [Int] {
        var result = Array(repeating: 0, count: 7)
        for piece in plan.pieces {
            for column in piece.startColumn...piece.endColumn where column >= 0 && column < 7 {
                result[column] = max(result[column], piece.lane + piece.extraLanes + 1)
            }
        }
        for mark in plan.overflow where mark.column >= 0 && mark.column < 7 {
            result[mark.column] = max(result[mark.column], mark.lane + 1)
        }
        for column in plan.dotColumns where column >= 0 && column < 7 {
            result[column] = 1
        }
        return result
    }

    /// 칩 제목을 한 줄로 썼을 때의 너비 (CalChipView 와 같은 글꼴)
    private static func textWidth(_ title: String, fontSize: CGFloat) -> CGFloat {
        let font = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
        return (title as NSString).size(withAttributes: [.font: font]).width
    }

    /// 일정·공휴일이 하나라도 걸친 칸
    private static func occupiedColumns(of items: [CalLaneItem]) -> [Bool] {
        var result = Array(repeating: false, count: 7)
        for item in items {
            for column in item.startColumn...item.endColumn where column >= 0 && column < 7 {
                result[column] = true
            }
        }
        return result
    }

    /// 칸마다 보이는 줄 수를 정하고, 넘치는 칸은 마지막 줄을 "+N"으로 바꾼다.
    /// 숨을 일정이 하루짜리 하나뿐이면 "+1" 대신 그 일정을 마지막 줄에 그대로 보여 준다.
    /// - Parameter isTooLong: 하루짜리 칩의 제목이 한 줄에 다 안 들어가는지
    static func plan(
        items: [CalLaneItem],
        capacities: [Int],
        isTooLong: (CalLanePiece) -> Bool
    ) -> CalRowPlan {
        var maxLane = Array(repeating: -1, count: 7)
        for item in items {
            for column in item.startColumn...item.endColumn where column >= 0 && column < 7 {
                maxLane[column] = max(maxLane[column], item.lane)
            }
        }

        var limit: [Int] = []
        for column in 0..<7 {
            let capacity = column < capacities.count ? capacities[column] : 0
            limit.append(max(capacity, 0))
        }
        // "+N"으로 줄이기 전, 칸마다 들어가는 일정 줄 수
        let fullCapacity = limit

        var relocatedLane: [String: Int] = [:]
        var overflow: [CalOverflowMark] = []
        var dots: [Int] = []
        for column in 0..<7 where maxLane[column] >= 0 {
            let capacity = limit[column]
            if capacity <= 0 {
                dots.append(column)
                continue
            }
            guard maxLane[column] >= capacity else { continue }
            let visibleLanes = capacity - 1
            let hidden = items.filter { item in
                item.startColumn <= column && column <= item.endColumn && item.lane >= visibleLanes
            }
            if hidden.count == 1, let only = hidden.first, only.startColumn == only.endColumn {
                // 이 칸에서 visibleLanes 줄은 비어 있다 (그 줄 이상은 이 일정 하나뿐) → 그 줄로 올린다.
                relocatedLane[only.id] = visibleLanes
            } else {
                limit[column] = visibleLanes
                overflow.append(CalOverflowMark(column: column, lane: visibleLanes, count: hidden.count))
            }
        }

        var pieces: [CalLanePiece] = []
        for item in items {
            if let lane = relocatedLane[item.id] {
                pieces.append(CalLanePiece(
                    id: item.id + "-moved",
                    item: item,
                    lane: lane,
                    startColumn: item.startColumn,
                    endColumn: item.endColumn,
                    showsTitle: true,
                    roundsLeading: !item.continuesFromPrevious,
                    roundsTrailing: !item.continuesToNext
                ))
                continue
            }
            pieces.append(contentsOf: visiblePieces(of: item, limit: limit))
        }
        makeRoomForLongTitles(&pieces, overflow: overflow, capacity: fullCapacity, isTooLong: isTooLong)
        growSingleDayChips(&pieces, overflow: overflow, capacity: fullCapacity, isTooLong: isTooLong)
        return CalRowPlan(pieces: pieces, overflow: overflow, dotColumns: dots)
    }

    /// 하루짜리 일정 칩의 최대 줄 수 (아이폰 기본 캘린더와 같다)
    private static let maxChipLines = 2

    /// 자리를 옮기거나 늘려도 되는 칩: 하루짜리 일정.
    /// 공휴일 이름과 여러 날 일정(주·달을 넘어 이어지는 한 칸짜리 조각 포함)은 건드리지 않는다.
    private static func isSingleDayChip(_ piece: CalLanePiece) -> Bool {
        let item = piece.item
        return piece.showsTitle && !item.isHoliday
            && item.startColumn == item.endColumn
            && piece.startColumn == piece.endColumn
            && !item.continuesFromPrevious && !item.continuesToNext
    }

    /// 하루짜리 일정이 여러 개인 칸에서 긴 제목이 두 줄을 쓰도록, 남는 줄만큼 아래 칩을 내린다.
    /// 순서와 여러 날 막대·"+N"·금액 줄은 그대로다. (칩이 하나뿐인 칸은 growSingleDayChips 로 충분하다)
    private static func makeRoomForLongTitles(
        _ pieces: inout [CalLanePiece],
        overflow: [CalOverflowMark],
        capacity: [Int],
        isTooLong: (CalLanePiece) -> Bool
    ) {
        for column in 0..<min(7, capacity.count) {
            var chips: [Int] = []
            var blocked: Set<Int> = []
            for (index, piece) in pieces.enumerated() where piece.startColumn <= column && column <= piece.endColumn {
                if isSingleDayChip(piece) {
                    chips.append(index)
                } else {
                    blocked.insert(piece.lane)
                }
            }
            guard chips.count > 1 else { continue }
            for mark in overflow where mark.column == column {
                blocked.insert(mark.lane)
            }
            guard chips.count + blocked.count < capacity[column] else { continue }
            chips.sort { pieces[$0].lane < pieces[$1].lane }
            let wantsTwoLines = chips.map { isTooLong(pieces[$0]) }
            guard wantsTwoLines.contains(true),
                  let slots = CalChipPacking.slots(wantsTwoLines: wantsTwoLines, blocked: blocked, capacity: capacity[column])
            else { continue }
            for (index, slot) in zip(chips, slots) {
                pieces[index].lane = slot.lane
                pieces[index].extraLanes = slot.lines - 1
            }
        }
    }

    /// 제목이 한 줄에 다 안 들어가는 하루짜리 일정 칩은, 바로 아래 줄이 그 칸에서 비어 있으면 그 줄까지 쓴다.
    /// 이미 빈 자리만 쓰므로 줄 배정·여러 날 막대·"+N"·금액 줄은 그대로다.
    /// - "+N" 칸: 표시 줄이 차 있어서 그 위 칩은 늘지 않는다. "+1" 대신 올린 칩은 마지막 줄이라 늘지 않는다.
    private static func growSingleDayChips(
        _ pieces: inout [CalLanePiece],
        overflow: [CalOverflowMark],
        capacity: [Int],
        isTooLong: (CalLanePiece) -> Bool
    ) {
        var taken: [Set<Int>] = Array(repeating: [], count: 7)
        for piece in pieces {
            for column in piece.startColumn...piece.endColumn where column >= 0 && column < 7 {
                taken[column].formUnion(piece.lane...(piece.lane + piece.extraLanes))
            }
        }
        for mark in overflow where mark.column >= 0 && mark.column < 7 {
            taken[mark.column].insert(mark.lane)
        }
        let order = pieces.indices.sorted { pieces[$0].lane < pieces[$1].lane }
        for index in order {
            let piece = pieces[index]
            guard isSingleDayChip(piece), piece.extraLanes == 0, isTooLong(piece) else { continue }
            let column = piece.startColumn
            guard column >= 0, column < 7, column < capacity.count else { continue }
            var extra = 0
            while extra < maxChipLines - 1 {
                let next = piece.lane + extra + 1
                guard next < capacity[column], !taken[column].contains(next) else { break }
                extra += 1
            }
            guard extra > 0 else { continue }
            for lane in (piece.lane + 1)...(piece.lane + extra) {
                taken[column].insert(lane)
            }
            pieces[index].extraLanes = extra
        }
    }

    /// 칸마다 보이는 줄 수(limit) 안에 들어가는 부분만 이어진 조각으로 자른다.
    /// 이 주 안에서 이어진 막대에는 제목이 한 번만 (맨 앞) 붙는다. 가려진 칸 때문에 끊긴 조각은
    /// 서로 떨어져 보이므로 조각마다 제목을 붙여 이름 없는 색 막대가 생기지 않게 한다.
    /// 둥근 끝은 실제 시작·끝에만.
    private static func visiblePieces(of item: CalLaneItem, limit: [Int]) -> [CalLanePiece] {
        var pieces: [CalLanePiece] = []
        var runStart: Int? = nil
        for column in item.startColumn...(item.endColumn + 1) {
            let isVisible = column <= item.endColumn && column >= 0 && column < limit.count && item.lane < limit[column]
            if isVisible {
                if runStart == nil {
                    runStart = column
                }
            } else if let start = runStart {
                let end = column - 1
                pieces.append(CalLanePiece(
                    id: item.id + "-" + String(start),
                    item: item,
                    lane: item.lane,
                    startColumn: start,
                    endColumn: end,
                    showsTitle: true,
                    roundsLeading: start == item.startColumn && !item.continuesFromPrevious,
                    roundsTrailing: end == item.endColumn && !item.continuesToNext
                ))
                runStart = nil
            }
        }
        return pieces
    }
}

// MARK: - Grid body

private struct CalMonthGridBody: View {
    let weeks: [CalWeekLayout]
    let size: CGSize
    let metrics: CalGridMetrics
    let today: DayKey
    let selectedDay: DayKey
    let calendar: Calendar
    let onSelect: (DayKey) -> Void
    let onAdd: (QuickAddKind, DayKey) -> Void

    var body: some View {
        if size.width > 1, size.height > 1, !weeks.isEmpty {
            VStack(spacing: 0) {
                ForEach(weeks) { week in
                    CalWeekRowView(
                        week: week,
                        metrics: metrics,
                        cellWidth: cellWidth,
                        rowHeight: rowHeight,
                        today: today,
                        selectedDay: selectedDay,
                        calendar: calendar,
                        onSelect: onSelect,
                        onAdd: onAdd
                    )
                }
            }
        } else {
            Color.clear
        }
    }

    var cellWidth: CGFloat { size.width / 7 }

    var rowHeight: CGFloat { size.height / CGFloat(max(weeks.count, 1)) }
}

// MARK: - Week row

/// 한 주: 아래층은 누를 수 있는 날짜 칸 7개, 위층은 일정 막대(터치는 아래 칸으로 지나간다).
private struct CalWeekRowView: View {
    let week: CalWeekLayout
    let metrics: CalGridMetrics
    let cellWidth: CGFloat
    let rowHeight: CGFloat
    let today: DayKey
    let selectedDay: DayKey
    let calendar: Calendar
    let onSelect: (DayKey) -> Void
    let onAdd: (QuickAddKind, DayKey) -> Void

    var body: some View {
        let resolved = CalLayoutBuilder.resolve(week: week, metrics: metrics, cellWidth: cellWidth, rowHeight: rowHeight)
        return ZStack(alignment: .topLeading) {
            cells(resolved)
            lanes(plan: resolved.plan)
        }
        .frame(width: rowWidth, height: rowHeight, alignment: .topLeading)
    }

    private var rowWidth: CGFloat { cellWidth * 7 }

    private func cells(_ resolved: CalRowResolved) -> some View {
        HStack(spacing: 0) {
            ForEach(week.days, id: \.column) { info in
                CalDayButton(
                    info: info,
                    today: today,
                    selectedDay: selectedDay,
                    amountLines: value(at: info.column, in: resolved.cellAmountLines) ?? 0,
                    amountTop: value(at: info.column, in: resolved.amountTops) ?? 0,
                    metrics: metrics,
                    width: cellWidth,
                    height: rowHeight,
                    calendar: calendar,
                    onSelect: onSelect,
                    onAdd: onAdd
                )
            }
        }
    }

    private func lanes(plan: CalRowPlan) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(plan.pieces) { piece in
                CalPieceView(piece: piece, rect: rect(for: piece), metrics: metrics)
            }
            ForEach(plan.overflow) { mark in
                CalOverflowView(count: mark.count, rect: rect(for: mark), metrics: metrics)
            }
            ForEach(plan.dotColumns, id: \.self) { column in
                Circle()
                    .fill(Theme.textTertiary)
                    .frame(width: 5, height: 5)
                    .offset(x: dotX(column: column), y: metrics.topBlock + 1)
            }
        }
        .frame(width: rowWidth, height: rowHeight, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func rect(for piece: CalLanePiece) -> CGRect {
        // 앞뒤 주로 이어지는 막대는 끝까지 붙이고, 거기서 시작하거나 끝나는 칩만 띄운다
        let leading: CGFloat = piece.roundsLeading ? CalGridStyle.leadingInset(column: piece.startColumn) : 0
        let trailing: CGFloat = piece.roundsTrailing ? CalGridStyle.trailingInset(column: piece.endColumn) : 0
        let columns = CGFloat(piece.endColumn - piece.startColumn + 1)
        let x: CGFloat = CGFloat(piece.startColumn) * cellWidth + leading
        let width: CGFloat = columns * cellWidth - leading - trailing
        let y: CGFloat = metrics.topBlock + CGFloat(piece.lane) * metrics.laneStride
        let height: CGFloat = metrics.laneHeight + CGFloat(piece.extraLanes) * metrics.laneStride
        return CGRect(x: x, y: y, width: max(width, 0), height: height)
    }

    private func value<Value>(at column: Int, in list: [Value]) -> Value? {
        list.indices.contains(column) ? list[column] : nil
    }

    private func rect(for mark: CalOverflowMark) -> CGRect {
        let leading = CalGridStyle.leadingInset(column: mark.column)
        let width: CGFloat = cellWidth - leading - CalGridStyle.trailingInset(column: mark.column)
        let x: CGFloat = CGFloat(mark.column) * cellWidth + leading
        let y: CGFloat = metrics.topBlock + CGFloat(mark.lane) * metrics.laneStride
        return CGRect(x: x, y: y, width: max(width, 0), height: metrics.laneHeight)
    }

    private func dotX(column: Int) -> CGFloat {
        CGFloat(column) * cellWidth + cellWidth / 2 - 2.5
    }
}

// MARK: - Lane views

/// 일정 막대 조각 또는 공휴일 이름
private struct CalPieceView: View {
    let piece: CalLanePiece
    let rect: CGRect
    let metrics: CalGridMetrics

    var body: some View {
        content
            .frame(width: rect.width, height: rect.height, alignment: .topLeading)
            .offset(x: rect.minX, y: rect.minY)
    }

    @ViewBuilder
    private var content: some View {
        if piece.item.isHoliday {
            Text(piece.item.title)
                .font(.system(size: metrics.holidayFontSize, weight: .semibold))
                .foregroundStyle(Theme.holiday)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: rect.width, height: rect.height)
        } else {
            CalChipView(
                title: piece.showsTitle ? piece.item.title : nil,
                palette: piece.item.palette,
                roundsLeading: piece.roundsLeading,
                roundsTrailing: piece.roundsTrailing,
                width: rect.width,
                laneHeight: metrics.laneHeight,
                height: rect.height,
                maxLines: piece.extraLanes + 1,
                fontSize: metrics.chipFontSize
            )
        }
    }
}

/// 옅은 색 일정 칩 (아이폰 캘린더처럼 옅은 바탕에 같은 색의 진한 글자).
/// - 보통: 한 줄. 넘치면 끝을 "…"로 줄인다 (글자 중간에서 끊기지 않게).
/// - 하루짜리 일정이고 그 칸에 줄이 남으면(maxLines > 1): 제목이 한 줄에 들어가면 평소와 같고,
///   안 들어가면 아이폰 기본 캘린더처럼 두 줄까지 보여 준다. 그래도 넘치면 끝을 "…"로 줄인다.
private struct CalChipView: View {
    let title: String?
    let palette: PaletteColor
    let roundsLeading: Bool
    let roundsTrailing: Bool
    let width: CGFloat
    /// 한 줄 칩 높이
    let laneHeight: CGFloat
    /// 쓸 수 있는 높이 (maxLines 가 1 이면 laneHeight 와 같다)
    let height: CGFloat
    let maxLines: Int
    let fontSize: CGFloat

    var body: some View {
        if let title, maxLines > 1 {
            wrappingChip(title)
                .frame(width: width, height: height, alignment: .topLeading)
        } else {
            label
                .frame(width: width, height: height, alignment: .leading)
                .background {
                    shape.fill(palette.softFill)
                }
                .clipShape(shape)
        }
    }

    /// 한 줄에 다 들어가면 평소 칩과 같은 크기, 길면 두 줄 자리를 꽉 채운다
    /// (글자 높이만큼만 칠하면 바로 아래 일정과의 간격이 다른 곳보다 벌어져 보인다).
    private func wrappingChip(_ title: String) -> some View {
        ViewThatFits(in: .horizontal) {
            chipBody(title, lines: 1, height: laneHeight)
            chipBody(title, lines: maxLines, height: height)
        }
    }

    private func chipBody(_ title: String, lines: Int, height: CGFloat) -> some View {
        Text(title)
            .font(.system(size: fontSize, weight: .semibold))
            .foregroundStyle(palette.onSoft)
            .lineLimit(lines)
            .truncationMode(.tail)
            .multilineTextAlignment(.leading)
            .padding(.leading, CalGridStyle.chipTextLeading)
            .padding(.trailing, CalGridStyle.chipTextTrailing)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: height)
            .background {
                shape.fill(palette.softFill)
            }
            .clipShape(shape)
    }

    private var shape: UnevenRoundedRectangle {
        let leading: CGFloat = roundsLeading ? 4 : 0
        let trailing: CGFloat = roundsTrailing ? 4 : 0
        return UnevenRoundedRectangle(
            topLeadingRadius: leading,
            bottomLeadingRadius: leading,
            bottomTrailingRadius: trailing,
            topTrailingRadius: trailing,
            style: .continuous
        )
    }

    @ViewBuilder
    private var label: some View {
        if let title {
            Text(title)
                .font(.system(size: fontSize, weight: .semibold))
                .foregroundStyle(palette.onSoft)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.leading, CalGridStyle.chipTextLeading)
                .padding(.trailing, CalGridStyle.chipTextTrailing)
        } else {
            Color.clear
        }
    }
}

/// "+2"
private struct CalOverflowView: View {
    let count: Int
    let rect: CGRect
    let metrics: CalGridMetrics

    var body: some View {
        Text(verbatim: "+" + String(count))
            .font(.system(size: metrics.chipFontSize, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
            .fixedSize()
            .padding(.leading, 4)
            .frame(width: rect.width, height: rect.height, alignment: .leading)
            .clipped()
            .offset(x: rect.minX, y: rect.minY)
    }
}

// MARK: - Day cell

/// 누를 수 있는 날짜 칸 (길게 누르면 추가 메뉴 + 그 날 미리보기)
private struct CalDayButton: View {
    let info: CalDayInfo
    let today: DayKey
    let selectedDay: DayKey
    let amountLines: Int
    let amountTop: CGFloat
    let metrics: CalGridMetrics
    let width: CGFloat
    let height: CGFloat
    let calendar: Calendar
    let onSelect: (DayKey) -> Void
    let onAdd: (QuickAddKind, DayKey) -> Void

    var body: some View {
        if let day = info.day {
            dayButton(day)
        } else {
            Color.clear
                .frame(width: width, height: height)
                .accessibilityHidden(true)
        }
    }

    private func dayButton(_ day: DayKey) -> some View {
        let isSelected = day == selectedDay
        let traits: AccessibilityTraits = isSelected ? [.isSelected] : []
        return Button {
            onSelect(day)
        } label: {
            CalDayCellView(
                info: info,
                day: day,
                isToday: day == today,
                isSelected: isSelected,
                amountLines: amountLines,
                amountTop: amountTop,
                metrics: metrics,
                width: width,
                height: height
            )
        }
        .buttonStyle(CalCellPressStyle())
        .contextMenu {
            menuItems(for: day)
        } preview: {
            CalDayPeekCard(info: info, day: day, today: today, calendar: calendar)
        }
        .accessibilityLabel(info.accessibilityText)
        .accessibilityHint("두 번 탭하면 이 날의 일정과 내역을 볼 수 있어요")
        .accessibilityAddTraits(traits)
        .accessibilityAction(named: Text("일정 추가")) { onAdd(.event, day) }
        .accessibilityAction(named: Text("지출 입력")) { onAdd(.expense, day) }
        .accessibilityAction(named: Text("수입 입력")) { onAdd(.income, day) }
    }

    @ViewBuilder
    private func menuItems(for day: DayKey) -> some View {
        Button {
            onAdd(.event, day)
        } label: {
            Label("일정 추가", systemImage: QuickAddKind.event.systemImage)
        }
        Button {
            onAdd(.expense, day)
        } label: {
            Label("지출 입력", systemImage: QuickAddKind.expense.systemImage)
        }
        Button {
            onAdd(.income, day)
        } label: {
            Label("수입 입력", systemImage: QuickAddKind.income.systemImage)
        }
        Divider()
        Button {
            onSelect(day)
        } label: {
            Label("이 날 자세히 보기", systemImage: "list.bullet")
        }
    }
}

/// 날짜 칸의 모습: 맨 위에 날짜 숫자, 마지막 일정 바로 아래에 하루 금액
private struct CalDayCellView: View {
    let info: CalDayInfo
    let day: DayKey
    let isToday: Bool
    let isSelected: Bool
    let amountLines: Int
    /// 금액이 시작하는 높이
    let amountTop: CGFloat
    let metrics: CalGridMetrics
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        ZStack(alignment: .top) {
            numberBadge
                .padding(.top, metrics.topPadding)
            amountStack
                .padding(.top, amountTop)
        }
        .frame(width: width, height: height, alignment: .top)
    }

    private var numberBadge: some View {
        Text(verbatim: String(day.day))
            .font(.system(size: metrics.numberFontSize, weight: numberWeight))
            .monospacedDigit()
            .foregroundStyle(numberColor)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: metrics.badgeHeight * 1.45, height: metrics.badgeHeight)
            .background {
                Capsule().fill(badgeFill)
            }
            .animation(Theme.quick, value: isSelected)
    }

    private var numberWeight: Font.Weight {
        isToday || isSelected ? .bold : .semibold
    }

    /// 오늘: 노란 알약 + 짙은 숫자. 고른 날: 회색 알약.
    private var numberColor: Color {
        if isToday { return Theme.textOnAccent }
        return Theme.dayNumberColor(weekday: info.weekday, isHoliday: !info.holidayNames.isEmpty)
    }

    private var badgeFill: Color {
        if isToday { return Theme.today }
        if isSelected { return Theme.track }
        return Color.clear
    }

    private var amountStack: some View {
        VStack(spacing: 0) {
            ForEach(displayedAmounts) { line in
                Text(line.text)
                    .font(.system(size: metrics.amountFontSize, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(line.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 2)
                    .frame(width: width, height: metrics.amountLineHeight)
            }
        }
        .frame(height: CGFloat(amountLines) * metrics.amountLineHeight, alignment: .top)
    }

    /// 수입, 그 아래 지출. 한 줄만 들어가면 지출을 먼저 보여 준다.
    /// 일정보다 앞서 보이지 않게 지출은 회색, 수입은 빨강.
    private var displayedAmounts: [CalAmountLine] {
        guard amountLines > 0 else { return [] }
        var lines: [CalAmountLine] = []
        let hasExpense = info.expense > 0
        if info.income > 0 && (!hasExpense || amountLines >= 2) {
            lines.append(CalAmountLine(
                id: "income",
                text: WonFormat.compactSigned(info.income, kind: .income),
                color: Theme.income
            ))
        }
        if hasExpense {
            lines.append(CalAmountLine(
                id: "expense",
                text: WonFormat.compactSigned(info.expense, kind: .expense),
                color: Theme.textSecondary
            ))
        }
        return Array(lines.suffix(amountLines))
    }
}

private struct CalAmountLine: Identifiable {
    var id: String
    var text: String
    var color: Color
}

/// 칸을 누르는 동안 옅은 둥근 면을 깐다.
private struct CalCellPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.elevated)
                    .padding(2)
                    .opacity(configuration.isPressed ? 1 : 0)
            }
            .contentShape(Rectangle())
            .animation(.easeOut(duration: configuration.isPressed ? 0.08 : 0.25), value: configuration.isPressed)
    }
}

// MARK: - Peek (context menu preview)

/// 날짜를 길게 눌렀을 때 메뉴 위에 뜨는 그 날 미리보기
private struct CalDayPeekCard: View {
    let info: CalDayInfo
    let day: DayKey
    let today: DayKey
    let calendar: Calendar

    private static let maxEvents = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            titleRow
            if !info.holidayNames.isEmpty {
                holidayRow
            }
            eventsBlock
            if info.expense > 0 || info.income > 0 {
                amountsBlock
            }
        }
        .padding(16)
        .frame(width: 280, alignment: .leading)
        .background(Theme.card)
    }

    private var titleRow: some View {
        HStack(spacing: 6) {
            Text(DateText.dayTitle(day, calendar: calendar))
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if day == today {
                TagLabel("오늘", palette: .yellow)
            }
            Spacer(minLength: 0)
        }
    }

    private var holidayRow: some View {
        HStack(spacing: 6) {
            ForEach(info.holidayNames, id: \.self) { name in
                TagLabel(name, palette: .red)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var eventsBlock: some View {
        if info.occurrences.isEmpty {
            Text("일정이 없어요")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(visibleOccurrences) { occurrence in
                    eventLine(occurrence)
                }
                if hiddenCount > 0 {
                    Text(verbatim: "외 " + String(hiddenCount) + "개")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    private var visibleOccurrences: [EventOccurrence] {
        Array(info.occurrences.prefix(CalDayPeekCard.maxEvents))
    }

    private var hiddenCount: Int {
        max(0, info.occurrences.count - CalDayPeekCard.maxEvents)
    }

    private func eventLine(_ occurrence: EventOccurrence) -> some View {
        HStack(spacing: 8) {
            Capsule()
                .fill(occurrence.color.color)
                .frame(width: 4, height: 18)
            Text(CalLayoutBuilder.chipTitle(occurrence.title))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 6)
            Text(timeText(of: occurrence))
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .layoutPriority(1)
        }
    }

    private func timeText(of occurrence: EventOccurrence) -> String {
        let first = EventExpander.firstDay(of: occurrence, calendar: calendar)
        let last = EventExpander.lastDay(of: occurrence, calendar: calendar)
        if first != last {
            return DateText.dayRange(from: first, to: last)
        }
        if occurrence.isAllDay {
            return "하루 종일"
        }
        return DateText.time(occurrence.start)
    }

    private var amountsBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            if info.expense > 0 {
                amountLine(
                    label: info.isPending ? "예정 지출" : "지출",
                    amount: WonFormat.full(info.expense),
                    // 예정 금액은 날짜 시트·달 머리글과 같이 옅은 색
                    color: info.isPending ? Theme.textSecondary : Theme.textPrimary
                )
            }
            if info.income > 0 {
                amountLine(
                    label: info.isPending ? "예정 수입" : "수입",
                    amount: WonFormat.signed(info.income, kind: .income),
                    color: info.isPending ? Theme.textSecondary : Theme.income
                )
            }
        }
    }

    private func amountLine(label: String, amount: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 8)
            Text(amount)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .layoutPriority(1)
        }
    }
}
