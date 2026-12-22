import SwiftUI
import WidgetKit

// MARK: - Ink (rendering mode)

/// 위젯 렌더링 모드에 맞춘 색 묶음.
/// - 전체 색(`.fullColor`): Theme 색을 그대로 쓴다.
/// - 강조(`.accented`, iOS 18 틴트 홈 화면)·비비드(`.vibrant`, 잠금 화면·StandBy 야간):
///   색이 한 가지로 바뀌므로 위계는 불투명도로만 나타내고, 중요한 면·글자에는 `.widgetAccentable()`을 붙인다.
struct WidgetInk {
    let isFullColor: Bool

    init(_ mode: WidgetRenderingMode) {
        isFullColor = (mode == .fullColor)
    }

    var primary: Color { isFullColor ? Theme.textPrimary : Color.primary }
    var secondary: Color { isFullColor ? Theme.textSecondary : Color.primary.opacity(0.68) }
    var tertiary: Color { isFullColor ? Theme.textTertiary : Color.primary.opacity(0.45) }
    var track: Color { isFullColor ? Theme.track : Color.primary.opacity(0.2) }
    var hairline: Color { isFullColor ? Theme.separator : Color.primary.opacity(0.18) }
    var accent: Color { isFullColor ? Theme.accent : Color.primary }
    var softFill: Color { isFullColor ? Theme.accentSoft : Color.primary.opacity(0.14) }
    /// 눌러도 되는 것처럼 보이지 않는 회색 바탕 (달 표시 등)
    var neutralFill: Color { isFullColor ? Theme.elevated : Color.primary.opacity(0.14) }

    /// 전체 색 모드에서만 그 색, 나머지 모드에서는 기본 글자색
    func tinted(_ base: Color) -> Color {
        isFullColor ? base : Color.primary
    }
}

// MARK: - Event line

/// 일정 한 줄: 왼쪽 색 막대 + 제목 + 시간. 제목은 끝을 줄이고, 시간은 살짝 작아질 수 있다.
struct WidgetEventLine: View {
    let title: String
    let detail: String
    let color: PaletteColor
    let ink: WidgetInk
    var highlightsDetail: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(ink.primary)
                .lineLimit(1)
                .truncationMode(.tail)
            Text(verbatim: detail)
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(highlightsDetail ? ink.accent : ink.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        // 누를 수 있는 줄(Link) 안에서는 글자가 가운데로 맞춰져서, 끝이 "…"로 줄어든 긴 제목이 오른쪽으로 밀린다
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 9)
        .overlay(alignment: .leading) {
            Capsule()
                .fill(ink.tinted(color.color))
                .frame(width: 3)
                .widgetAccentable()
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Month tag

/// 작은 달 표시 캡슐 ("12월"). 버튼이 아니므로 파란색을 쓰지 않는다.
struct WidgetMonthTag: View {
    let text: String
    let ink: WidgetInk

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(ink.secondary)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(ink.neutralFill, in: Capsule())
            .widgetAccentable()
    }
}

// MARK: - Event text

/// 위젯의 일정 문구
enum WidgetEventText {
    /// 제목 (비어 있으면 앱의 일정 목록과 같은 "제목 없는 일정")
    static func title(_ occurrence: EventOccurrence) -> String {
        let trimmed = occurrence.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "제목 없는 일정" : trimmed
    }

    /// 오늘 일정 줄의 시간: "오후 2:00 – 3:00", "하루 종일", "12.10 – 12.12",
    /// 밤에 시작해 다음 날 끝나면 "오후 10:00 – 내일 오전 2:00", 자정에 끝나면 "오후 10:00 – 자정",
    /// 진행 중이면 "오후 3:00까지"
    static func todayDetail(_ occurrence: EventOccurrence, now: Date, calendar: Calendar = .app) -> String {
        let first = EventExpander.firstDay(of: occurrence, calendar: calendar)
        let last = EventExpander.lastDay(of: occurrence, calendar: calendar)
        let today = DayKey(date: now, calendar: calendar)
        if isInProgress(occurrence, now: now) {
            if last == today {
                return endText(occurrence.end, calendar: calendar)
            }
            return DateText.monthDay(last) + "까지"
        }
        if first != last {
            let endsTomorrow = first == today && last == today.adding(days: 1, calendar: calendar)
            if !occurrence.isAllDay && endsTomorrow {
                return DateText.time(occurrence.start) + " – 내일 " + DateText.time(occurrence.end)
            }
            return DateText.dayRange(from: first, to: last)
        }
        if occurrence.isAllDay {
            return "하루 종일"
        }
        if occurrence.end > occurrence.start && isMidnight(occurrence.end, calendar: calendar) {
            return DateText.time(occurrence.start) + " – 자정"
        }
        return DateText.timeRange(start: occurrence.start, end: occurrence.end, calendar: calendar)
    }

    /// 다가오는 일정의 때: "오늘 오후 2:00", "내일", "12.8 (화) 오후 2:00", 진행 중이면 "지금 · 오후 3:00까지",
    /// 전에 시작해 오늘도 이어지는 하루 종일 일정이면 "오늘 · 12.20까지" / "오늘까지"
    static func upcomingDetail(_ occurrence: EventOccurrence, now: Date, today: DayKey, calendar: Calendar = .app) -> String {
        if isInProgress(occurrence, now: now) {
            return "지금 · " + todayDetail(occurrence, now: now, calendar: calendar)
        }
        if occurrence.isAllDay && EventExpander.firstDay(of: occurrence, calendar: calendar) < today {
            let last = EventExpander.lastDay(of: occurrence, calendar: calendar)
            return last > today ? "오늘 · " + DateText.monthDay(last) + "까지" : "오늘까지"
        }
        return DateText.relativeStart(occurrence.start, isAllDay: occurrence.isAllDay, today: today, calendar: calendar)
    }

    /// 제목 앞에 붙이는 아주 짧은 때: "오후 8:00", "하루 종일", "지금", "내일 오전 10:00", "12.30 (수)".
    /// 오늘 일정은 "오늘"을, 모레부터는 시각을 뺀다 (좁은 줄에서 제목이 보이게).
    static func shortWhen(_ occurrence: EventOccurrence, now: Date, today: DayKey, calendar: Calendar = .app) -> String {
        if isInProgress(occurrence, now: now) {
            return "지금"
        }
        let first = EventExpander.firstDay(of: occurrence, calendar: calendar)
        if first <= today {
            return occurrence.isAllDay ? "하루 종일" : DateText.time(occurrence.start)
        }
        let isTomorrow = first == today.adding(days: 1, calendar: calendar)
        return DateText.relativeStart(occurrence.start, isAllDay: occurrence.isAllDay || !isTomorrow, today: today, calendar: calendar)
    }

    static func isInProgress(_ occurrence: EventOccurrence, now: Date) -> Bool {
        !occurrence.isAllDay && occurrence.start <= now && now < occurrence.end
    }

    /// "오후 3:00까지", 자정에 끝나면 "자정까지"
    private static func endText(_ end: Date, calendar: Calendar) -> String {
        if isMidnight(end, calendar: calendar) {
            return "자정까지"
        }
        return DateText.time(end) + "까지"
    }

    /// 정확히 0시 0분인지
    private static func isMidnight(_ date: Date, calendar: Calendar) -> Bool {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return parts.hour == 0 && parts.minute == 0
    }
}

// MARK: - Budget text

/// 위젯의 예산 문구와 색
enum WidgetBudgetCopy {
    /// 링·막대 색: 기본 강조색 → 85% 이상 주황 → 넘으면 빨강
    static func tint(for status: BudgetStatus) -> Color {
        if status.hasBudget && status.spent > status.budget {
            return Theme.danger
        }
        if status.hasBudget && status.progress >= 0.85 {
            return Theme.warning
        }
        return Theme.accent
    }

    /// 남은 예산의 비율 (0...1, 넘었으면 0)
    static func remainingRatio(_ status: BudgetStatus) -> Double {
        guard status.budget > 0 else { return 0 }
        return min(max(Double(status.remaining) / Double(status.budget), 0), 1)
    }

    /// 긴 한 줄: "남은 예산 347,700원" / "예산 58,000원 초과" / "12월 지출 652,300원".
    /// 숨김: "남은 예산 35%" / "예산을 넘었어요" (잠금 화면 원형도 남은 비율이라 같은 숫자가 나온다)
    static func longLine(_ snapshot: WidgetSnapshot) -> String {
        let status = snapshot.budget
        guard status.hasBudget else {
            return DateText.monthShort(snapshot.month) + " 지출 " + snapshot.amount(status.spent)
        }
        if snapshot.hidesAmounts {
            return snapshot.isOverBudget ? "예산을 넘었어요" : "남은 예산 " + WonFormat.percent(remainingRatio(status))
        }
        if snapshot.isOverBudget {
            return "예산 " + WonFormat.full(status.overAmount) + " 초과"
        }
        return "남은 예산 " + WonFormat.full(status.remaining)
    }

    /// 짧은 한 줄: "남은 예산 34.8만" / "예산 초과" / "지출 65.2만" / 숨김: "남음 35%"
    static func shortLine(_ snapshot: WidgetSnapshot) -> String {
        let status = snapshot.budget
        guard status.hasBudget else {
            return "지출 " + snapshot.compactAmount(status.spent)
        }
        if snapshot.isOverBudget {
            return "예산 초과"
        }
        if snapshot.hidesAmounts {
            return "남음 " + WonFormat.percent(remainingRatio(status))
        }
        return "남은 예산 " + WonFormat.compact(status.remaining)
    }
}
