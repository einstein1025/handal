import SwiftUI

/// 내역 목록의 날짜 머리글: "오늘", "어제", "12월 24일". 작은 회색 글씨로 그 날의 줄 위에 한 번만 적는다.
/// 날짜 이름은 한 가지만 쓰고 요일은 적지 않는다 (사용자가 준 시안 v4.3, 2026-12-29). VoiceOver 는 요일까지 읽는다.
///
///     DaySummaryHeader(day: day, today: store.today)
struct DaySummaryHeader: View {
    private let day: DayKey
    private let today: DayKey

    init(day: DayKey, today: DayKey) {
        self.day = day
        self.today = today
    }

    var body: some View {
        Text(label)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(DateText.dayTitle(day))
            .accessibilityAddTraits(.isHeader)
    }

    private var label: String {
        switch today.days(to: day) {
        case 0: return "오늘"
        case -1: return "어제"
        default: return DateText.monthDayLong(day)
        }
    }
}
