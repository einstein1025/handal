import SwiftUI
import WidgetKit

/// 이번 주 위젯 (중간 크기): 오늘이 든 한 주만, 날짜 아래에 일정 이름을 넉넉하게 적는다 (사용자 요청 2026-12-26).
struct WeekWidget: Widget {
    static let kind = "HandalWeekWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WeekWidget.kind, provider: WidgetTimelineProvider()) { entry in
            WeekWidgetView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("이번 주")
        .description("이번 주 일정을 이름까지 보여 줘요")
        .supportedFamilies([.systemMedium])
    }
}

/// 12월                                + 일정
/// 일   월   화   수   목   금   토
/// 20   21   22   23   24   25  (26)
/// (일정 띠)
private struct WeekWidgetView: View {
    let snapshot: WidgetSnapshot

    @Environment(\.widgetRenderingMode) private var renderingMode

    private var ink: WidgetInk { WidgetInk(renderingMode) }

    private static let metrics = CalGridMetrics(
        numberFontSize: 13,
        badgeHeight: 17,
        laneHeight: 13,
        laneSpacing: 1.5,
        chipFontSize: 10,
        holidayFontSize: 10,
        amountFontSize: 10,
        amountLineHeight: 12,
        topPadding: 0,
        bottomPadding: 0,
        badgeSpacing: 3,
        chipInset: 1,
        chipEdgeInset: 1,
        chipTextLeading: 3,
        chipTextTrailing: 1
    )

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.bottom, 5)
            WidgetWeekdayRow(
                weekdayOrder: CalendarMath.weekdayOrder(weekStartsOnMonday: snapshot.weekStartsOnMonday),
                ink: ink
            )
            .padding(.bottom, 1)
            GeometryReader { proxy in
                if let week = snapshot.weekLayouts([snapshot.weekDays.map(Optional.some)]).first {
                    WidgetWeekRow(
                        week: week,
                        metrics: WeekWidgetView.metrics,
                        size: proxy.size,
                        today: snapshot.today,
                        ink: ink
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .containerBackground(for: .widget) {
            Theme.widgetBackground
        }
        .widgetURL(HandalDeepLink.calendar.url)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(verbatim: DateText.monthShort(snapshot.month))
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(ink.primary)
                .widgetAccentable()
                .accessibilityLabel(DateText.monthShort(snapshot.month) + " 이번 주")
            Spacer(minLength: 8)
            Link(destination: HandalDeepLink.addEvent.url) {
                HStack(spacing: 3) {
                    Image(systemName: "plus")
                        .font(.system(size: 9, weight: .bold))
                    Text("일정")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(ink.accent)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(ink.softFill, in: Capsule())
                // 보이는 알약보다 사방으로 넓게 눌린다
                .padding(10)
                .contentShape(Rectangle())
            }
            .padding(-10)
            .accessibilityLabel("일정 추가")
        }
    }
}
