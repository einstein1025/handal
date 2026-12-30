import SwiftUI

/// 일정 한 줄: 왼쪽 색 막대, 제목(반복이면 작은 반복 아이콘), 시간·장소, 여러 날 일정이면 "2/3일째".
/// 제목은 세 줄, 시간·장소는 두 줄까지 보인다 (긴 제목이 한 줄에서 잘리지 않게).
///
/// 시간 표시:
/// - 하루 종일: "하루 종일" / 여러 날: "12.10 – 12.12"
/// - 시간 일정: "오후 2:00 – 3:00", "오전 11:00 – 오후 1:00"
/// - 여러 날에 걸친 시간 일정을 특정 날(day)에서 볼 때: 첫날 "오후 2:00부터", 마지막 날 "오전 10:00까지",
///   가운데 날 "하루 종일"
///
/// 지출을 연결한 일정이면 맨 아래에 "지출 4건 · 161,000원"을 조용히 적는다 (사용자가 준 시안 v4.3, 2026-12-29).
/// 한 건뿐이고 그 지출이 같은 창에 줄로 보이면 "지출 1건"만 적는다 (`listedEntries`, 사용자 요청 2026-12-30).
///
///     EventRow(occurrence: occurrence, day: selectedDay)
///     EventRow(occurrence: occurrence, day: selectedDay, spending: store.spending(for: occurrence))
struct EventRow: View {
    private let occurrence: EventOccurrence
    private let day: DayKey?
    private let spending: EventSpending
    private let showsSpendingAmount: Bool

    /// - Parameters:
    ///   - day: 이 일정을 보고 있는 날. 주면 여러 날 일정의 "몇 번째 날"을 보여 준다.
    ///   - spending: 이 일정에 연결한 지출. 비어 있으면 아무것도 적지 않는다.
    ///   - listedEntries: 같은 화면에 줄로 보이는 내역. 여기에 있는 금액을 또 적지 않는다.
    init(
        occurrence: EventOccurrence,
        day: DayKey? = nil,
        spending: EventSpending = .empty,
        listedEntries: [LedgerEntry] = []
    ) {
        self.occurrence = occurrence
        self.day = day
        self.spending = spending
        self.showsSpendingAmount = !spending.repeatsOnlyAmount(in: listedEntries)
    }

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    // 긴 제목도 세 줄까지 다 보인다
                    Text(displayTitle)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(3)
                        .truncationMode(.tail)
                        .fixedSize(horizontal: false, vertical: true)
                    if occurrence.isRepeating {
                        Image(systemName: "repeat")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Theme.textTertiary)
                            .accessibilityHidden(true)
                    }
                }
                Text(detailText)
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: true)
                if !spending.isEmpty {
                    spendingLine
                        .transition(.opacity)
                }
            }
            .animation(Motion.settle, value: spending)
            .padding(.leading, 14)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(occurrence.color.color)
                    .frame(width: 4)
            }

            Spacer(minLength: 8)

            if let progress = dayProgressText {
                TagLabel(progress, palette: occurrence.color)
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var spendingLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: "link")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.textTertiary)
            Text(spendingText)
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .contentTransition(.numericText(value: Double(spending.total)))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    // MARK: Text

    /// "지출 4건 · 161,000원"
    private var spendingText: String {
        let count = "지출 " + WonFormat.number(spending.count) + "건"
        return showsSpendingAmount ? count + " · " + WonFormat.full(spending.total) : count
    }

    private var displayTitle: String {
        let trimmed = occurrence.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "제목 없는 일정" : trimmed
    }

    private var location: String {
        occurrence.location.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 시간 + 장소 ("오후 2:00 – 3:00 · 강남역"). 두 줄까지 보이고, 더 길면 끝이 "…"로 줄어든다.
    private var detailText: String {
        location.isEmpty ? timeText : timeText + " · " + location
    }

    private var timeText: String {
        let first = occurrence.firstDay
        let last = occurrence.lastDay
        if occurrence.isAllDay {
            return first == last ? "하루 종일" : DateText.dayRange(from: first, to: last)
        }
        if first == last {
            return DateText.timeRange(start: occurrence.start, end: occurrence.end)
        }
        // 여러 날에 걸친 시간 일정
        if let day {
            if day == first {
                return DateText.time(occurrence.start) + "부터"
            }
            if day == last {
                return DateText.time(occurrence.end) + "까지"
            }
            if first < day && day < last {
                return "하루 종일"
            }
        }
        return DateText.dayRange(from: first, to: last)
    }

    /// 여러 날 일정에서 보고 있는 날이 몇 번째 날인지: "2/3일째"
    private var dayProgressText: String? {
        guard let day, occurrence.spansMultipleDays, occurrence.covers(day) else { return nil }
        let total = occurrence.firstDay.days(to: occurrence.lastDay) + 1
        let index = occurrence.firstDay.days(to: day) + 1
        guard total > 1, index >= 1, index <= total else { return nil }
        return "\(index)/\(total)일째"
    }

    private var accessibilityText: String {
        var parts: [String] = [displayTitle, timeText]
        if !location.isEmpty {
            parts.append(location)
        }
        if let progress = dayProgressText {
            parts.append(progress)
        }
        if occurrence.isRepeating {
            parts.append("반복 일정")
        }
        if !spending.isEmpty {
            parts.append("연결한 " + spendingText)
        }
        return parts.joined(separator: ", ")
    }
}
