import SwiftUI

/// 숫자 하나를 크게 보여 주는 작은 타일 (인사이트 2×2: 무지출 데이, 가장 많이 쓴 날, 하루 평균…).
/// 카드 안에서 한 단계 올라온 회색 면 위에 놓인다.
///
/// - 제목: 한 줄. 375pt 화면의 2열 타일(내용 폭 ≈ 118pt)에서 "가장 많이 쓴 카테고리"처럼 길면
///   아이콘을 먼저 빼고, 그래도 길면 글자를 조금 줄인다 (잘리지 않는다).
/// - 값: 한 줄, 숫자 폭 고정, 좁으면 줄어든다 ("1,234,567원"도 들어간다).
/// - 설명: 최대 2줄.
///
/// 같은 줄의 타일 높이를 맞추려면 `LazyVGrid` 대신 `Grid`를 쓴다 (타일이 줄 높이만큼 늘어난다).
///
///     Grid(horizontalSpacing: 10, verticalSpacing: 10) {
///         GridRow {
///             KeyFigureTile(title: "무지출 데이", value: "7일", caption: "지난달보다 2일 많아요",
///                           symbol: "leaf.fill", tint: Theme.success)
///             KeyFigureTile(title: "하루 평균", value: "21,400원", symbol: "chart.bar.fill")
///         }
///     }
struct KeyFigureTile: View {
    private let title: String
    private let value: String
    private let caption: String?
    private let symbol: String?
    private let tint: Color
    private let valueColor: Color

    /// - Parameters:
    ///   - title: 위쪽 작은 제목
    ///   - value: 큰 값 ("7일", "21,400원", "식비")
    ///   - caption: 아래 설명 (선택, 최대 2줄)
    ///   - symbol: 제목 앞 작은 아이콘 (선택)
    ///   - tint: 아이콘 색
    ///   - valueColor: 값 글자색 (기본: 기본 글자색)
    init(
        title: String,
        value: String,
        caption: String? = nil,
        symbol: String? = nil,
        tint: Color = Theme.accent,
        valueColor: Color = Theme.textPrimary
    ) {
        self.title = title
        self.value = value
        self.caption = caption
        self.symbol = symbol
        self.tint = tint
        self.valueColor = valueColor
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            titleRow
            Text(value)
                .font(.title3.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let caption, !caption.isEmpty {
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// 아이콘 + 제목이 한 줄에 들어가면 그대로, 아니면 제목만 (필요하면 조금 줄여서)
    @ViewBuilder
    private var titleRow: some View {
        if let symbol {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5) {
                    Image(systemName: symbol)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(tint)
                    titleText
                        .fixedSize()
                }
                titleText
                    .minimumScaleFactor(0.7)
            }
        } else {
            titleText
                .minimumScaleFactor(0.7)
        }
    }

    private var titleText: some View {
        Text(title)
            .font(.footnote.weight(.medium))
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
    }

    private var accessibilityText: String {
        var parts = [title, value]
        if let caption, !caption.isEmpty {
            parts.append(caption)
        }
        return parts.joined(separator: ", ")
    }
}
