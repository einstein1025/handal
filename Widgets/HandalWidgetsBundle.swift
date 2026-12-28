import SwiftUI
import WidgetKit

/// 한달 위젯 모음. 앱은 데이터가 바뀔 때마다 `WidgetCenter.shared.reloadAllTimelines()`로 모두 새로고침한다.
@main
struct HandalWidgetsBundle: WidgetBundle {
    var body: some Widget {
        BudgetWidget()
        TodayWidget()
        MonthSummaryWidget()
        CalendarWidget()
        WeekWidget()
        AgendaAccessoryWidget()
        DuckWidget()
        QuickEntryWidget()
        if #available(iOS 18.0, *) {
            QuickEntryControl()
        }
    }
}
