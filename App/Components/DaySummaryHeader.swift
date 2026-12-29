import SwiftUI

/// 내역 목록의 날짜 머리글: 왼쪽에 굵은 날짜와 작은 회색 설명, 오른쪽에 그 날의 합계 (사용자가 만든 그림, 2026-12-29).
/// 합계가 없는 날(한 건뿐인 날)은 날짜만 적는다. 한 줄에 안 들어가면(큰 글자, 긴 금액) 합계가 아래로 내려간다.
/// VoiceOver 는 날짜와 합계를 한 번에 읽는다.
///
///     DaySummaryHeader(day: day, today: store.today, total: LedgerDayTotal(of: entries))
struct DaySummaryHeader: View {
    private let title: DaySummaryTitle
    private let total: LedgerDayTotal?

    init(day: DayKey, today: DayKey, total: LedgerDayTotal? = nil) {
        self.title = DaySummaryTitle(day: day, today: today)
        self.total = total
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                titleLine
                    .fixedSize()
                Spacer(minLength: 0)
                if let total {
                    DayTotalLabel(total)
                        .fixedSize()
                        .transition(.opacity)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                titleLine
                    .shrinksOnlyIfNeeded(0.6)
                if let total {
                    DayTotalLabel(total, minimumScale: 0.5)
                        .transition(.opacity)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenText)
        .accessibilityAddTraits(.isHeader)
    }

    private var titleLine: some View {
        ListGroupTitle(title.name, detail: title.detail)
    }

    private var spokenText: String {
        guard let total else { return title.spokenText }
        return title.spokenText + ", " + total.spokenText
    }
}

// MARK: - Day total

/// "합계 13,900원". 수입만 있는 날은 "합계 +530,000원"이고 금액이 수입 색이다
struct DayTotalLabel: View {
    private let total: LedgerDayTotal
    private let size: CGFloat
    private let isPending: Bool
    private let minimumScale: CGFloat
    private let keepsSize: Bool

    /// - Parameters:
    ///   - isPending: 앞으로 오갈 돈이면 옅은 색
    ///   - minimumScale: 자리가 모자랄 때 줄어드는 비율 (1이면 줄이지 않는다)
    ///   - keepsSize: 보통 글자 크기에서는 제 크기를 지킨다 (`AmountText`)
    init(
        _ total: LedgerDayTotal,
        size: CGFloat = 14,
        isPending: Bool = false,
        minimumScale: CGFloat = 1,
        keepsSize: Bool = false
    ) {
        self.total = total
        self.size = size
        self.isPending = isPending
        self.minimumScale = minimumScale
        self.keepsSize = keepsSize
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text("합계")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .fixedSize()
            AmountText(
                total.amount,
                kind: total.kind,
                showsSign: total.kind == .income,
                size: size,
                weight: .bold,
                isPending: isPending,
                minimumScale: minimumScale,
                keepsSize: keepsSize
            )
        }
    }
}

// MARK: - Group title

/// 목록 묶음의 이름: 굵은 이름 + 작은 회색 설명 ("오늘 12월 28일", "예정 3건").
/// 자리가 모자랄 수 있는 곳에서는 `.shrinksOnlyIfNeeded` 를 함께 붙인다.
struct ListGroupTitle: View {
    private let name: String
    private let detail: String

    init(_ name: String, detail: String) {
        self.name = name
        self.detail = detail
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(name)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
            Text(detail)
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
        }
        .lineLimit(1)
    }
}

// MARK: - Title text

/// 날짜 머리글의 글자. 오늘과 어제는 뒤에 날짜를, 다른 날은 날짜 뒤에 요일을 붙인다.
struct DaySummaryTitle: Equatable {
    /// 굵게 적는 이름: "오늘", "어제", "12월 24일"
    let name: String
    /// 뒤에 붙는 작은 회색 글자: "12월 28일", "목요일"
    let detail: String
    /// VoiceOver 가 읽는 말. 오늘과 어제도 요일까지 읽는다: "오늘, 12월 28일 월요일"
    let spokenText: String

    init(day: DayKey, today: DayKey) {
        let date = DateText.monthDayLong(day)
        let fullDate = DateText.dayTitle(day)
        switch today.days(to: day) {
        case 0:
            name = "오늘"
            detail = date
            spokenText = "오늘, " + fullDate
        case -1:
            name = "어제"
            detail = date
            spokenText = "어제, " + fullDate
        default:
            name = date
            detail = DateText.weekdayName(day.weekday())
            spokenText = fullDate
        }
    }
}
