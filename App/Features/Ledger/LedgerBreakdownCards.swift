import SwiftUI

// MARK: - Category

/// 5. 카테고리: 얇은 띠 하나로 어디에 많이 썼는지 보여 주고, 아래에 많이 쓴 순서로 줄마다 금액과 비율.
/// 맨 윗줄에는 "가장 많이 쓴 곳"이라고 적는다. 누르면 카테고리 상세.
/// (도넛 대신 머니차곡처럼, 사용자 요청 2026-12-27)
struct LedgerCategoryCard: View {
    private let ledger: MonthLedger

    @Environment(AppStore.self) private var store
    @State private var showsAll = false

    /// 처음에 보여 줄 줄 수. 나머지는 "더 보기"로 펼친다 (가계부가 너무 길어지지 않게)
    private let visibleLimit = 4
    /// 띠에 따로 그리는 조각 수. 나머지는 "그 외" 한 조각
    private let sliceLimit = 6

    init(ledger: MonthLedger) {
        self.ledger = ledger
    }

    var body: some View {
        // 다음 달 이후는 실제 지출이 없으므로 미리 잡힌 지출로 나눠 본다
        let totals = ledger.phase == .future
            ? ledger.categoryTotals(kind: .expense, includePending: true)
            : ledger.expenseByCategory
        let grandTotal = totals.reduce(0) { $0 + $1.amount }
        if !totals.isEmpty && grandTotal > 0 {
            Card(spacing: 0) {
                CardHeader(title: "카테고리", subtitle: ledger.phase == .future ? "미리 잡힌 지출 기준이에요" : nil)
                    .padding(.bottom, 16)
                LedgerStackedBar(slices: makeSlices(totals))
                    .padding(.bottom, 10)
                rows(totals)
                if totals.count > rowLimit(of: totals.count) {
                    moreButton(hiddenCount: totals.count - visibleLimit)
                }
            }
        }
    }

    // MARK: Slices

    /// 상위 몇 개 + 나머지는 "그 외" 한 조각
    private func makeSlices(_ totals: [MonthLedger.CategoryTotal]) -> [LedgerCategorySlice] {
        var slices: [LedgerCategorySlice] = []
        var othersShare: Double = 0
        for (index, total) in totals.enumerated() {
            if index < sliceLimit {
                let category = store.category(total.categoryID)
                slices.append(LedgerCategorySlice(
                    id: total.id,
                    name: LedgerCopy.categoryName(category),
                    share: total.share,
                    color: (category?.color ?? .gray).glyph
                ))
            } else {
                othersShare += total.share
            }
        }
        if othersShare > 0 {
            slices.append(LedgerCategorySlice(id: "others", name: "그 외", share: othersShare, color: Theme.track))
        }
        return slices
    }

    // MARK: Rows

    /// 딱 하나만 숨기느라 버튼을 두지는 않는다
    private func rowLimit(of count: Int) -> Int {
        count <= visibleLimit + 1 ? count : visibleLimit
    }

    private func rows(_ totals: [MonthLedger.CategoryTotal]) -> some View {
        let visible = showsAll ? totals : Array(totals.prefix(rowLimit(of: totals.count)))
        return VStack(spacing: 0) {
            ForEach(visible) { total in
                row(total, isTop: total.id == totals.first?.id && totals.count > 1)
            }
        }
    }

    private func row(_ total: MonthLedger.CategoryTotal, isTop: Bool) -> some View {
        let category = store.category(total.categoryID)
        let name = LedgerCopy.categoryName(category)
        let destination = LedgerDestination.category(categoryID: total.categoryID, kind: .expense, month: ledger.month)
        let lead: String = isTop ? topCaption + ", " : ""
        let rowLabel: String = lead + name + ", " + WonFormat.full(total.amount) + ", " + WonFormat.percent(total.share)
        return NavigationLink(value: destination) {
            HStack(spacing: 14) {
                CategoryIcon(category: category, kind: .expense, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    if isTop {
                        Text(topCaption)
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                            .shrinksOnlyIfNeeded(0.85)
                    }
                    Text(name)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .shrinksOnlyIfNeeded(0.85)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    AmountText(total.amount, size: 17, weight: .semibold, keepsSize: true)
                    Text(WonFormat.percent(total.share))
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                .layoutPriority(1)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.textTertiary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 9)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(rowLabel)
        }
        .buttonStyle(RowPressButtonStyle())
    }

    private var topCaption: String {
        ledger.phase == .future ? "가장 많이 잡힌 곳" : "가장 많이 쓴 곳"
    }

    private func moreButton(hiddenCount: Int) -> some View {
        let title = showsAll ? "접기" : String(hiddenCount) + "개 더 보기"
        return Button {
            withAnimation(Theme.snappy) {
                showsAll.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Text(title)
                    .lineLimit(1)
                Image(systemName: showsAll ? "chevron.up" : "chevron.down")
                    .font(.caption.weight(.bold))
                    .accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
        .padding(.top, 4)
    }
}

/// 띠 한 조각
private struct LedgerCategorySlice: Identifiable {
    let id: String
    let name: String
    let share: Double
    let color: Color
}

// MARK: - Stacked bar

/// 카테고리별 비율을 한 줄에 이어 붙인 띠. 색은 아래 줄의 아이콘 색과 같다.
private struct LedgerStackedBar: View {
    let slices: [LedgerCategorySlice]

    private let gap: CGFloat = 2
    private let height: CGFloat = 12

    var body: some View {
        GeometryReader { proxy in
            let lengths = widths(in: proxy.size.width)
            HStack(spacing: gap) {
                ForEach(Array(slices.enumerated()), id: \.element.id) { index, slice in
                    Rectangle()
                        .fill(slice.color)
                        .frame(width: lengths[index])
                }
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("카테고리별 지출 비율")
        .accessibilityValue(slices.map { $0.name + " " + WonFormat.percent($0.share) }.joined(separator: ", "))
    }

    /// 아주 작은 조각도 보이게 조금 넓히고, 모두 더하면 띠의 길이가 되게 맞춘다
    private func widths(in width: CGFloat) -> [CGFloat] {
        let usable = max(0, width - gap * CGFloat(max(0, slices.count - 1)))
        let raw = slices.map { max(4, usable * CGFloat($0.share)) }
        let total = raw.reduce(0, +)
        guard total > 0 else { return raw }
        return raw.map { $0 / total * usable }
    }
}

// MARK: - Card performance box

/// 카드 실적: "실적 245,000 / 300,000원" + 진행 막대 + 남은 금액. 카드 창에서 쓴다.
/// 카드 안에 또 상자를 두지 않으려고 바탕색 없이 그린다.
struct LedgerPerformanceBox: View {
    private let performance: CardPerformance
    private let phase: MonthPhase

    /// - Parameters:
    ///   - performance: 그 달 카드 실적
    ///   - phase: 그 달이 지난 달인지 (지난 달이면 "더 쓰면 채워요" 대신 결과로 말한다)
    init(performance: CardPerformance, phase: MonthPhase = .current) {
        self.performance = performance
        self.phase = phase
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(verbatim: amountLine)
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .shrinksOnlyIfNeeded(0.7)
                    .layoutPriority(1)
                Spacer(minLength: 6)
                if performance.isAchieved {
                    TagLabel("달성", palette: .green, systemImage: "checkmark")
                } else {
                    Text(WonFormat.percent(performance.progress))
                        .font(.footnote.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            ProgressBar(
                progress: performance.progress,
                tint: performance.isAchieved ? Theme.success : Theme.accentStrong,
                height: 6
            )
            Text(caption)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// "실적 245,000 / 300,000원"
    private var amountLine: String {
        let target = performance.target ?? 0
        return "실적 " + WonFormat.number(performance.amount) + " / " + WonFormat.full(target)
    }

    private var caption: String {
        if performance.isAchieved {
            return "실적 목표를 채웠어요"
        }
        let shortfall = WonFormat.full(performance.remainingToTarget)
        if phase == .past {
            return "실적 목표까지 " + shortfall + " 모자랐어요"
        }
        var text = shortfall + " 더 쓰면 실적을 채워요"
        if performance.pendingAmount > 0 {
            text += " (예정 " + WonFormat.full(performance.pendingAmount) + " 별도)"
        }
        return text
    }

    private var accessibilityText: String {
        let target = WonFormat.full(performance.target ?? 0)
        let head: String = "카드 실적 " + WonFormat.full(performance.amount) + ", 목표 " + target
        return head + ", " + caption
    }
}
