import SwiftUI

/// 내역 목록의 날짜 머리글: 왼쪽에 굵은 날짜와 작은 회색 설명("목요일 · 지출 2건"), 오른쪽에 그 날의 합계
/// (사용자가 만든 그림, 2026-12-31). 합계가 없는 날(한 건뿐인 날)은 날짜만 적는다. 한 줄에 안 들어가면(큰 글자, 긴 금액) 합계가 아래로 내려간다.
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
                    DayTotalLabel(total, alignment: .leading, minimumScale: 0.5)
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
        ListGroupTitle(title.name, detail: [title.detail, total?.countText].compactMap { $0 }.joined(separator: " · "))
    }

    private var spokenText: String {
        guard let total else { return title.spokenText }
        return title.spokenText + ", " + total.spokenText
    }
}

// MARK: - Day total

/// "총 126,000원". 아래의 한 건씩과 헷갈리지 않게 굵게 적고 빼기 표시를 붙이지 않는다 (사용자가 만든 그림, 2026-12-31).
/// 수입만 있는 날은 금액이 수입 색이다. 지출과 수입이 다 있으면 "총" 대신 이름을 붙여 두 줄로 적는다.
struct DayTotalLabel: View {
    private let total: LedgerDayTotal
    private let isPending: Bool
    private let alignment: HorizontalAlignment
    private let minimumScale: CGFloat

    /// - Parameters:
    ///   - isPending: 앞으로 오갈 돈이면 옅은 색
    ///   - alignment: 두 줄일 때 맞추는 쪽
    ///   - minimumScale: 자리가 모자랄 때 줄어드는 비율 (1이면 줄이지 않는다)
    init(
        _ total: LedgerDayTotal,
        isPending: Bool = false,
        alignment: HorizontalAlignment = .trailing,
        minimumScale: CGFloat = 1
    ) {
        self.total = total
        self.isPending = isPending
        self.alignment = alignment
        self.minimumScale = minimumScale
    }

    var body: some View {
        let isMixed = total.parts.count > 1
        VStack(alignment: alignment, spacing: 1) {
            ForEach(total.parts) { part in
                TotalAmountLabel(
                    part.amount,
                    kind: part.kind,
                    label: isMixed ? part.kind.displayName : "총",
                    size: isMixed ? Theme.rowAmountSize : Theme.sectionAmountSize,
                    isPending: isPending,
                    minimumScale: minimumScale
                )
            }
        }
    }
}

/// 여러 건을 더한 금액: 작은 "총" + 굵은 금액, 부호 없이. 하루 합계, 오늘 지출, 이번 달 구독이 함께 쓴다.
/// 한 건씩의 금액은 얇은 글씨에 부호를 붙인다 (`RecordAmountLabel`).
///
///     TotalAmountLabel(38_390, kind: .expense)
struct TotalAmountLabel: View {
    private let amount: Won
    private let kind: TransactionKind
    private let label: String
    private let size: CGFloat
    private let isPending: Bool
    private let minimumScale: CGFloat

    @ScaledMetric(relativeTo: .body) private var labelSize: CGFloat = 14

    init(
        _ amount: Won,
        kind: TransactionKind,
        label: String = "총",
        size: CGFloat = Theme.sectionAmountSize,
        isPending: Bool = false,
        minimumScale: CGFloat = 1
    ) {
        self.amount = amount
        self.kind = kind
        self.label = label
        self.size = size
        self.isPending = isPending
        self.minimumScale = minimumScale
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(label)
                .font(.system(size: labelSize, weight: .semibold))
                .foregroundStyle(isPending ? Theme.textSecondary : Theme.textPrimary)
                .lineLimit(1)
                .fixedSize()
            AmountText(
                amount,
                kind: kind,
                size: size,
                weight: .bold,
                isPending: isPending,
                minimumScale: minimumScale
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
