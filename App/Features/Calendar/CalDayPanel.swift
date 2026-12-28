import SwiftUI

// MARK: - CalDayPanel

/// 달력 아래에 이어지는, 고른 날의 내용 (사용자가 준 시안 v4.3, 2026-12-29).
/// - 머리글 "22일 화요일 ›"과 그 날 쓴 돈. 누르면 하루 창이 열린다.
/// - 일정 카드: 시간과 장소, 이어 둔 지출이 있으면 카테고리별 막대. 누르면 일정 창.
/// - 그 날의 내역 몇 줄. 많으면 "모두 보기"로 하루 창에 보낸다.
/// - "일정 +" "지출 +" "수입 +": 이 날짜로 바로 적는다.
///
/// 같은 날이면 다시 그리지 않게 `.equatable()` 을 붙여 쓴다. 저장소 내용이 바뀌면 알아서 다시 그린다.
struct CalDayPanel: View, Equatable {
    let day: DayKey

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(day: DayKey) {
        self.day = day
    }

    nonisolated static func == (lhs: CalDayPanel, rhs: CalDayPanel) -> Bool {
        lhs.day == rhs.day
    }

    var body: some View {
        let occurrences = store.occurrences(on: day)
        let entries = store.entries(on: day)
        let rowIDs: [String] = occurrences.map { $0.id } + entries.map { $0.id }
        VStack(alignment: .leading, spacing: 0) {
            CalPanelHeader(
                day: day,
                today: store.today,
                holidayName: store.holidays(on: day).first?.name,
                total: store.dayTotal(on: day),
                calendar: store.calendar
            ) {
                router.showDay(day)
            }
            if !occurrences.isEmpty {
                eventCards(occurrences)
                    .padding(.top, 4)
                    .padding(.bottom, 8)
            }
            if !entries.isEmpty {
                entryRows(entries)
            }
            if occurrences.isEmpty && entries.isEmpty {
                Text("이 날은 아직 비어 있어요")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.vertical, 6)
                    .transition(.opacity)
            }
            addPills
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        // 적거나 지운 줄이 툭 생기거나 사라지지 않게
        .animation(reduceMotion ? nil : Motion.settle, value: rowIDs)
    }

    private var rowTransition: AnyTransition {
        reduceMotion ? .opacity : .dropIn
    }

    // MARK: Events

    private func eventCards(_ occurrences: [EventOccurrence]) -> some View {
        VStack(spacing: 8) {
            ForEach(occurrences) { occurrence in
                eventCard(occurrence)
                    .transition(rowTransition)
            }
        }
    }

    private func eventCard(_ occurrence: EventOccurrence) -> some View {
        let spending = store.spending(for: occurrence)
        return Button {
            router.present(occurrence: occurrence)
        } label: {
            CalPanelEventCard(
                occurrence: occurrence,
                day: day,
                spending: spending,
                parts: parts(of: spending)
            )
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.98))
    }

    private func parts(of spending: EventSpending) -> [CalPanelSpendingPart] {
        spending.slices.map { slice in
            let category = store.category(slice.categoryID)
            return CalPanelSpendingPart(
                id: slice.id,
                name: LedgerCopy.categoryName(category),
                palette: category?.color ?? .gray,
                amount: slice.amount,
                share: slice.share
            )
        }
    }

    // MARK: Entries

    /// 이보다 많으면 줄이고 하루 창으로 보낸다
    private static let maxEntries = 5

    private func entryRows(_ entries: [LedgerEntry]) -> some View {
        // 한 줄만 남으면 "모두 보기" 대신 그 줄을 그대로 보여 준다
        let limit = entries.count <= Self.maxEntries + 1 ? entries.count : Self.maxEntries
        let shown = Array(entries.prefix(limit))
        return VStack(spacing: 0) {
            ForEach(shown) { entry in
                entryRow(entry)
                    .transition(rowTransition)
            }
            if entries.count > shown.count {
                moreButton(count: entries.count)
                    .transition(.opacity)
            }
        }
    }

    private func entryRow(_ entry: LedgerEntry) -> some View {
        Button {
            router.present(entry: entry)
        } label: {
            TransactionRow(
                entry: entry,
                category: store.category(entry.categoryID),
                paymentMethod: store.paymentMethod(entry.paymentMethodID)
            )
        }
        .buttonStyle(RowPressButtonStyle())
        // 방금 적은 줄은 잠깐 노랗게. 글자에 붙지 않게 좌우로 조금 넓힌다
        .padding(.horizontal, 10)
        .ledgerJustAddedGlow(entry.transactionID)
        .padding(.horizontal, -10)
    }

    private func moreButton(count: Int) -> some View {
        Button {
            router.showDay(day)
        } label: {
            HStack(spacing: 4) {
                Text("내역 " + WonFormat.number(count) + "건 모두 보기")
                    .font(.footnote.weight(.semibold))
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
            }
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
    }

    // MARK: Add

    private var addPills: some View {
        HStack(spacing: 8) {
            addPill(.event)
            addPill(.expense)
            addPill(.income)
        }
        .padding(.top, 4)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func addPill(_ kind: QuickAddKind) -> some View {
        CalPanelAddPill(kind: kind) {
            CalQuickDate.present(kind, on: day, store: store, router: router)
        }
    }
}

// MARK: - Header

/// "22일 화요일 ›  D-3" 과 오른쪽의 그 날 쓴 돈
private struct CalPanelHeader: View {
    let day: DayKey
    let today: DayKey
    let holidayName: String?
    let total: MonthLedger.DayTotal
    let calendar: Calendar
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 6) {
                title
                    .layoutPriority(1)
                tags
                    // 빈칸보다 먼저 남은 폭을 다 받아야 들어갈 수 있는 이름표를 빼지 않는다
                    .layoutPriority(0.5)
                Spacer(minLength: 8)
                amounts
                    .layoutPriority(1)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.98))
        .accessibilityLabel(spokenText)
        .accessibilityHint("두 번 탭하면 이 날을 크게 열어요")
        .accessibilityAddTraits(.isHeader)
    }

    private var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(DateText.dayWithWeekday(day, calendar: calendar))
                .font(.headline.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.textTertiary)
        }
    }

    /// 글자가 크거나 금액이 길어 자리가 모자라면 공휴일 이름만, 그래도 모자라면 모두 뺀다 (하루 창에는 다 나온다)
    @ViewBuilder
    private var tags: some View {
        if relativeText != nil || holidayName != nil {
            ViewThatFits(in: .horizontal) {
                tagRow(relative: relativeText, holiday: holidayName)
                tagRow(relative: holidayName == nil ? relativeText : nil, holiday: holidayName)
                Color.clear
                    .frame(width: 0, height: 0)
            }
        }
    }

    private func tagRow(relative: String?, holiday: String?) -> some View {
        HStack(spacing: 6) {
            if let relative {
                TagLabel(relative, palette: day == today ? .yellow : .gray)
            }
            if let holiday {
                TagLabel(holiday, palette: .red)
            }
        }
    }

    /// 하루 창과 같은 규칙: 오늘, 내일, 어제, 앞으로 남은 날은 "D-3"
    private var relativeText: String? {
        let distance = today.days(to: day, calendar: calendar)
        switch distance {
        case 0: return "오늘"
        case 1: return "내일"
        case -1: return "어제"
        case 2...999: return "D-" + String(distance)
        default: return nil
        }
    }

    // MARK: Amounts

    private var expense: Won { total.expense + total.pendingExpense }
    private var income: Won { total.income + total.pendingIncome }

    @ViewBuilder
    private var amounts: some View {
        if expense > 0 || income > 0 {
            VStack(alignment: .trailing, spacing: 1) {
                if expense > 0 {
                    amount(expense, kind: .expense, isMain: true)
                }
                if income > 0 {
                    amount(income, kind: .income, isMain: expense == 0)
                }
            }
        }
    }

    private func amount(_ value: Won, kind: TransactionKind, isMain: Bool) -> some View {
        AmountText(
            value,
            kind: kind,
            showsSign: true,
            size: isMain ? 16 : 12,
            weight: isMain ? .bold : .semibold,
            isPending: day > today,
            keepsSize: true
        )
    }

    private var spokenText: String {
        var pieces: [String] = [DateText.dayTitle(day, calendar: calendar)]
        if let relativeText {
            pieces.append(relativeText)
        }
        if let holidayName {
            pieces.append(holidayName)
        }
        let prefix = day > today ? "예정 " : ""
        if expense > 0 {
            pieces.append(prefix + "지출 " + WonFormat.full(expense))
        }
        if income > 0 {
            pieces.append(prefix + "수입 " + WonFormat.full(income))
        }
        return pieces.joined(separator: ", ")
    }
}

// MARK: - Event card

/// 일정에 쓴 돈 가운데 카테고리 하나의 몫
private struct CalPanelSpendingPart: Identifiable, Equatable {
    var id: String
    var name: String
    var palette: PaletteColor
    var amount: Won
    /// 0...1
    var share: Double
}

/// 일정 한 건: 왼쪽 색 막대, 제목, 시간과 장소. 이어 둔 지출이 있으면 건수와 카테고리별 막대까지
private struct CalPanelEventCard: View {
    let occurrence: EventOccurrence
    let day: DayKey
    let spending: EventSpending
    let parts: [CalPanelSpendingPart]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                titleBlock
                Spacer(minLength: 4)
                if !spending.isEmpty {
                    linkText
                        .layoutPriority(1)
                }
            }
            .padding(.leading, 14)
            // 색 막대는 제목 옆에만. 아래 지출 막대는 카드 안쪽 끝에서 시작한다
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(occurrence.color.color)
                    .frame(width: 4)
            }
            if !spending.isEmpty {
                CalPanelSpendingBar(parts: parts)
                legend
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenText)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(CalLayoutBuilder.chipTitle(occurrence.title))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(CalEventText.detail(of: occurrence, on: day))
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    /// "지출 4건 ›"
    private var linkText: some View {
        HStack(spacing: 4) {
            Image(systemName: "link")
                .font(.caption2.weight(.semibold))
            Text("지출 " + WonFormat.number(spending.count) + "건")
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.bold))
        }
        .foregroundStyle(Theme.textSecondary)
        .lineLimit(1)
        .fixedSize()
    }

    /// 큰 순서로 셋까지. 자리가 모자라면 하나씩 줄인다
    private var legend: some View {
        ViewThatFits(in: .horizontal) {
            legendRow(count: 3)
            legendRow(count: 2)
            legendRow(count: 1)
        }
    }

    private func legendRow(count: Int) -> some View {
        HStack(spacing: 12) {
            ForEach(Array(parts.prefix(count))) { part in
                legendItem(part)
            }
            // 막대에는 있는데 이름이 없는 조각이 남으면 몇 가지인지 알려 준다
            if parts.count > count {
                Text("외 " + String(parts.count - count) + "가지")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .lineLimit(1)
    }

    private func legendItem(_ part: CalPanelSpendingPart) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(part.palette.slice)
                .frame(width: 7, height: 7)
            Text(part.name)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            Text(WonFormat.number(part.amount))
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
        }
    }

    private var spokenText: String {
        var pieces: [String] = [
            CalLayoutBuilder.chipTitle(occurrence.title),
            CalEventText.detail(of: occurrence, on: day),
        ]
        if !spending.isEmpty {
            pieces.append("이어 둔 지출 " + String(spending.count) + "건, " + WonFormat.full(spending.total))
        }
        return pieces.joined(separator: ", ")
    }
}

/// 카테고리별 몫을 나란히 이은 얇은 막대. 나타날 때 왼쪽부터 차오른다
private struct CalPanelSpendingBar: View {
    let parts: [CalPanelSpendingPart]

    private let gap: CGFloat = 2
    private let height: CGFloat = 5

    var body: some View {
        GrowingIn(delay: 0.06) { grown in
            GeometryReader { geometry in
                segments(width: geometry.size.width)
                    .mask(alignment: .leading) {
                        Rectangle()
                            .frame(width: geometry.size.width * CGFloat(grown))
                    }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private func segments(width: CGFloat) -> some View {
        let gaps: CGFloat = gap * CGFloat(max(parts.count - 1, 0))
        let room: CGFloat = max(width - gaps, 0)
        return HStack(spacing: gap) {
            ForEach(parts) { part in
                Capsule()
                    .fill(part.palette.slice)
                    .frame(width: max(room * CGFloat(part.share), 2), height: height)
            }
        }
        .frame(width: width, alignment: .leading)
    }
}

// MARK: - Add pill

/// "지출 +" 알약. 하루 창의 알약과 같은 모양이다
private struct CalPanelAddPill: View {
    let kind: QuickAddKind
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(kind.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(kind == .income ? Theme.income : Theme.textPrimary)
                    .lineLimit(1)
                    .fixedSize()
                Image(systemName: "plus")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 19, height: 19)
                    .background(Theme.background, in: Circle())
            }
            .padding(.leading, 12)
            .padding(.trailing, 5)
            .frame(minHeight: 30)
            .background(Theme.elevated, in: Capsule())
            // 보이는 것보다 넉넉하게 눌리게
            .padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.95))
        .accessibilityLabel(kind == .event ? "일정 추가" : kind.title + " 입력")
    }
}

// MARK: - Event text

/// 달력 탭에서 일정의 시간을 적는 말
enum CalEventText {
    /// 줄 끝에 짧게: "오후 2:00", "하루 종일", 여러 날이면 "12.22 – 12.24"
    static func short(of occurrence: EventOccurrence, calendar: Calendar) -> String {
        let first = EventExpander.firstDay(of: occurrence, calendar: calendar)
        let last = EventExpander.lastDay(of: occurrence, calendar: calendar)
        if first != last {
            return DateText.dayRange(from: first, to: last)
        }
        return occurrence.isAllDay ? "하루 종일" : DateText.time(occurrence.start)
    }

    /// 시간과 장소: "오후 2:00 – 3:00 · 강남역". 여러 날에 걸친 일정은 보고 있는 날에 맞춰 "오전 10:00까지"처럼 적는다
    static func detail(of occurrence: EventOccurrence, on day: DayKey) -> String {
        let place = occurrence.location.trimmingCharacters(in: .whitespacesAndNewlines)
        let when = timeText(of: occurrence, on: day)
        return place.isEmpty ? when : when + " · " + place
    }

    private static func timeText(of occurrence: EventOccurrence, on day: DayKey) -> String {
        let first = occurrence.firstDay
        let last = occurrence.lastDay
        if occurrence.isAllDay {
            return first == last ? "하루 종일" : DateText.dayRange(from: first, to: last)
        }
        if first == last {
            return DateText.timeRange(start: occurrence.start, end: occurrence.end)
        }
        if day == first {
            return DateText.time(occurrence.start) + "부터"
        }
        if day == last {
            return DateText.time(occurrence.end) + "까지"
        }
        return "하루 종일"
    }
}
