import SwiftUI
import WidgetKit

/// 잠금 화면 직사각형 위젯: 다음 일정(제목 + 때)과 그다음 일정 한 줄.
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
///   오후 8:00 스터디
private struct AgendaAccessoryView: View {
    let snapshot: WidgetSnapshot

    @Environment(\.widgetRenderingMode) private var renderingMode

    private var ink: WidgetInk { WidgetInk(renderingMode) }

    /// 일정 막대(3) + 사이(6). 그다음 일정 줄도 이만큼 들여서 글자 시작을 맞춘다.
    private static let textInset: CGFloat = 9

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let next = snapshot.nextOccurrence {
                eventLines(next)
                if let following = snapshot.followingOccurrence {
                    followingLine(following)
                        .padding(.leading, AgendaAccessoryView.textInset)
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

    private func eventLines(_ next: EventOccurrence) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: WidgetEventText.title(next))
                .font(.system(size: 17, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.tail)
            Text(verbatim: whenText(next))
                .font(.system(size: 14, weight: .medium))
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
    private func whenText(_ next: EventOccurrence) -> String {
        let isOnlyToday = EventExpander.firstDay(of: next) == snapshot.today
            && EventExpander.lastDay(of: next) == snapshot.today
        if next.isAllDay && isOnlyToday {
            return "오늘 하루 종일"
        }
        return WidgetEventText.upcomingDetail(next, now: snapshot.date, today: snapshot.today)
    }

    private var emptyLine: some View {
        Text("다가오는 일정이 없어요")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(ink.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }

    /// "오후 8:00 스터디". 길면 제목 끝이 줄어든다. 사진 배경 위에서도 읽히게 보통의 보조 글자보다 진하게 쓴다.
    private func followingLine(_ following: EventOccurrence) -> some View {
        let when = WidgetEventText.shortWhen(following, now: snapshot.date, today: snapshot.today)
        return Text(verbatim: when + " " + WidgetEventText.title(following))
            .font(.system(size: 13, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(ink.primary.opacity(0.85))
            .lineLimit(1)
            .truncationMode(.tail)
    }
}
