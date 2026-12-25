import SwiftUI

/// 카드 창: 지갑에서 카드를 누르면 올라오는 창 (✕ 로 닫는다).
/// 큰 카드(그 달에 쓴 돈) → 달 넘기기 → 지출에서 차지하는 비율·지난달 비교·실적·최근 6개월 → 카드 그림 고르기 → 날짜별 내역.
struct PaymentMethodDetailView: View {
    private let methodID: UUID

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var month: MonthKey
    @State private var showsMonthPicker = false
    @State private var showsEditor = false
    @State private var nestedSheet: AppSheet?

    /// - Parameters:
    ///   - methodID: 결제수단
    ///   - month: 처음 보여 줄 달
    init(methodID: UUID, month: MonthKey) {
        self.methodID = methodID
        self._month = State(initialValue: month)
    }

    var body: some View {
        let method = store.paymentMethod(methodID)
        VStack(spacing: 0) {
            header(method)
            ScrollView {
                content(method: method)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .toastOverlay()
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .sheet(item: $nestedSheet) { sheet in
            AppSheetView(sheet: sheet)
                .environment(store)
                .environment(router)
        }
        .sheet(isPresented: $showsMonthPicker) {
            MonthPickerSheet(month: $month, currentMonth: store.currentMonth)
                .shellSecurityCurtain()
        }
        .sheet(isPresented: $showsEditor, onDismiss: { closeIfMethodRemoved() }) {
            PaymentMethodEditorView(methodID: methodID)
                .shellSecurityCurtain()
        }
    }

    /// 편집 화면에서 결제수단을 지웠으면 빈 창에 남지 않는다 (되돌리기 토스트는 그대로 뜬다)
    private func closeIfMethodRemoved() {
        if store.paymentMethod(methodID) == nil {
            dismiss()
        }
    }

    // MARK: - Header

    private func header(_ method: PaymentMethod?) -> some View {
        HStack(spacing: 4) {
            Text(screenTitle(method))
                .font(.title2.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if method != nil {
                Button {
                    showsEditor = true
                } label: {
                    Text("편집")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 14)
                        .frame(height: 32)
                        .background(Theme.elevated, in: Capsule())
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SoftPressButtonStyle())
            }
            GlyphCircleButton("xmark", label: "닫기", style: .raised, diameter: 32) {
                dismiss()
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .padding(.top, 18)
        .padding(.bottom, 6)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// 창 제목. 지워진 결제수단은 "결제수단 없음"과 헷갈리지 않게 따로 부른다.
    private func screenTitle(_ method: PaymentMethod?) -> String {
        guard let method else { return "삭제된 결제수단" }
        return LedgerCopy.methodName(method)
    }

    // MARK: - Content

    private func content(method: PaymentMethod?) -> some View {
        let entries = store.entries(paymentMethodID: methodID, month: month)
        return VStack(alignment: .leading, spacing: 28) {
            VStack(spacing: 10) {
                if let method {
                    bigCard(method: method, entries: entries)
                } else {
                    EmptyStateView(
                        symbol: "creditcard",
                        title: "결제수단을 찾을 수 없어요",
                        message: "삭제된 결제수단이에요. 남아 있는 내역은 아래에서 볼 수 있어요",
                        isCompact: true
                    )
                }
                LedgerDetailMonthBar(month: $month, currentMonth: store.currentMonth) {
                    showsMonthPicker = true
                }
            }
            if let method {
                figures(method: method, entries: entries)
                if !method.isCash {
                    artSection(method: method)
                }
            }
            LedgerDetailEntriesCard(
                entries: entries,
                showsCategoryName: true,
                showsPaymentName: false,
                emptyMessage: "‹ › 를 눌러 다른 달을 볼 수 있어요",
                onPresent: { sheet in nestedSheet = sheet }
            )
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 32)
        .animation(Theme.snappy, value: month)
        .plainCards()
    }

    private var phase: MonthPhase {
        MonthPhase(month: month, today: store.today)
    }

    /// 큰 카드 앞면에 그 달 금액을 적는다. 카드 그림을 바꾸면 여기서 바로 바뀐다.
    private func bigCard(method: PaymentMethod, entries: [LedgerEntry]) -> some View {
        let amount = phase == .future ? LedgerCopy.pendingTotal(of: entries) : LedgerCopy.actualTotal(of: entries)
        return PaymentCardFace(method: method, amountLabel: totalsCaption, amount: amount)
            .frame(maxWidth: 380)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 8)
            .animation(Theme.smooth, value: method.shownArt)
    }

    @ViewBuilder
    private func figures(method: PaymentMethod, entries: [LedgerEntry]) -> some View {
        let actual = LedgerCopy.actualTotal(of: entries)
        let pending = LedgerCopy.pendingTotal(of: entries)
        let performance = cardPerformance(for: method)
        let bars = LedgerMiniTrendBar.bars(endingAt: month, count: 6) { key in
            trendAmount(in: key)
        }
        let hasTrend = bars.contains { $0.amount > 0 }
        let lines = noteLines(actual: actual, pending: pending)
        if performance != nil || !lines.isEmpty || hasTrend {
            VStack(alignment: .leading, spacing: 20) {
                if let performance {
                    LedgerPerformanceBox(performance: performance, phase: phase)
                }
                if !lines.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                            line.withSymbolColumn(20)
                        }
                    }
                }
                if hasTrend {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("최근 6개월")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                        LedgerMiniTrendChart(bars: bars, tint: method.markColor)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 지출에서 차지하는 비율, 지난달 비교, 더 나갈 예정
    private func noteLines(actual: Won, pending: Won) -> [LedgerComparisonLine] {
        var lines: [LedgerComparisonLine] = []
        let total = store.ledger(for: month).expenseTotal
        if phase != .future, total > 0, actual > 0 {
            lines.append(LedgerComparisonLine(
                leading: DateText.monthShort(month) + " 지출의 ",
                highlight: WonFormat.percent(Double(actual) / Double(total)),
                trailing: "를 이걸로 썼어요",
                symbol: "chart.pie.fill",
                color: Theme.textPrimary,
                symbolColor: Theme.accentText
            ))
        }
        if let line = comparisonLine(actual: actual) {
            lines.append(line)
        }
        if phase == .current, pending > 0 {
            lines.append(LedgerComparisonLine(
                leading: "앞으로 ",
                highlight: WonFormat.full(pending),
                trailing: "이 더 나갈 예정이에요",
                symbol: "clock",
                color: Theme.textPrimary,
                symbolColor: Theme.textSecondary
            ))
        }
        return lines
    }

    // MARK: - Card picture

    private func artSection(method: PaymentMethod) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            CardHeader(title: "카드 그림")
            CardArtPicker(selection: artBinding(method), palette: method.color, inset: 20)
                // 화면 끝까지 넘길 수 있게
                .padding(.horizontal, -20)
        }
    }

    private func artBinding(_ method: PaymentMethod) -> Binding<CardArt> {
        Binding(
            get: { store.paymentMethod(methodID)?.shownArt ?? method.shownArt },
            set: { newValue in
                guard var updated = store.paymentMethod(methodID), updated.shownArt != newValue else { return }
                updated.art = newValue
                withAnimation(Theme.smooth) {
                    store.save(updated)
                }
            }
        )
    }

    // MARK: - Figures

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
