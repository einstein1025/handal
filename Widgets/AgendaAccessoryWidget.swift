import SwiftUI
import WidgetKit

/// 잠금 화면 직사각형 위젯: 다음 일정과 그다음 일정.
/// 아이폰 기본 캘린더 위젯처럼 일정마다 막대 하나 + 제목 + 때로, 두 일정을 똑같은 모양으로 적는다.
/// 남은 예산은 원형·한 줄 위젯이 보여 주므로 여기에는 쓰지 않는다 (나란히 두면 같은 금액이 두 번 보인다).
struct AgendaAccessoryWidget: Widget {
    static let kind = "HandalAgendaAccessoryWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: AgendaAccessoryWidget.kind, provider: WidgetTimelineProvider()) { entry in
            AgendaAccessoryView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("다음 일정")
        .description("다음 일정과 그다음 일정을 잠금 화면에서 바로 봐요")
        .supportedFamilies([.accessoryRectangular])
    }
}

/// | 팀 회의
/// | 오늘 오후 2:00
///
/// | 스터디
/// | 오늘 오후 8:00
private struct AgendaAccessoryView: View {
    let snapshot: WidgetSnapshot

    @Environment(\.widgetRenderingMode) private var renderingMode

    private var ink: WidgetInk { WidgetInk(renderingMode) }

    /// 일정 막대(3) + 사이(6)
    private static let textInset: CGFloat = 9

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let next = snapshot.nextOccurrence {
                if let following = snapshot.followingOccurrence {
                    eventBlock(next, titleSize: 14, timeSize: 12)
                    eventBlock(following, titleSize: 14, timeSize: 12)
                } else {
                    eventBlock(next, titleSize: 17, timeSize: 14)
                }
            } else {
                emptyLine
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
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

    /// 일정 하나: 막대 + 제목 + 때. 두 개일 때는 가장 낮은 위젯(높이 68)에도 네 줄이 들어가는 크기로 쓴다.
    private func eventBlock(_ occurrence: EventOccurrence, titleSize: CGFloat, timeSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: WidgetEventText.title(occurrence))
                .font(.system(size: titleSize, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.tail)
            Text(verbatim: whenText(occurrence))
                .font(.system(size: timeSize, weight: .medium))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .foregroundStyle(ink.primary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, AgendaAccessoryView.textInset)
        .overlay(alignment: .leading) {
            Capsule()
                .fill(ink.primary)
                .frame(width: 3)
                .widgetAccentable()
        }
        .accessibilityElement(children: .combine)
    }

    /// "오늘 오후 2:00", "지금 · 오후 3:00까지", "내일". 오늘 하루짜리 종일 일정은 "오늘" 대신 "오늘 하루 종일"
    private func whenText(_ occurrence: EventOccurrence) -> String {
        let isOnlyToday = EventExpander.firstDay(of: occurrence) == snapshot.today
            && EventExpander.lastDay(of: occurrence) == snapshot.today
        if occurrence.isAllDay && isOnlyToday {
            return "오늘 하루 종일"
        }
        return WidgetEventText.upcomingDetail(occurrence, now: snapshot.date, today: snapshot.today)
    }

    private var emptyLine: some View {
        Text("다가오는 일정이 없어요")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(ink.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }
}
