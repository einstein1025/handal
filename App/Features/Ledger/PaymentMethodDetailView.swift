import SwiftUI

/// 결제수단 상세 (가계부 탭에서 밀어 넣는 화면).
/// 카드 앞면 + 머리 카드(쓴 돈, 건수, 지난달 비교, 실적, 최근 6개월) + 날짜별 지출 내역.
struct PaymentMethodDetailView: View {
    private let methodID: UUID

    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var month: MonthKey
    @State private var showsMonthPicker = false
    @State private var showsEditor = false

    /// - Parameters:
    ///   - methodID: 결제수단
    ///   - month: 처음 보여 줄 달
    init(methodID: UUID, month: MonthKey) {
        self.methodID = methodID
        self._month = State(initialValue: month)
    }

    var body: some View {
        let method = store.paymentMethod(methodID)
        let entries = store.entries(paymentMethodID: methodID, month: month)
        ScrollView {
            VStack(spacing: Theme.cardSpacing) {
                LedgerDetailMonthBar(month: $month, currentMonth: store.currentMonth) {
                    showsMonthPicker = true
                }
                if let method {
                    header(method: method, entries: entries)
                } else {
                    Card {
                        EmptyStateView(
                            symbol: "creditcard",
                            title: "결제수단을 찾을 수 없어요",
                            message: "삭제된 결제수단이에요. 남아 있는 내역은 아래에서 볼 수 있어요",
                            isCompact: true
                        )
                    }
                }
                LedgerDetailEntriesCard(
                    entries: entries,
                    showsCategoryName: true,
                    emptyMessage: "위의 ‹ › 를 눌러 다른 달을 볼 수 있어요"
                )
            }
            .padding(.horizontal, Theme.screenPadding)
            .padding(.bottom, 32)
            .animation(Theme.snappy, value: month)
        }
        .background(Theme.background)
        .navigationTitle(screenTitle(method))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if method != nil {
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
        .sheet(isPresented: $showsEditor, onDismiss: { popIfMethodRemoved() }) {
            PaymentMethodEditorView(methodID: methodID)
                .shellSecurityCurtain()
        }
    }

    /// 화면 제목. 지워진 결제수단은 "결제수단 없음"과 헷갈리지 않게 따로 부른다.
    private func screenTitle(_ method: PaymentMethod?) -> String {
        guard let method else { return "삭제된 결제수단" }
        return LedgerCopy.methodName(method)
    }

    /// 편집 화면에서 결제수단을 지웠으면 빈 화면에 남지 않고 가계부로 돌아간다 (되돌리기 토스트는 그대로 뜬다)
    private func popIfMethodRemoved() {
        if store.paymentMethod(methodID) == nil {
            dismiss()
        }
    }

    // MARK: - Header

    private var phase: MonthPhase {
        MonthPhase(month: month, today: store.today)
    }

    @ViewBuilder
    private func header(method: PaymentMethod, entries: [LedgerEntry]) -> some View {
        if method.isCash {
            summaryCard(method: method, entries: entries, showsIdentity: true)
        } else {
            PaymentCardFace(method: method)
                .frame(maxWidth: 300)
                .padding(.top, 4)
                .padding(.bottom, 8)
            summaryCard(method: method, entries: entries, showsIdentity: false)
        }
    }

    private func summaryCard(method: PaymentMethod, entries: [LedgerEntry], showsIdentity: Bool) -> some View {
        let actual = LedgerCopy.actualTotal(of: entries)
        let pending = LedgerCopy.pendingTotal(of: entries)
        let isFuture = phase == .future
        let performance = cardPerformance(for: method)
        let bars = LedgerMiniTrendBar.bars(endingAt: month, count: 6) { key in
            trendAmount(in: key)
        }
        let hasTrend = bars.contains { $0.amount > 0 }
        return Card(spacing: 16) {
            if showsIdentity {
                identityRow(method: method)
            }
            LedgerDetailTotals(
                caption: totalsCaption,
                amount: isFuture ? pending : actual,
                kind: .expense,
                count: entries.count,
                pendingAmount: isFuture ? 0 : pending
            )
            if let line = comparisonLine(actual: actual) {
                line
            }
            if let performance {
                LedgerPerformanceBox(performance: performance, phase: phase)
            }
            if hasTrend {
                InsetHairline()
                VStack(alignment: .leading, spacing: 8) {
                    Text("최근 6개월")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                    LedgerMiniTrendChart(bars: bars, tint: method.color.color)
                }
            }
        }
    }

    private func identityRow(method: PaymentMethod) -> some View {
        HStack(spacing: 12) {
            PaymentMethodIcon(method: method, size: 48, framed: true)
            VStack(alignment: .leading, spacing: 3) {
                Text(LedgerCopy.methodName(method))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(method.kind.displayName)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var totalsCaption: String {
        let name = DateText.monthTitle(month, hidingYear: store.currentMonth.year)
        return phase == .future ? name + " 예정 지출" : name + "에 쓴 돈"
    }

    private func cardPerformance(for method: PaymentMethod) -> CardPerformance? {
        guard method.kind.isCard, (method.monthlyTarget ?? 0) > 0 else { return nil }
        let performance = store.cardPerformance(for: method, in: month)
        return performance.hasTarget ? performance : nil
    }

    /// 그래프용 그 달 금액 (다음 달 이후는 예정 포함)
    private func trendAmount(in key: MonthKey) -> Won {
        let list = store.entries(paymentMethodID: methodID, month: key)
        if key > store.currentMonth {
            return list.reduce(0) { $0 + $1.amount }
        }
        return LedgerCopy.actualTotal(of: list)
    }

    /// 지난달(이번 달이면 같은 기간)과 비교. 지난 달을 볼 때는 "10월보다"처럼 비교 대상 달을 밝힌다.
    private func comparisonLine(actual: Won) -> LedgerComparisonLine? {
        let currentPhase = phase
        guard currentPhase != .future else { return nil }
        let previousEntries = store.entries(paymentMethodID: methodID, month: month.previous)
        let previousTotal = LedgerCopy.actualTotal(of: previousEntries)
        let baseline: Won
        if currentPhase == .current {
            baseline = LedgerCopy.actualTotal(of: previousEntries, throughDay: store.today.day)
        } else {
            baseline = previousTotal
        }
        if actual == 0 && baseline == 0 {
            return nil
        }
        if previousTotal == 0 {
            let previousName = LedgerCopy.previousMonthName(of: month, phase: currentPhase)
            return LedgerComparisonLine(text: previousName + "엔 이 결제수단으로 쓴 돈이 없었어요")
        }
        let prefix = LedgerCopy.comparisonPrefix(of: month, phase: currentPhase)
        let sameText = LedgerCopy.sameAmountText(of: month, phase: currentPhase, verb: "썼어요")
        return LedgerComparisonLine.spending(difference: actual - baseline, prefix: prefix, sameText: sameText)
    }
}
