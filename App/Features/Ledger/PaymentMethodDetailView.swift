import SwiftUI

/// 카드 창: 가계부에서 카드를 누르면 올라오는 창 (✕ 로 닫는다).
/// 카드 + 그 달에 쓴 돈·실적 → (꾸미기를 누르면) 무늬와 색 → 달 넘기기 → 비율·지난달 비교·최근 6개월 → 날짜별 내역.
struct PaymentMethodDetailView: View {
    private let methodID: UUID

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var month: MonthKey
    @State private var showsMonthPicker = false
    @State private var showsEditor = false
    @State private var showsStyle = false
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
        #if DEBUG
        .onAppear {
            // 화면 캡처용: "꾸미기"를 누른 모습
            if ScreenshotMode.scene == .cardStyle {
                showsStyle = true
            }
        }
        #endif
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
                .font(.title3.weight(.bold))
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
            GlyphCircleButton("xmark", label: "닫기", diameter: 32) {
                dismiss()
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 14)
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
            VStack(spacing: 14) {
                if let method {
                    overview(method: method, entries: entries)
                    if showsStyle && !method.isCash {
                        stylePicker(method: method)
                            .transition(.opacity)
                    }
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
            }
            LedgerDetailEntriesCard(
                entries: entries,
                showsCategoryName: true,
                showsPaymentName: false,
                emptyMessage: "‹ › 를 눌러 다른 달을 볼 수 있어요",
                onPresent: { sheet in nestedSheet = sheet }
            )
            .id(month)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 32)
        .animation(Motion.settle, value: month)
        .plainCards()
    }

    private var phase: MonthPhase {
        MonthPhase(month: month, today: store.today)
    }

    /// 지난달이나 그 전에 산 할부(2회차부터)가 이 달에 나갔고, 그래서 실적이 쓴 돈보다 적은지
    private func hasEarlierInstallment(_ entries: [LedgerEntry], performance: CardPerformance) -> Bool {
        let leavesOut = entries.contains { entry in
            entry.origin == .installment && !entry.isPending && (entry.installmentRound ?? 1) > 1
        }
        return leavesOut && LedgerCopy.actualTotal(of: entries) > performance.amount
    }

    /// 왼쪽에 카드, 오른쪽에 그 달 금액과 실적. 아주 큰 글자에서는 위아래로 놓는다.
    private func overview(method: PaymentMethod, entries: [LedgerEntry]) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 20))
        return layout {
            VStack(spacing: 4) {
                PaymentCardFace(method: method)
                    .frame(width: method.isCash ? 84 : 108)
                if !method.isCash {
                    styleButton
                }
            }
            VStack(alignment: .leading, spacing: 18) {
                totals(method: method, entries: entries)
                if let performance = cardPerformance(for: method) {
                    LedgerPerformanceBox(
                        performance: performance,
                        phase: phase,
                        leavesOutInstallments: hasEarlierInstallment(entries, performance: performance)
                    )
                }
            }
            .padding(.top, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func totals(method: PaymentMethod, entries: [LedgerEntry]) -> some View {
        let amount = phase == .future ? LedgerCopy.pendingTotal(of: entries) : LedgerCopy.actualTotal(of: entries)
        return VStack(alignment: .leading, spacing: 2) {
            Text(totalsCaption)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
                .shrinksOnlyIfNeeded(0.8)
            AmountText(amount, size: Theme.heroAmountSize, weight: .bold, minimumScale: 0.5)
            Text(kindLine(method))
                .font(.footnote)
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .shrinksOnlyIfNeeded(0.8)
                .padding(.top, 2)
        }
        .accessibilityElement(children: .combine)
    }

    /// "신용카드 · 끝 1234 · 보관됨"
    private func kindLine(_ method: PaymentMethod) -> String {
        var parts = [method.kind.displayName]
        let digits = String(method.lastDigits.filter { $0.isNumber }.suffix(4))
        if method.kind.isCard && !digits.isEmpty {
            parts.append("끝 " + digits)
        }
        if method.isArchived {
            parts.append("보관됨")
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func figures(method: PaymentMethod, entries: [LedgerEntry]) -> some View {
        let actual = LedgerCopy.actualTotal(of: entries)
        let pending = LedgerCopy.pendingTotal(of: entries)
        let bars = LedgerMiniTrendBar.bars(endingAt: month, count: 6) { key in
            trendAmount(in: key)
        }
        let hasTrend = bars.contains { $0.amount > 0 }
        let lines = noteLines(actual: actual, pending: pending)
        if !lines.isEmpty || hasTrend {
            VStack(alignment: .leading, spacing: 20) {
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
                symbol: "chart.pie",
                color: Theme.textPrimary,
                symbolColor: Theme.textSecondary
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

    // MARK: - Card style

    private var styleButton: some View {
        Button {
            withAnimation(Motion.settle) {
                showsStyle.toggle()
            }
        } label: {
            Text(showsStyle ? "다 꾸몄어요" : "꾸미기")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 108, height: 32)
                .background(Theme.elevated, in: Capsule())
                .padding(.vertical, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
        .accessibilityHint("카드의 무늬와 색을 바꿔요")
    }

    /// 고르면 바로 저장되고 위의 카드가 바뀐다
    private func stylePicker(method: PaymentMethod) -> some View {
        CardStylePicker(
            art: artBinding(method),
            color: colorBinding(method),
            name: method.name,
            inset: 20
        )
        // 무늬 줄은 화면 끝까지 넘길 수 있게
        .padding(.horizontal, -20)
    }

    private func artBinding(_ method: PaymentMethod) -> Binding<CardArt> {
        Binding(
            get: { store.paymentMethod(methodID)?.shownArt ?? method.shownArt },
            set: { newValue in
                guard var updated = store.paymentMethod(methodID), updated.shownArt != newValue else { return }
                updated.art = newValue
                store.save(updated)
            }
        )
    }

    private func colorBinding(_ method: PaymentMethod) -> Binding<PaletteColor> {
        Binding(
            get: { store.paymentMethod(methodID)?.color ?? method.color },
            set: { newValue in
                guard var updated = store.paymentMethod(methodID), updated.color != newValue else { return }
                updated.color = newValue
                store.save(updated)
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
        // 비교할 지난달 기록이 없으면 아무 말도 하지 않는다
        guard previousTotal > 0, actual > 0 || baseline > 0 else { return nil }
        let prefix = LedgerCopy.comparisonPrefix(of: month, phase: currentPhase)
        let sameText = LedgerCopy.sameAmountText(of: month, phase: currentPhase, verb: "썼어요")
        return LedgerComparisonLine.spending(difference: actual - baseline, prefix: prefix, sameText: sameText)
    }
}
