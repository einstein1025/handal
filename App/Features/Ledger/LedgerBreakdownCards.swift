import SwiftUI
import Charts

// MARK: - Category

/// 5. 카테고리: 도넛 + 가장 많이 쓴 카테고리, 아래에 상위 3개 (더 보기로 전체). 누르면 카테고리 상세.
struct LedgerCategoryCard: View {
    private let ledger: MonthLedger

    @Environment(AppStore.self) private var store
    @State private var showsAll = false

    /// 처음에 보여 줄 줄 수. 나머지는 "더 보기"로 펼친다 (가계부가 너무 길어지지 않게)
    private let visibleLimit = 3
    /// 도넛에 따로 그리는 조각 수. 나머지는 "그 외" 한 조각
    private let sliceLimit = 5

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
            Card(spacing: 6) {
                CardHeader(title: "카테고리", subtitle: ledger.phase == .future ? "미리 잡힌 지출 기준이에요" : nil)
                    .padding(.bottom, 10)
                overview(totals: totals, grandTotal: grandTotal)
                    .padding(.bottom, 10)
                rows(totals)
                if totals.count > rowLimit(of: totals.count) {
                    moreButton(hiddenCount: totals.count - visibleLimit)
                }
            }
        }
    }

    // MARK: Overview (donut + top category)

    private func overview(totals: [MonthLedger.CategoryTotal], grandTotal: Won) -> some View {
        let slices = makeSlices(totals)
        let top = totals.first
        let topCategory = store.category(top?.categoryID)
        return HStack(alignment: .center, spacing: 20) {
            donut(slices: slices, total: grandTotal)
            VStack(alignment: .leading, spacing: 4) {
                Text("가장 많이 쓴 곳")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(LedgerCopy.categoryName(topCategory))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("전체의 " + WonFormat.percent(top?.share ?? 0))
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle((topCategory?.color ?? .gray).onSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
        }
    }

    private func donut(slices: [LedgerCategorySlice], total: Won) -> some View {
        ZStack {
            Chart(slices) { slice in
                SectorMark(
                    angle: .value("금액", slice.amount),
                    innerRadius: .ratio(0.62),
                    angularInset: 1.5
                )
                .cornerRadius(3)
                .foregroundStyle(slice.color)
            }
            .chartLegend(.hidden)
            VStack(spacing: 1) {
                Text(ledger.phase == .future ? "예정" : "지출")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                AmountText(total, size: 15, weight: .bold, allowsCompact: true, minimumScale: 0.6)
            }
            .frame(width: 74)
        }
        .frame(width: 124, height: 124)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("카테고리별 지출 도넛 차트")
        .accessibilityValue(slices.map { $0.name + " " + WonFormat.percent($0.share) }.joined(separator: ", "))
    }

    /// 상위 5개 + 나머지는 "그 외" 한 조각
    private func makeSlices(_ totals: [MonthLedger.CategoryTotal]) -> [LedgerCategorySlice] {
        var slices: [LedgerCategorySlice] = []
        var othersAmount: Won = 0
        var othersShare: Double = 0
        for (index, total) in totals.enumerated() {
            if index < sliceLimit {
                let category = store.category(total.categoryID)
                slices.append(LedgerCategorySlice(
                    id: total.id,
                    name: LedgerCopy.categoryName(category),
                    amount: total.amount,
                    share: total.share,
                    color: (category?.color ?? .gray).color
                ))
            } else {
                othersAmount += total.amount
                othersShare += total.share
            }
        }
        if othersAmount > 0 {
            slices.append(LedgerCategorySlice(
                id: "others",
                name: "그 외",
                amount: othersAmount,
                share: othersShare,
                color: Theme.textTertiary.opacity(0.45)
            ))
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
                row(total)
            }
        }
    }

    private func row(_ total: MonthLedger.CategoryTotal) -> some View {
        let category = store.category(total.categoryID)
        let name = LedgerCopy.categoryName(category)
        let palette = category?.color ?? .gray
        let destination = LedgerDestination.category(categoryID: total.categoryID, kind: .expense, month: ledger.month)
        let rowLabel: String = name + ", " + WonFormat.percent(total.share) + ", " + WonFormat.full(total.amount)
        return NavigationLink(value: destination) {
            HStack(spacing: 12) {
                CategoryIcon(category: category, kind: .expense, size: 36)
                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(name)
                            .font(.callout.weight(.medium))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .truncationMode(.tail)
                        Spacer(minLength: 8)
                        AmountText(total.amount, size: 17, weight: .semibold, keepsSize: true)
                            .layoutPriority(1)
                    }
                    LedgerShareBar(share: total.share, tint: palette.color)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textTertiary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 9)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(rowLabel)
        }
        .buttonStyle(RowPressButtonStyle())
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

/// 도넛 한 조각
private struct LedgerCategorySlice: Identifiable {
    let id: String
    let name: String
    let amount: Won
    let share: Double
    let color: Color
}

// MARK: - Share bar

/// 지출 비율 막대 + 오른쪽 끝의 퍼센트. 카테고리와 결제수단 줄이 같은 모양으로 쓴다.
/// 퍼센트 칸의 폭이 늘 같아서 막대 길이를 줄끼리 비교할 수 있다.
private struct LedgerShareBar: View {
    let share: Double
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            ProgressBar(progress: share, tint: tint, height: 4)
            Text(verbatim: "100%")
                .fixedSize()
                .hidden()
                .overlay(alignment: .trailing) {
                    Text(WonFormat.percent(share))
                        .fixedSize()
                }
        }
        .font(.footnote.weight(.medium))
        .monospacedDigit()
        .foregroundStyle(Theme.textSecondary)
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("지출의 " + WonFormat.percent(share))
    }
}

// MARK: - Payment methods

/// 3. 결제수단: 수단별 지출, 지출 비율 막대, 카드 실적 목표가 있으면 실적 진행. 누르면 결제수단 상세.
struct LedgerPaymentCard: View {
    private let ledger: MonthLedger

    @Environment(AppStore.self) private var store

    init(ledger: MonthLedger) {
        self.ledger = ledger
    }

    var body: some View {
        let rows = makeRows()
        if !rows.isEmpty {
            Card(spacing: 6) {
                CardHeader(title: "결제수단", subtitle: ledger.phase == .future ? "미리 잡힌 지출 기준이에요" : nil)
                    .padding(.bottom, 8)
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 {
                        InsetHairline(leadingInset: Theme.rowTextInset)
                    }
                    rowView(row)
                }
            }
        }
    }

    private func makeRows() -> [LedgerPaymentRowModel] {
        let totals = ledger.phase == .future
            ? ledger.paymentMethodTotals(includePending: true)
            : ledger.expenseByPaymentMethod
        var rows: [LedgerPaymentRowModel] = []
        var seen = Set<UUID>()
        for total in totals {
            let method = store.paymentMethod(total.paymentMethodID)
            if let id = total.paymentMethodID {
                seen.insert(id)
            }
            rows.append(LedgerPaymentRowModel(
                id: total.id,
                method: method,
                amount: total.amount,
                share: total.share,
                performance: performance(for: method)
            ))
        }
        // 실적 목표가 있는 카드는 이번 달에 안 썼어도 보여 준다 (실적 채우기 확인용)
        for method in store.activeCards where (method.monthlyTarget ?? 0) > 0 && !seen.contains(method.id) {
            rows.append(LedgerPaymentRowModel(
                id: method.id.uuidString,
                method: method,
                amount: 0,
                share: 0,
                performance: performance(for: method)
            ))
        }
        return rows
    }

    private func performance(for method: PaymentMethod?) -> CardPerformance? {
        guard let method, method.kind.isCard, (method.monthlyTarget ?? 0) > 0 else { return nil }
        return store.cardPerformance(for: method, in: ledger.month)
    }

    @ViewBuilder
    private func rowView(_ row: LedgerPaymentRowModel) -> some View {
        if let methodID = row.method?.id {
            NavigationLink(value: LedgerDestination.paymentMethod(methodID: methodID, month: ledger.month)) {
                rowContent(row, showsChevron: true)
            }
            .buttonStyle(RowPressButtonStyle())
        } else {
            rowContent(row, showsChevron: false)
        }
    }

    private func rowContent(_ row: LedgerPaymentRowModel, showsChevron: Bool) -> some View {
        let name = LedgerCopy.methodName(row.method)
        let palette = row.method?.color ?? .gray
        return HStack(alignment: .top, spacing: 12) {
            PaymentMethodIcon(method: row.method, size: 40, framed: true)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(name)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .truncationMode(.tail)
                    if let tag = kindTag(for: row.method) {
                        TagLabel(tag)
                    }
                    Spacer(minLength: 8)
                    AmountText(row.amount, size: 17, weight: .semibold, color: row.amount > 0 ? nil : Theme.textTertiary, keepsSize: true)
                        .layoutPriority(1)
                    if showsChevron {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.textTertiary)
                            .accessibilityHidden(true)
                    }
                }
                // 이번 달에 안 쓴 카드(실적 확인용으로만 보이는 줄)는 0% 막대를 그리지 않는다
                if row.amount > 0 {
                    LedgerShareBar(share: row.share, tint: palette.color)
                }
                if let performance = row.performance {
                    LedgerPerformanceBox(performance: performance, phase: ledger.phase)
                }
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    /// "신용" / "체크" / "보관됨" (현금은 이름으로 충분해서 생략)
    private func kindTag(for method: PaymentMethod?) -> String? {
        guard let method else { return nil }
        if method.isArchived { return "보관됨" }
        return method.kind.isCard ? method.kind.shortName : nil
    }
}

private struct LedgerPaymentRowModel: Identifiable {
    let id: String
    let method: PaymentMethod?
    let amount: Won
    let share: Double
    let performance: CardPerformance?
}

// MARK: - Card performance box

/// 카드 실적: "실적 245,000 / 300,000원" + 진행 막대 + 남은 금액. 결제수단 카드와 상세 화면에서 함께 쓴다.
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
                tint: performance.isAchieved ? Theme.success : Theme.accent,
                height: 6,
                surface: Theme.elevated
            )
            Text(caption)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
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
