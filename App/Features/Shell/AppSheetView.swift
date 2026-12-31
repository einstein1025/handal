import SwiftUI

/// `AppSheet` → 실제 화면으로 바꾸는 유일한 곳.
/// RootView 의 전역 시트와, 시트 안에서 다른 시트를 띄우는 화면(하루 상세, 검색 등)이 함께 쓴다.
///
///     .sheet(item: $nestedSheet) { AppSheetView(sheet: $0) }
///
/// 각 화면은 스스로 NavigationStack·툴바·detent 를 갖고 있으므로 여기서는 감싸지 않는다.
/// 다만 잠금 화면·앱 전환기 가림막은 시트 위에도 덮여야 하므로 그것만 얹는다
/// (RootView 의 잠금 화면은 시트 뒤에 가려지기 때문).
struct AppSheetView: View {
    private let sheet: AppSheet

    init(sheet: AppSheet) {
        self.sheet = sheet
    }

    var body: some View {
        destination
            .shellSecurityCurtain()
    }

    @ViewBuilder
    private var destination: some View {
        switch sheet {
        case .transaction(let mode):
            TransactionEditorView(mode: mode)
        case .quickEntry(let date):
            QuickEntryView(date: date)
        case .event(let mode):
            EventEditorView(mode: mode)
        case .recurring(let mode):
            RecurringRuleEditorView(mode: mode)
        case .day(let day):
            DayDetailSheet(day: day)
        case .paymentMethod(let id, let month):
            PaymentMethodDetailView(methodID: id, month: month)
        case .subscriptions(let month, let showsAll):
            SubscriptionCalendarView(month: month, showsAll: showsAll)
        case .eventDetail(let id, let start):
            EventDetailView(eventID: id, start: start)
        case .linkExpenses(let eventID, let start):
            EventExpensePickerView(eventID: eventID, start: start)
        case .linkEvent(let transactionID):
            ExpenseEventPickerView(transactionID: transactionID)
        case .search:
            SearchView()
        }
    }
}
