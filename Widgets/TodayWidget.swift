import SwiftUI
import WidgetKit

/// 오늘 위젯: 날짜 + 공휴일 + 오늘 남은 일정 (없으면 오늘 쓴 돈).
struct TodayWidget: Widget {
    static let kind = "HandalTodayWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TodayWidget.kind, provider: WidgetTimelineProvider()) { entry in
            TodayWidgetView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("오늘")
        .description("오늘 일정과 오늘 쓴 돈을 한눈에 보여줘요")
        .supportedFamilies([.systemSmall])
    }
}

/// 4  금요일
///    12월 (공휴일이면 공휴일 이름)
/// | 팀 회의
/// | 오후 2:00 – 3:00
/// | 치과
/// | 오후 5:30 – 6:30
/// 일정 1개 더 있어요
private struct TodayWidgetView: View {
    let snapshot: WidgetSnapshot

    @Environment(\.widgetRenderingMode) private var renderingMode

    private var ink: WidgetInk { WidgetInk(renderingMode) }
    /// 끝난 시간 일정은 빼고 보여 준다 (타임라인이 일정 끝 시각마다 바뀐다)
    private var events: [EventOccurrence] { snapshot.remainingTodayOccurrences }
    private var weekday: Int { snapshot.today.weekday() }
    private var isRedDay: Bool { weekday == 1 || !snapshot.todayHolidays.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            details
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .containerBackground(for: .widget) {
            Theme.widgetBackground
        }
        .widgetURL(HandalDeepLink.day(snapshot.today).url)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 7) {
            Text(verbatim: String(snapshot.today.day))
                .font(.system(size: 30, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(ink.primary)
                .lineLimit(1)
                .fixedSize()
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: DateText.weekdayName(weekday))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(ink.tinted(isRedDay ? Theme.dangerText : Theme.accentText))
                    .lineLimit(1)
                    .widgetAccentable()
                subtitle
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(headerAccessibilityText)
    }

    /// "오늘, 12월 4일 금요일, 성탄절"
    private var headerAccessibilityText: String {
        var parts: [String] = ["오늘", DateText.dayTitle(snapshot.today)]
        parts.append(contentsOf: holidayNames)
        return parts.joined(separator: ", ")
    }

    @ViewBuilder
    private var subtitle: some View {
        if snapshot.todayHolidays.isEmpty {
            Text(verbatim: DateText.monthShort(snapshot.month))
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(ink.secondary)
                .lineLimit(1)
        } else {
            // 공휴일이 겹치면 모두 보여 주고, 자리가 모자라면 첫 이름만
            ViewThatFits(in: .horizontal) {
                holidayText(holidayNames.joined(separator: " · "))
                holidayText(holidayNames.first ?? "")
            }
        }
    }

    private var holidayNames: [String] {
        var names: [String] = []
        for holiday in snapshot.todayHolidays where !names.contains(holiday.name) {
            names.append(holiday.name)
        }
        return names
    }

    private func holidayText(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(ink.tinted(Theme.dangerText))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }

    // MARK: Details

    @ViewBuilder
    private var details: some View {
        if events.isEmpty {
            emptyState
        } else {
            // 큰 기기에서는 3개, 작은 기기에서는 들어가는 만큼만
            ViewThatFits(in: .vertical) {
                eventList(limit: 3)
                eventList(limit: 2)
                eventList(limit: 1)
            }
        }
    }

    private func eventList(limit: Int) -> some View {
        let shown = Array(events.prefix(limit))
        let extra = events.count - shown.count
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(shown) { occurrence in
                WidgetEventLine(
                    title: WidgetEventText.title(occurrence),
                    detail: WidgetEventText.todayDetail(occurrence, now: snapshot.date),
                    color: occurrence.color,
                    ink: ink,
                    highlightsDetail: snapshot.isInProgress(occurrence)
                )
            }
            if extra > 0 {
                Text(verbatim: "일정 " + String(extra) + "개 더 있어요")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(ink.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.leading, 9)
            }
        }
    }

    private var emptyMessage: String {
        snapshot.todayOccurrences.isEmpty ? "오늘 일정이 없어요" : "오늘 일정을 다 마쳤어요"
    }

    private var emptyAccessibilityText: String {
        let spent = snapshot.hidesAmounts ? "금액 숨김" : WonFormat.full(snapshot.todayExpense)
        return emptyMessage + ", 오늘 지출 " + spent
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: emptyMessage)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(ink.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 4)
            Text("오늘 지출")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(ink.secondary)
                .lineLimit(1)
            Text(verbatim: snapshot.amount(snapshot.todayExpense))
                .font(.system(size: 20, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(ink.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(emptyAccessibilityText)
    }
}
