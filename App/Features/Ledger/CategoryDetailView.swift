import SwiftUI

/// 카테고리 상세 (가계부 탭에서 밀어 넣는 화면).
/// 머리 카드(총액, 건수, 지난달 비교, 최근 6개월) + 날짜별 내역. 달은 이 화면 안에서만 바꾼다.
struct CategoryDetailView: View {
    private let categoryID: UUID?
    private let kind: TransactionKind

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var month: MonthKey
    @State private var showsMonthPicker = false
    @State private var showsEditor = false

    /// - Parameters:
    ///   - categoryID: 카테고리 (nil = 미분류)
    ///   - kind: 지출 / 수입
    ///   - month: 처음 보여 줄 달
    init(categoryID: UUID?, kind: TransactionKind, month: MonthKey) {
        self.categoryID = categoryID
        self.kind = kind
        self._month = State(initialValue: month)
    }

    var body: some View {
        let category = store.category(categoryID)
        let entries = store.entries(categoryID: categoryID, kind: kind, month: month)
        ScrollView {
            VStack(spacing: Theme.cardSpacing) {
                LedgerDetailMonthBar(month: $month, currentMonth: store.currentMonth) {
                    showsMonthPicker = true
                }
                headerCard(category: category, entries: entries)
                LedgerDetailEntriesCard(
                    entries: entries,
                    showsCategoryName: false,
                    emptyMessage: "위의 ‹ › 를 눌러 다른 달을 볼 수 있어요"
                )
            }
            .padding(.horizontal, Theme.screenPadding)
            .padding(.bottom, 32)
            .animation(Theme.snappy, value: month)
        }
        .background(Theme.background)
        .navigationTitle(displayName(category))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if categoryID != nil && category != nil {
                    Button("편집") {
                        showsEditor = true
                    }
                }
            }
        }
        .sheet(isPresented: $showsMonthPicker) {
            MonthPickerSheet(month: $month, currentMonth: store.currentMonth)
                .shellSecurityCurtain()
        }
        .shellClosesLocalSheets {
            showsMonthPicker = false
            showsEditor = false
        }
        .sheet(isPresented: $showsEditor, onDismiss: { popIfCategoryRemoved() }) {
            if let categoryID {
                CategoryEditorView(categoryID: categoryID, kind: kind)
                    .shellSecurityCurtain()
            }
        }
    }

    /// 편집 화면에서 카테고리를 지웠으면 빈 화면에 남지 않고 가계부로 돌아간다 (되돌리기 토스트는 그대로 뜬다)
    private func popIfCategoryRemoved() {
        if categoryID != nil && store.category(categoryID) == nil {
            dismiss()
        }
    }

    /// 화면 제목·머리 카드 이름. 지워진 카테고리는 "미분류"와 헷갈리지 않게 따로 부른다.
    private func displayName(_ category: LedgerCategory?) -> String {
        if categoryID != nil && category == nil {
            return "삭제된 카테고리"
        }
        return LedgerCopy.categoryName(category)
    }

    // MARK: - Header

    private var phase: MonthPhase {
        MonthPhase(month: month, today: store.today)
    }

    private func headerCard(category: LedgerCategory?, entries: [LedgerEntry]) -> some View {
        let actual = LedgerCopy.actualTotal(of: entries)
        let pending = LedgerCopy.pendingTotal(of: entries)
        let isFuture = phase == .future
        let palette = category?.color ?? .gray
        let bars = LedgerMiniTrendBar.bars(endingAt: month, count: 6) { key in
            trendAmount(in: key)
        }
        let hasTrend = bars.contains { $0.amount > 0 }
        return Card(spacing: 16) {
            identityRow(category: category, actual: actual)
            LedgerDetailTotals(
                caption: totalsCaption,
                amount: isFuture ? pending : actual,
                kind: kind,
                count: entries.count,
                pendingAmount: isFuture ? 0 : pending
            )
            if let line = comparisonLine(actual: actual) {
                line
            }
            if hasTrend {
                InsetHairline()
                VStack(alignment: .leading, spacing: 8) {
                    Text("최근 6개월")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                    LedgerMiniTrendChart(bars: bars, tint: palette.color)
                }
            }
        }
    }

    private func identityRow(category: LedgerCategory?, actual: Won) -> some View {
        HStack(spacing: 12) {
            CategoryIcon(category: category, kind: kind, size: 48, outline: .roundedSquare)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(displayName(category))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if category?.isArchived == true {
                        TagLabel("보관됨")
                    }
                }
                Text(identitySubtitle(actual: actual))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    /// "지출 카테고리 · 이 달 지출의 42%"
    private func identitySubtitle(actual: Won) -> String {
        let base = kind.displayName + " 카테고리"
        let ledger = store.ledger(for: month)
        let total = kind == .expense ? ledger.expenseTotal : ledger.incomeTotal
        guard total > 0, actual > 0 else { return base }
        let share = Double(actual) / Double(total)
        return base + " · 이 달 " + kind.displayName + "의 " + WonFormat.percent(share)
    }

    private var totalsCaption: String {
        let name = DateText.monthTitle(month, hidingYear: store.currentMonth.year)
        if phase == .future {
            return name + " 예정 " + kind.displayName
        }
        return name + " " + kind.displayName
    }

    /// 그래프용 그 달 금액 (다음 달 이후는 예정 포함)
    private func trendAmount(in key: MonthKey) -> Won {
        let list = store.entries(categoryID: categoryID, kind: kind, month: key)
        if key > store.currentMonth {
            return list.reduce(0) { $0 + $1.amount }
        }
        return LedgerCopy.actualTotal(of: list)
    }

    /// 지난달(이번 달이면 같은 기간)과 비교. 지난 달을 볼 때는 "10월보다"처럼 비교 대상 달을 밝힌다.
    private func comparisonLine(actual: Won) -> LedgerComparisonLine? {
        let currentPhase = phase
        guard currentPhase != .future else { return nil }
        let previousEntries = store.entries(categoryID: categoryID, kind: kind, month: month.previous)
        let baseline: Won
        if currentPhase == .current {
            baseline = LedgerCopy.actualTotal(of: previousEntries, throughDay: store.today.day)
        } else {
            baseline = LedgerCopy.actualTotal(of: previousEntries)
        }
        if actual == 0 && baseline == 0 {
            return nil
        }
        let previousName = LedgerCopy.previousMonthName(of: month, phase: currentPhase)
        if LedgerCopy.actualTotal(of: previousEntries) == 0 {
            return LedgerComparisonLine(text: previousName + "엔 이 카테고리 기록이 없었어요")
        }
        let prefix = LedgerCopy.comparisonPrefix(of: month, phase: currentPhase)
        let difference = actual - baseline
        if kind == .expense {
            let sameText = LedgerCopy.sameAmountText(of: month, phase: currentPhase, verb: "썼어요")
            return LedgerComparisonLine.spending(difference: difference, prefix: prefix, sameText: sameText)
        }
        // 수입은 많을수록 좋은 쪽
        if difference > 0 {
            return LedgerComparisonLine(
                leading: prefix + " ",
                highlight: WonFormat.full(difference),
                trailing: " 더 들어왔어요",
                symbol: "arrow.up",
                color: Theme.successText
            )
        }
        if difference < 0 {
            return LedgerComparisonLine(
                leading: prefix + " ",
                highlight: WonFormat.full(-difference),
                trailing: " 덜 들어왔어요",
                symbol: "arrow.down",
                color: Theme.textPrimary,
                symbolColor: Theme.textSecondary
            )
        }
        let sameText = LedgerCopy.sameAmountText(of: month, phase: currentPhase, verb: "들어왔어요")
        return LedgerComparisonLine(text: sameText, symbol: "equal")
    }
}
