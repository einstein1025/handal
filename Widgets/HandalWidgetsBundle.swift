import SwiftUI
import WidgetKit

/// 한달 위젯 모음. 앱은 데이터가 바뀔 때마다 `WidgetCenter.shared.reloadAllTimelines()`로 모두 새로고침한다.
@main
struct HandalWidgetsBundle: WidgetBundle {
    var body: some Widget {
        // 고르는 화면에 이 순서로 나온다. 잠금 화면에 나란히 놓는 셋을 먼저 둔다
        LabRecordWidget()
        AgendaAccessoryWidget()
        DuckWidget()
        QuickEntryWidget()
        BudgetWidget()
        TodayWidget()
        MonthSummaryWidget()
        CalendarWidget()
        WeekWidget()
        if #available(iOS 18.0, *) {
            QuickEntryControl()
        }
    }
}
