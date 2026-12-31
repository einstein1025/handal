import SwiftUI

/// 합계가 있는 구역의 제목 줄: 굵은 제목, 옆의 작은 설명("2건", 범례), 오른쪽 끝의 "총 10,900원".
/// 하루 합계(`DaySummaryHeader`)와 같은 배치라서 어느 화면이든 합계가 같은 자리에 있다 (사용자 요청 2026-12-31, "정보 배치의 통일성").
/// 한 줄에 안 들어가면 설명이 아래로 내려간다.
///
///     SectionTotalHeader("오늘 지출", count: 2, total: 10_900)
///     SectionTotalHeader("누적 지출", total: ledger.expenseTotal) { legend }
struct SectionTotalHeader<Detail: View>: View {
    private let title: String
    private let total: Won?
    private let detail: Detail

    /// 상자 없는 화면의 `CardHeader` 제목과 같은 크기
    @ScaledMetric(relativeTo: .headline) private var titleSize: CGFloat = 17

    /// - Parameter total: 합계. 한 건뿐이라 바로 아래에 같은 금액이 있으면 nil
    init(_ title: String, total: Won?, @ViewBuilder detail: () -> Detail) {
        self.title = title
        self.total = total
        self.detail = detail()
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                titleText
                detail
                Spacer(minLength: 8)
                totalText
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    titleText
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    totalText
                }
                detail
            }
        }
    }

    private var titleText: some View {
        Text(verbatim: title)
            .font(.system(size: titleSize, weight: .bold))
            .foregroundStyle(Theme.textPrimary)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var totalText: some View {
        if let total {
            TotalAmountLabel(total, kind: .expense)
                .fixedSize()
                .layoutPriority(1)
                .transition(.opacity)
        }
    }
}

extension SectionTotalHeader where Detail == SectionCount {
    /// 설명이 건수인 제목 줄. 한 건뿐이면 합계를 빼고, 하나도 없으면 건수도 뺀다
    init(_ title: String, count: Int, total: Won) {
        self.init(title, total: count > 1 ? total : nil) {
            SectionCount(count)
        }
    }
}

/// 제목 옆의 작은 건수: "2건". 0이면 아무것도 보이지 않는다
struct SectionCount: View {
    private let count: Int

    init(_ count: Int) {
        self.count = count
    }

    var body: some View {
        Text(verbatim: count > 0 ? String(count) + "건" : "")
            .font(.footnote)
            .monospacedDigit()
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
    }
}
