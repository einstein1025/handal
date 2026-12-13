import SwiftUI
import WidgetKit

/// 잠금 화면 직사각형 위젯: 다음 일정(때 + 제목)과 남은 예산.
struct AgendaAccessoryWidget: Widget {
    static let kind = "HandalAgendaAccessoryWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: AgendaAccessoryWidget.kind, provider: WidgetTimelineProvider()) { entry in
            AgendaAccessoryView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("다음 일정과 예산")
        .description("다음 일정과 남은 예산을 잠금 화면에서 바로 봐요")
        .supportedFamilies([.accessoryRectangular])
    }
}

/// [달력] 오늘 오후 2:00
/// 팀 회의
/// [원] 남은 예산 347,700원
private struct AgendaAccessoryView: View {
    let snapshot: WidgetSnapshot

    @Environment(\.widgetRenderingMode) private var renderingMode

    private var ink: WidgetInk { WidgetInk(renderingMode) }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let next = snapshot.nextOccurrence {
                eventLines(next)
            } else {
                emptyLines
            }
            budgetLine
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.large)
        // 잠금 화면 위젯은 투명 바탕 (불투명한 면은 비비드 모드에서 글자를 덮는다)
        .containerBackground(for: .widget) {
            Color.clear
        }
        .widgetURL(linkURL)
    }

    private var linkURL: URL {
        guard let next = snapshot.nextOccurrence else { return HandalDeepLink.calendar.url }
        return HandalDeepLink.day(max(EventExpander.firstDay(of: next), snapshot.today)).url
    }

    private func eventLines(_ next: EventOccurrence) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Image(systemName: snapshot.isInProgress(next) ? "clock.fill" : "calendar")
                    .font(.system(size: 11, weight: .semibold))
                Text(verbatim: WidgetEventText.upcomingDetail(next, now: snapshot.date, today: snapshot.today))
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(ink.primary)
            .widgetAccentable()
            Text(verbatim: WidgetEventText.title(next))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ink.primary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .accessibilityElement(children: .combine)
    }

    private var emptyLines: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Image(systemName: "calendar")
                    .font(.system(size: 11, weight: .semibold))
                Text("다가오는 일정")
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(ink.primary)
            .widgetAccentable()
            Text("한 달 안에 일정이 없어요")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(ink.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .accessibilityElement(children: .combine)
    }

    private var budgetLine: some View {
        HStack(spacing: 4) {
            Image(systemName: "wonsign.circle")
                .font(.system(size: 11, weight: .semibold))
            Text(verbatim: WidgetBudgetCopy.longLine(snapshot))
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(ink.secondary)
        .accessibilityElement(children: .combine)
    }
}
