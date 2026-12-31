import SwiftUI

// MARK: - CalDayPanel

/// 달력 아래에 이어지는, 고른 날의 내용 (사용자가 준 시안 v4.3, 2026-12-29).
/// - 머리글 "22일 화요일 ›". 누르면 하루 창이 열린다. 지출이 두 건 이상일 때만 날짜 아래에 "합계 13,900원"을 적는다.
///   한 건이면 바로 아래 줄에 같은 금액이 있어서 적지 않는다 (사용자 요청 2026-12-30, 내역 목록과 같은 규칙).
/// - 일정 카드: 시간, 이어 둔 지출이 있으면 카테고리별 막대. 누르면 일정 창.
///   한 건뿐이고 그 지출이 아래 줄에 있으면 막대와 금액은 뺀다 (`EventSpending.repeatsOnlyAmount`).
/// - 그 날의 내역 몇 줄. 많으면 "모두 보기"로 하루 창에 보낸다.
/// - 날짜 줄 오른쪽 끝의 "+ 추가"(`DayAddButton`): 이 날짜로 적는다. 목록 끝에 알약 단추를 두지 않는다 (사용자 요청 2026-12-31).
/// - 날짜 옆에 "오늘"이나 "D-3"을 적지 않는다 (사용자 요청 2026-12-31).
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
        let shownEntries = Self.shown(entries)
        let rowIDs: [String] = occurrences.map { $0.id } + entries.map { $0.id }
        VStack(alignment: .leading, spacing: 0) {
            CalPanelHeader(
                day: day,
                today: store.today,
                holidayName: store.holidays(on: day).first?.name,
                total: LedgerDayTotal(of: entries, includesPending: true),
                calendar: store.calendar,
                onOpen: { router.showDay(day) },
                onAdd: { kind in CalQuickDate.present(kind, on: day, store: store, router: router) }
            )
            if !occurrences.isEmpty {
                eventCards(occurrences, entries: shownEntries)
                    .padding(.top, 4)
                    .padding(.bottom, 8)
            }
            if !entries.isEmpty {
                entryRows(shownEntries, count: entries.count)
            }
            if occurrences.isEmpty && entries.isEmpty {
                Text("이 날은 아직 비어 있어요")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.vertical, 6)
                    .transition(.opacity)
            }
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

    private func eventCards(_ occurrences: [EventOccurrence], entries: [LedgerEntry]) -> some View {
        VStack(spacing: 8) {
            ForEach(occurrences) { occurrence in
                eventCard(occurrence, entries: entries)
                    .transition(rowTransition)
            }
        }
    }

    private func eventCard(_ occurrence: EventOccurrence, entries: [LedgerEntry]) -> some View {
        let spending = store.spending(for: occurrence)
        return Button {
            router.present(occurrence: occurrence)
        } label: {
            CalPanelEventCard(
                occurrence: occurrence,
                day: day,
                spending: spending,
                parts: spending.repeatsOnlyAmount(in: entries) ? [] : parts(of: spending)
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

    /// 여기에 줄로 보일 내역. 한 줄만 남으면 "모두 보기" 대신 그 줄을 그대로 보여 준다
    private static func shown(_ entries: [LedgerEntry]) -> [LedgerEntry] {
        entries.count <= maxEntries + 1 ? entries : Array(entries.prefix(maxEntries))
    }

    /// - Parameter count: 그 날의 내역 수. 보이는 줄보다 많으면 "모두 보기"를 붙인다
    private func entryRows(_ shown: [LedgerEntry], count: Int) -> some View {
        VStack(spacing: 0) {
            ForEach(shown) { entry in
                entryRow(entry)
                    .transition(rowTransition)
            }
            if count > shown.count {
                moreButton(count: count)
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
}

// MARK: - Header

/// "22일 화요일 ›" 과 오른쪽 끝의 "+ 추가". 여러 건 적은 날에는 날짜 아래에 합계
private struct CalPanelHeader: View {
    let day: DayKey
    let today: DayKey
    let holidayName: String?
    /// 한 건뿐이면 nil
    let total: LedgerDayTotal?
    let calendar: Calendar
    let onOpen: () -> Void
    let onAdd: (QuickAddKind) -> Void

    var body: some View {
        // 합계가 있든 없든 "+ 추가"가 날짜와 같은 높이에 선다
        HStack(alignment: .calPanelTitle, spacing: 8) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 3) {
                    titleRow
                        .alignmentGuide(.calPanelTitle) { $0[VerticalAlignment.center] }
                    if let total {
                        DayTotalLabel(total, size: 14, isPending: day > today, minimumScale: 0.6, keepsSize: true)
                            .transition(.opacity)
                    }
                }
                // 합계까지 두 줄이면 아래 일정 카드에 붙지 않게 조금 띄운다
                .padding(.bottom, total == nil ? 0 : 4)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(SoftPressButtonStyle(scale: 0.98))
            .accessibilityLabel(spokenText)
            .accessibilityHint("두 번 탭하면 이 날을 크게 열어요")
            .accessibilityAddTraits(.isHeader)
            DayAddButton(onSelect: onAdd)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }

    private var titleRow: some View {
        HStack(alignment: .center, spacing: 6) {
            title
                .layoutPriority(1)
            if let holidayName {
                // 글자가 커서 자리가 모자라면 이름표를 뺀다 (하루 창에는 나온다)
                ViewThatFits(in: .horizontal) {
                    TagLabel(holidayName, palette: .red)
                    Color.clear
                        .frame(width: 0, height: 0)
                }
            }
        }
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

    private var spokenText: String {
        var pieces: [String] = [DateText.dayTitle(day, calendar: calendar)]
        if let holidayName {
            pieces.append(holidayName)
        }
        if let total {
            pieces.append((day > today ? "예정 " : "") + total.spokenText)
        }
        return pieces.joined(separator: ", ")
    }
}

// MARK: - Alignment

private extension VerticalAlignment {
    private enum CalPanelTitle: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat {
            context[VerticalAlignment.center]
        }
    }

    /// 날짜 글자의 가운데. 단추처럼 날짜가 없는 쪽은 자기 가운데를 맞춘다
    static let calPanelTitle = VerticalAlignment(CalPanelTitle.self)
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

/// 일정 한 건: 왼쪽 색 막대, 제목, 시간. 이어 둔 지출이 있으면 건수와 카테고리별 막대까지
private struct CalPanelEventCard: View {
    let occurrence: EventOccurrence
    let day: DayKey
    let spending: EventSpending
    /// 비어 있으면 막대와 금액 없이 "지출 1건"만 보인다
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
            if !parts.isEmpty {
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
            pieces.append("이어 둔 지출 " + String(spending.count) + "건")
            if !parts.isEmpty {
                pieces.append(WonFormat.full(spending.total))
            }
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

    /// "오후 2:00 – 3:00". 여러 날에 걸친 일정은 보고 있는 날에 맞춰 "오전 10:00까지"처럼 적는다.
    /// 장소는 적지 않는다 (일정을 눌러 여는 창에만, 사용자 의견 2026-12-30)
    static func detail(of occurrence: EventOccurrence, on day: DayKey) -> String {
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
