import SwiftUI
import WidgetKit

/// 잠금 화면 직사각형 위젯: 앱 캘린더에 적은 오늘 일정과 내일 일정 (사용자가 그린 잠금 화면 2026-12-28).
/// 일정이 끝나는 때와 자정마다 저절로 넘어간다 (`WidgetSnapshotBuilder.timeline`).
struct AgendaAccessoryWidget: Widget {
    static let kind = "HandalAgendaAccessoryWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: AgendaAccessoryWidget.kind, provider: WidgetTimelineProvider()) { entry in
            AgendaAccessoryView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("오늘과 내일 일정")
        .description("캘린더에 적은 일정이 잠금 화면에 저절로 나와요")
        .supportedFamilies([.accessoryRectangular])
    }
}

private struct AgendaAccessoryView: View {
    let snapshot: WidgetSnapshot

    private var agenda: AgendaList { snapshot.agenda }

    var body: some View {
        AgendaListView(agenda: agenda, ink: .single, metrics: .lock(rows: agenda.rowCount))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .dynamicTypeSize(...DynamicTypeSize.large)
            // 잠금 화면 위젯은 투명 바탕 (불투명한 면은 비비드 모드에서 글자를 덮는다)
            .containerBackground(for: .widget) {
                Color.clear
            }
            .widgetURL(linkURL)
    }

    /// 오늘 일정이 남아 있으면 오늘, 아니면 다음에 적힌 날
    private var linkURL: URL {
        if agenda.today.rows.isEmpty, let next = agenda.next {
            return HandalDeepLink.day(next.day).url
        }
        return HandalDeepLink.day(agenda.today.day).url
    }
}
