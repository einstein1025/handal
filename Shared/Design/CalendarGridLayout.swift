import SwiftUI
import UIKit

// 달력 한 주에 일정 띠를 놓는 계산. 앱의 달력 화면과 달력·이번 주 위젯이 함께 써서 띠가 똑같이 보인다.

// MARK: - Shared constants

/// 달력 격자 배치 상수 (요일 줄과 격자가 같은 좌우 여백을 써야 칸이 맞는다)
enum CalGridStyle {
    /// 일정 칩과 칸 사이 여백
    static let chipInset: CGFloat = 1.5
    /// 첫 칸·마지막 칸의 칩이 화면 끝에 붙어 보이지 않게 두는 여백
    static let chipEdgeInset: CGFloat = 4
    /// 칩 안에서 제목 앞뒤 여백
    static let chipTextLeading: CGFloat = 4
    static let chipTextTrailing: CGFloat = 2

    /// 칩 글자 굵기. 제목 너비를 잴 때도 같은 굵기를 쓴다 (아이폰 캘린더처럼 조금 굵게)
    static let chipFontWeight: Font.Weight = .semibold
    static let chipUIFontWeight: UIFont.Weight = .semibold

    static func leadingInset(column: Int) -> CGFloat { column == 0 ? chipEdgeInset : chipInset }

    static func trailingInset(column: Int) -> CGFloat { column == 6 ? chipEdgeInset : chipInset }
}

// MARK: - Metrics

/// 칸 안의 세로 배치 치수
struct CalGridMetrics: Equatable {
    var numberFontSize: CGFloat
    var badgeHeight: CGFloat
    var laneHeight: CGFloat
    var laneSpacing: CGFloat
    var chipFontSize: CGFloat
    var holidayFontSize: CGFloat
    var amountFontSize: CGFloat
    var amountLineHeight: CGFloat
    var topPadding: CGFloat = 4
    var bottomPadding: CGFloat = 4
    /// 날짜 숫자와 첫 일정 사이. 위 여백과 이 값을 1pt 만 늘려도 393pt 폭 아이폰에서 일정이 한 줄 덜 보인다
    var badgeSpacing: CGFloat = 4
    var chipInset: CGFloat = CalGridStyle.chipInset
    var chipEdgeInset: CGFloat = CalGridStyle.chipEdgeInset
    var chipTextLeading: CGFloat = CalGridStyle.chipTextLeading
    var chipTextTrailing: CGFloat = CalGridStyle.chipTextTrailing

    /// 날짜 숫자 아래, 첫 줄(lane)이 시작하는 위치
    var topBlock: CGFloat { topPadding + badgeHeight + badgeSpacing }

    func leadingInset(column: Int) -> CGFloat { column == 0 ? chipEdgeInset : chipInset }

    func trailingInset(column: Int) -> CGFloat { column == 6 ? chipEdgeInset : chipInset }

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
        // 글자 크기를 바꾼 아이폰에서는 딱 맞는 높이도 소수점 끝에서 모자란 것으로 나올 수 있다
        return max(0, Int((raw + 0.001).rounded(.down)))
    }

    /// 일정 띠 조각이 놓이는 자리 (한 주의 왼쪽 위가 0, 0)
    func rect(for piece: CalLanePiece, cellWidth: CGFloat) -> CGRect {
        // 앞뒤 주로 이어지는 막대는 끝까지 붙이고, 거기서 시작하거나 끝나는 칩만 띄운다
        let leading: CGFloat = piece.roundsLeading ? leadingInset(column: piece.startColumn) : 0
        let trailing: CGFloat = piece.roundsTrailing ? trailingInset(column: piece.endColumn) : 0
        let columns = CGFloat(piece.endColumn - piece.startColumn + 1)
        let x: CGFloat = CGFloat(piece.startColumn) * cellWidth + leading
        let width: CGFloat = columns * cellWidth - leading - trailing
        let y: CGFloat = topBlock + CGFloat(piece.lane) * laneStride
        let height: CGFloat = laneHeight + CGFloat(piece.extraLanes) * laneStride
        return CGRect(x: x, y: y, width: max(width, 0), height: height)
    }

    /// "+2" 가 놓이는 자리
    func rect(for mark: CalOverflowMark, cellWidth: CGFloat) -> CGRect {
        let leading = leadingInset(column: mark.column)
        let width: CGFloat = cellWidth - leading - trailingInset(column: mark.column)
        let x: CGFloat = CGFloat(mark.column) * cellWidth + leading
        let y: CGFloat = topBlock + CGFloat(mark.lane) * laneStride
        return CGRect(x: x, y: y, width: max(width, 0), height: laneHeight)
    }
}

// MARK: - Layout model

/// 한 칸(날짜)의 정보. 그 달이 아닌 칸은 day 가 nil.
struct CalDayInfo: Equatable {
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
struct CalLaneItem: Equatable {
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
struct CalWeekLayout: Identifiable, Equatable {
    var id: Int
    /// 항상 7칸
    var days: [CalDayInfo]
    var items: [CalLaneItem]

    func contains(_ day: DayKey) -> Bool {
        days.contains { $0.day == day }
    }
}

/// 실제로 그릴 막대 조각 (칸이 모자라 가려진 칸에서는 끊긴다)
struct CalLanePiece: Identifiable {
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
struct CalOverflowMark: Identifiable {
    var id: Int { column }
    var column: Int
    var lane: Int
    var count: Int
}

struct CalRowPlan {
    var pieces: [CalLanePiece]
    var overflow: [CalOverflowMark]
    /// 일정 줄이 하나도 안 들어가는 아주 작은 칸: 숫자 아래 점으로만 표시
    var dotColumns: [Int]
}

struct CalRowResolved {
    /// 칸(열)마다 보여 줄 금액 줄 수 (항상 7개)
    var cellAmountLines: [Int]
    var plan: CalRowPlan
}

/// 계산 중인 막대 (줄 배정 전)
struct CalSpanDraft {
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

enum CalLayoutBuilder {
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
    /// - 일정은 날짜 아래에서부터, 금액은 칸 맨 아래에 붙는다 (사용자 요청 2026-12-27).
    ///   일정 줄은 금액 자리를 뺀 높이만큼만 써서 서로 겹치지 않는다.
    /// - 금액이 없는 칸은 그 자리까지 일정을 더 보여 준다.
    /// - 작은 화면에서는 일정이 있는 칸만 금액 줄을 하나씩 줄여(수입 먼저) 일정이 최소 한 줄은 보이게 한다.
    /// - Parameters:
    ///   - titleLimit: 한 칸에 이름을 보여 주는 일정 수 (공휴일은 세지 않는다). 넘으면 "외 N건". nil 이면 들어가는 만큼
    ///   - wrapsLongTitles: 긴 제목을 빈 줄까지 두 줄로 늘릴지. 앱의 달력은 모두 한 줄이라 높이가 고르다 (사용자 요청 2026-12-31)
    static func resolve(
        week: CalWeekLayout,
        metrics: CalGridMetrics,
        cellWidth: CGFloat,
        rowHeight: CGFloat,
        titleLimit: Int? = nil,
        wrapsLongTitles: Bool = true
    ) -> CalRowResolved {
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
        let rowPlan = plan(
            items: week.items,
            capacities: capacities,
            titleLimit: titleLimit,
            wrapsLongTitles: wrapsLongTitles
        ) { piece in
            let column = piece.startColumn
            let width: CGFloat = cellWidth
                - metrics.leadingInset(column: column) - metrics.trailingInset(column: column)
                - metrics.chipTextLeading - metrics.chipTextTrailing
            return textWidth(piece.item.title, fontSize: metrics.chipFontSize) > width
        }
        return CalRowResolved(cellAmountLines: cellLines, plan: rowPlan)
    }

    /// 칩 제목을 한 줄로 썼을 때의 너비 (CalChipView 와 같은 글꼴)
    private static func textWidth(_ title: String, fontSize: CGFloat) -> CGFloat {
        let font = UIFont.systemFont(ofSize: fontSize, weight: CalGridStyle.chipUIFontWeight)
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
    /// 숨을 일정이 하루짜리 하나뿐이면 "+1" 대신 그 일정을 마지막 줄에 그대로 보여 준다 (이름 수를 정해 둔 때는 빼고).
    /// - Parameters:
    ///   - titleLimit: 한 칸에 이름을 보여 주는 일정 수 (nil 이면 들어가는 만큼)
    ///   - wrapsLongTitles: 긴 제목을 두 줄로 늘릴지
    ///   - isTooLong: 하루짜리 칩의 제목이 한 줄에 다 안 들어가는지
    static func plan(
        items: [CalLaneItem],
        capacities: [Int],
        titleLimit: Int? = nil,
        wrapsLongTitles: Bool = true,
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
            let allowedLanes = lanes(at: column, holding: titleLimit, in: items)
            guard maxLane[column] >= capacity || allowedLanes != nil else { continue }
            // "외 N건"이 들어갈 줄 하나를 남긴다
            let visibleLanes = min(capacity - 1, allowedLanes ?? capacity - 1)
            let hidden = items.filter { item in
                item.startColumn <= column && column <= item.endColumn && item.lane >= visibleLanes
            }
            if allowedLanes == nil, hidden.count == 1, let only = hidden.first, only.startColumn == only.endColumn {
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
        if wrapsLongTitles {
            makeRoomForLongTitles(&pieces, overflow: overflow, capacity: fullCapacity, isTooLong: isTooLong)
            growSingleDayChips(&pieces, overflow: overflow, capacity: fullCapacity, isTooLong: isTooLong)
        }
        return CalRowPlan(pieces: pieces, overflow: overflow, dotColumns: dots)
    }

    /// 이 칸의 일정이 `limit` 보다 많으면, 이름을 딱 `limit` 개 보여 주는 줄 수. 많지 않으면 nil
    private static func lanes(at column: Int, holding limit: Int?, in items: [CalLaneItem]) -> Int? {
        guard let limit else { return nil }
        let lanes = items
            .filter { !$0.isHoliday && $0.startColumn <= column && column <= $0.endColumn }
            .map(\.lane)
            .sorted()
        return lanes.count > limit ? lanes[limit] : nil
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
