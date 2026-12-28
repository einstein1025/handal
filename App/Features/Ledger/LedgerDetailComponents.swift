import SwiftUI
import Charts

// MARK: - Month bar

/// 상세 화면 위쪽의 ‹ 2026년 12월 › (왼쪽 맞춤) + 이번 달이 아니면 "이번 달" 캡슐.
struct LedgerDetailMonthBar: View {
    @Binding private var month: MonthKey
    private let currentMonth: MonthKey
    private let onTitleTap: () -> Void

    init(month: Binding<MonthKey>, currentMonth: MonthKey, onTitleTap: @escaping () -> Void) {
        self._month = month
        self.currentMonth = currentMonth
        self.onTitleTap = onTitleTap
    }

    private var bounds: ClosedRange<MonthKey> {
        currentMonth.adding(months: -120)...currentMonth.adding(months: 120)
    }

    var body: some View {
        HStack(spacing: 4) {
            MonthSwitcher(month: $month, bounds: bounds, onTitleTap: onTitleTap)
                // 화살표의 누르는 자리(44pt)만큼 당겨서, 보이는 화살표가 아래 제목들과 줄이 맞는다
                .padding(.leading, -16)
            Spacer(minLength: 0)
            if month != currentMonth {
                JumpToTodayButton("이번 달") {
                    withAnimation(Motion.settle) {
                        month = currentMonth
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(Motion.settle, value: month == currentMonth)
    }
}

// MARK: - Entries card

/// 상세 화면의 "내역" 카드 (날짜별 묶음, 비었으면 안내).
/// 달을 바꿀 때 줄이 하나하나 오르내리지 않고 통째로 바뀌도록 `.id(month)` 를 붙여 쓴다.
struct LedgerDetailEntriesCard: View {
    private let entries: [LedgerEntry]
    private let showsCategoryName: Bool
    private let showsPaymentName: Bool
    private let emptyMessage: String
    private let onPresent: ((AppSheet) -> Void)?

    /// - Parameters:
    ///   - showsPaymentName: 설명에 결제수단 이름을 넣을지 (카드 창에서는 뻔해서 뺀다)
    ///   - onPresent: 시트 안에서 쓸 때 편집 창을 띄우는 방법 (nil 이면 탭 위에 띄운다)
    init(
        entries: [LedgerEntry],
        showsCategoryName: Bool,
        showsPaymentName: Bool = true,
        emptyMessage: String,
        onPresent: ((AppSheet) -> Void)? = nil
    ) {
        self.entries = entries
        self.showsCategoryName = showsCategoryName
        self.showsPaymentName = showsPaymentName
        self.emptyMessage = emptyMessage
        self.onPresent = onPresent
    }

    var body: some View {
        Card(spacing: 4) {
            CardHeader(title: "내역", trailingText: entries.isEmpty ? nil : String(entries.count) + "건")
            if entries.isEmpty {
                EmptyStateView(symbol: "tray", title: "이 달엔 내역이 없어요", message: emptyMessage, isCompact: true)
            } else {
                LedgerEntryList(
                    entries: entries,
                    showsCategoryName: showsCategoryName,
                    showsPaymentName: showsPaymentName,
                    onPresent: onPresent
                )
            }
        }
    }
}

// MARK: - Mini trend

/// 작은 막대 차트의 막대 하나 (최근 6개월)
struct LedgerMiniTrendBar: Identifiable {
    let month: MonthKey
    let amount: Won
    let isFocused: Bool

    var id: String { month.id }
    var label: String { DateText.monthShort(month) }

    /// month 를 마지막으로 하는 최근 count 개월 막대
    static func bars(endingAt month: MonthKey, count: Int, amount: (MonthKey) -> Won) -> [LedgerMiniTrendBar] {
        guard count > 0 else { return [] }
        let start = month.adding(months: -(count - 1))
        return MonthKey.range(from: start, through: month).map { key in
            LedgerMiniTrendBar(month: key, amount: amount(key), isFocused: key == month)
        }
    }
}

/// 최근 6개월 작은 막대 차트 (상세 화면 머리 카드 안). 보고 있는 달만 진하게, 금액은 막대 위에 짧게.
/// 처음 보일 때 한 번 아래에서 차오른다.
struct LedgerMiniTrendChart: View {
    private let bars: [LedgerMiniTrendBar]
    private let tint: Color

    init(bars: [LedgerMiniTrendBar], tint: Color) {
        self.bars = bars
        self.tint = tint
    }

    var body: some View {
        GrowingIn { grown in
            chart(grown: grown)
        }
        .frame(height: 104)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("최근 6개월")
        .accessibilityValue(bars.map { $0.label + " " + WonFormat.full($0.amount) }.joined(separator: ", "))
    }

    /// - Parameter grown: 막대가 차오른 정도 (0...1)
    private func chart(grown: Double) -> some View {
        Chart(bars) { bar in
            BarMark(
                x: .value("월", bar.label),
                y: .value("금액", Double(bar.amount) * grown)
            )
            .foregroundStyle(bar.isFocused ? tint : tint.opacity(0.35))
            .cornerRadius(4)
            .annotation(position: .top, spacing: 3) {
                if bar.isFocused && bar.amount > 0 {
                    Text(verbatim: WonFormat.compact(bar.amount))
                        .font(.caption2.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
        }
        .chartXScale(domain: bars.map { $0.label })
        .chartYScale(domain: 0...yMax)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks { value in
                AxisValueLabel {
                    if let label = value.as(String.self) {
                        Text(verbatim: label)
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
        }
        .chartLegend(.hidden)
    }

    /// 가장 긴 막대 위 금액 글자가 잘리지 않게 30% 여유
    private var yMax: Double {
        let peak = bars.map { $0.amount }.max() ?? 0
        return Double(max(peak, 1)) * 1.3
    }
}

// MARK: - Header figures

/// 상세 머리 카드의 "총액 + 예정" 묶음. 건수는 아래 "내역" 제목 옆에 있으므로 여기서는 되풀이하지 않는다.
struct LedgerDetailTotals: View {
    private let caption: String
    private let amount: Won
    private let kind: TransactionKind
    private let pendingAmount: Won

    init(caption: String, amount: Won, kind: TransactionKind, pendingAmount: Won) {
        self.caption = caption
        self.amount = amount
        self.kind = kind
        self.pendingAmount = pendingAmount
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(caption)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
                .shrinksOnlyIfNeeded(0.8)
            AmountText(
                amount,
                size: Theme.heroAmountSize,
                weight: .bold,
                color: kind == .income && amount > 0 ? Theme.income : nil,
                minimumScale: 0.5
            )
            .layoutPriority(1)
            if pendingAmount > 0 {
                HStack(spacing: 6) {
                    PendingBadge()
                    Text(WonFormat.full(pendingAmount) + " 더 있어요")
                        .font(.footnote.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textSecondary)
                        .shrinksOnlyIfNeeded(0.8)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
