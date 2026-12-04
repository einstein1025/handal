import SwiftUI

/// 날짜별로 묶인 목록의 머리글: "4일 금요일" + (오늘이면) "오늘" 태그 + 오른쪽 요약("-21,000원").
/// 요약은 한 줄이며 좁으면 줄어든다.
///
///     DaySummaryHeader(day: day, today: store.today,
///                      summary: WonFormat.signed(net, kind: net < 0 ? .expense : .income))
struct DaySummaryHeader: View {
    private let day: DayKey
    private let today: DayKey?
    private let showsMonth: Bool
    private let summary: String?
    private let summaryColor: Color

    /// - Parameters:
    ///   - day: 날짜
    ///   - today: 오늘 (같으면 "오늘" 태그)
    ///   - showsMonth: true 면 "12월 4일 금요일" (여러 달이 섞인 목록)
    ///   - summary: 오른쪽 요약 글자
    ///   - summaryColor: 요약 글자색
    init(day: DayKey, today: DayKey? = nil, showsMonth: Bool = false, summary: String? = nil, summaryColor: Color = Theme.textSecondary) {
        self.day = day
        self.today = today
        self.showsMonth = showsMonth
        self.summary = summary
        self.summaryColor = summaryColor
    }

    var body: some View {
        HStack(spacing: 6) {
            Text(showsMonth ? DateText.dayTitle(day) : DateText.dayWithWeekday(day))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            if let today, today == day {
                TagLabel("오늘", palette: .blue)
            }
            Spacer(minLength: 8)
            if let summary, !summary.isEmpty {
                Text(summary)
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(summaryColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .layoutPriority(1)
            }
        }
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
