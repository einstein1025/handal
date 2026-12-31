import SwiftUI

/// 카테고리 전체를 지난달 같은 기간과 견주는 창 (분석의 "전체 비교").
/// 줄마다 이번 달 금액과 차이, 두 달을 겹쳐 보는 가는 막대. 줄을 누르면 창이 닫히고 그 카테고리 내역이 열린다.
/// 견줄 지난달 기록이 없는 달에도 열린다. 그때는 금액만 늘어놓고, 왜 비교가 없는지 맨 위에 적는다.
struct LedgerCategoryCompareView: View {
    private let month: MonthKey
    private let onOpen: (UUID?) -> Void

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    /// - Parameters:
    ///   - month: 보여 줄 달
    ///   - onOpen: 카테고리를 눌렀을 때 (nil = 미분류). 창을 닫는 것도 부르는 쪽이 한다
    init(month: MonthKey, onOpen: @escaping (UUID?) -> Void) {
        self.month = month
        self.onOpen = onOpen
    }

    var body: some View {
        let ledger = store.ledger(for: month)
        let hasBasis = CategoryComparisonCalculator.hasBasis(current: ledger, previous: store.ledger(for: month.previous))
        let items = compareItems(ledger)
        VStack(spacing: 0) {
            header(hasBasis: hasBasis)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: explanation(ledger, hasBasis: hasBasis))
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 10)
                    list(items, hasBasis: hasBasis)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 32)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
    }

    // MARK: - Header

    private func header(hasBasis: Bool) -> some View {
        HStack(spacing: 4) {
            Text(verbatim: DateText.monthShort(month) + (hasBasis ? " 카테고리 비교" : " 카테고리별 지출"))
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            GlyphCircleButton("xmark", label: "닫기", diameter: 32) {
                dismiss()
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 14)
        .padding(.top, 18)
        .padding(.bottom, 2)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// 무엇과 견주는지 한 줄로. "전체 비교"를 눌러 들어왔으니, 견주지 않았으면 그 까닭을 말한다
    private func explanation(_ ledger: MonthLedger, hasBasis: Bool) -> String {
        let previousName = DateText.monthShort(month.previous)
        switch ledger.phase {
        case .future:
            return "미리 잡힌 지출이라 비교는 하지 않았어요"
        case .past:
            return hasBasis
                ? "회색 막대는 " + previousName + " 한 달 동안 쓴 돈이에요"
                : previousName + " 지출 기록이 없어서 비교는 하지 않았어요"
        case .current:
            guard hasBasis else { return "지난달 지출 기록이 없어서 비교는 하지 않았어요" }
            let day = ledger.today.day
            let period = day > 1 ? "1일부터 " + String(day) + "일까지" : "1일에"
            return period + " 쓴 돈이에요. 회색 막대는 " + previousName + " 같은 기간이에요"
        }
    }

    // MARK: - Rows

    private func compareItems(_ ledger: MonthLedger) -> [LedgerCompareItem] {
        if ledger.phase == .future {
            return ledger.categoryTotals(kind: .expense, includePending: true).map { total in
                LedgerCompareItem(
                    id: total.id,
                    category: store.category(total.categoryID),
                    categoryID: total.categoryID,
                    amount: total.amount,
                    previousAmount: 0
                )
            }
        }
        return store.categoryComparisons(for: month).map { row in
            LedgerCompareItem(
                id: row.id,
                category: store.category(row.categoryID),
                categoryID: row.categoryID,
                amount: row.amount,
                previousAmount: row.previousAmount
            )
        }
    }

    private func list(_ items: [LedgerCompareItem], hasBasis: Bool) -> some View {
        let largest: Won = items.map { max($0.amount, $0.previousAmount) }.max() ?? 0
        let widest: Won = items.map { abs($0.difference) }.max() ?? 0
        return GrowingIn(delay: 0.15) { grown in
            VStack(spacing: 0) {
                ForEach(items) { item in
                    Button {
                        onOpen(item.categoryID)
                    } label: {
                        LedgerCompareRow(
                            item: item,
                            largest: max(largest, 1),
                            widestDifference: widest,
                            hasBasis: hasBasis,
                            grown: grown
                        )
                    }
                    .buttonStyle(RowPressButtonStyle())
                    .accessibilityHint("이 카테고리의 내역을 열어요")
                }
            }
        }
    }
}

/// 비교 한 줄에 필요한 값
private struct LedgerCompareItem: Identifiable {
    let id: String
    let category: LedgerCategory?
    let categoryID: UUID?
    let amount: Won
    let previousAmount: Won

    var difference: Won { amount - previousAmount }
    var name: String { LedgerCopy.categoryName(category) }
}

/// 아이콘, 이름, 이번 달 금액 / 두 달의 막대, 차이
private struct LedgerCompareRow: View {
    let item: LedgerCompareItem
    /// 가장 긴 막대의 금액
    let largest: Won
    /// 차이 칸의 폭을 줄마다 같게 맞춘다. 그래야 막대 길이를 줄끼리 견줄 수 있다
    let widestDifference: Won
    let hasBasis: Bool
    let grown: Double

    private var palette: PaletteColor { item.category?.color ?? .gray }

    var body: some View {
        HStack(spacing: 12) {
            LineIcon(CategoryIcon.symbol(of: item.category, kind: .expense), color: palette.line, size: 22)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: item.name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(item.amount > 0 ? Theme.textPrimary : Theme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 8)
                    AmountText(
                        item.amount,
                        size: Theme.rowAmountSize,
                        weight: .semibold,
                        color: item.amount > 0 ? nil : Theme.textSecondary,
                        keepsSize: true
                    )
                    .layoutPriority(1)
                }
                HStack(alignment: .center, spacing: 14) {
                    bars
                    if hasBasis {
                        change
                    }
                }
            }
        }
        .padding(.vertical, 11)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var bars: some View {
        GeometryReader { proxy in
            VStack(alignment: .leading, spacing: 3) {
                Capsule()
                    .fill(palette.slice)
                    .frame(width: length(item.amount, in: proxy.size.width), height: 6)
                if hasBasis {
                    Capsule()
                        .fill(Theme.flowLast)
                        .frame(width: length(item.previousAmount, in: proxy.size.width), height: 3)
                }
            }
        }
        .frame(height: hasBasis ? 12 : 6)
    }

    private func length(_ amount: Won, in width: CGFloat) -> CGFloat {
        guard amount > 0, width > 0 else { return 0 }
        let full = width * CGFloat(Double(amount) / Double(largest) * grown)
        // 아주 적은 돈도 점으로는 보이게
        return min(width, max(full, 4))
    }

    /// ▲ 더 쓴 만큼 / ▼ 덜 쓴 만큼
    private var change: some View {
        ZStack(alignment: .trailing) {
            changeLabel(WonFormat.full(widestDifference), symbol: "arrowtriangle.up.fill")
                .hidden()
            changeLabel("그땐 안 썼어요", symbol: nil)
                .hidden()
            changeLabel(changeText, symbol: changeSymbol)
                .foregroundStyle(changeColor)
        }
    }

    private func changeLabel(_ text: String, symbol: String?) -> some View {
        HStack(spacing: 3) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 7))
            }
            Text(verbatim: text)
                .font(.caption.weight(.medium))
                .monospacedDigit()
        }
        .lineLimit(1)
        .fixedSize()
    }

    private var changeSymbol: String? {
        guard item.previousAmount > 0, item.difference != 0 else { return nil }
        return item.difference > 0 ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill"
    }

    private var changeText: String {
        // 지난달 늦게 썼을 수도 있어서 "새로 썼어요"라고 하지 않는다
        if item.previousAmount <= 0 { return "그땐 안 썼어요" }
        if item.difference == 0 { return "똑같아요" }
        return WonFormat.full(abs(item.difference))
    }

    private var changeColor: Color {
        guard item.previousAmount > 0, item.difference != 0 else { return Theme.textSecondary }
        return item.difference > 0 ? Theme.overText : Theme.successText
    }

    private var accessibilityText: String {
        let head: String = item.name + ", " + WonFormat.full(item.amount)
        guard hasBasis else { return head }
        guard item.previousAmount > 0 else { return head + ", 그땐 안 썼어요" }
        let before: String = head + ", 전달 " + WonFormat.full(item.previousAmount)
        if item.difference == 0 { return before + ", 똑같아요" }
        let gap: String = WonFormat.full(abs(item.difference))
        return before + ", " + gap + (item.difference > 0 ? " 더 썼어요" : " 덜 썼어요")
    }
}
