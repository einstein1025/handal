import SwiftUI

/// 가계부 한 달 화면 (SPEC 8.3 순서). 달마다 따로 위아래로 내려 본다.
/// 같은 달이고 필터가 그대로면 다시 그리지 않게 `.equatable()` 을 붙여 쓴다.
/// 저장소 내용이 바뀌면 알아서 다시 그린다.
struct LedgerMonthPage: View, Equatable {
    private let month: MonthKey
    private let bottomInset: CGFloat
    private let historyFilter: LedgerHistoryFilter
    private let onFilter: (LedgerHistoryFilter) -> Void
    private let onEditBudget: (MonthKey) -> Void
    private let onNavigate: (LedgerDestination) -> Void

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.monthPagerMotion) private var pagerMotion

    /// - Parameters:
    ///   - month: 보여 줄 달
    ///   - bottomInset: 탭 바에 가리는 높이. 마지막 줄 아래에 그만큼 더 비운다
    ///   - historyFilter: 내역 필터 (달을 바꿔도 유지)
    ///   - onFilter: 내역 필터를 바꿨을 때
    ///   - onEditBudget: 예산 "수정"을 눌렀을 때
    ///   - onNavigate: 카드 안 링크로 상세 화면을 밀어 넣을 때 (고정 지출·수입 "관리" 등)
    init(
        month: MonthKey,
        bottomInset: CGFloat,
        historyFilter: LedgerHistoryFilter,
        onFilter: @escaping (LedgerHistoryFilter) -> Void,
        onEditBudget: @escaping (MonthKey) -> Void,
        onNavigate: @escaping (LedgerDestination) -> Void
    ) {
        self.month = month
        self.bottomInset = bottomInset
        self.historyFilter = historyFilter
        self.onFilter = onFilter
        self.onEditBudget = onEditBudget
        self.onNavigate = onNavigate
    }

    nonisolated static func == (lhs: LedgerMonthPage, rhs: LedgerMonthPage) -> Bool {
        lhs.month == rhs.month && lhs.bottomInset == rhs.bottomInset && lhs.historyFilter == rhs.historyFilter
    }

    var body: some View {
        ScrollView {
            sections
                .padding(.horizontal, Theme.screenPadding + 4)
                .padding(.top, 8)
                .padding(.bottom, 32 + bottomInset)
        }
        .contentMargins(.bottom, bottomInset, for: .scrollIndicators)
        .monthPagerTracksScrolling("ledger-" + month.id, motion: pagerMotion)
    }

    private var sections: some View {
        let ledger = store.ledger(for: month)
        let status = store.budgetStatus(for: month)
        let insights = store.insights(for: month)

        return VStack(spacing: Theme.sectionSpacing) {
            LedgerSpendingSection(ledger: ledger, insights: insights)
            LedgerBudgetSection(
                status: status,
                isMonthOverride: store.settings.hasOverride(for: month),
                onEdit: { onEditBudget(month) }
            )
            if ledger.isEmpty {
                emptyMonthCard(phase: ledger.phase)
            } else {
                analysisCards(ledger: ledger, status: status)
            }
        }
        .plainCards()
    }

    private var filterBinding: Binding<LedgerHistoryFilter> {
        Binding(get: { historyFilter }, set: { newValue in onFilter(newValue) })
    }

    // MARK: - Cards

    /// 결제수단 카드와 예산은 소비 흐름보다 먼저 보여 준다 (사용자 요청 2026-12-07, 2026-12-26). 인사이트 카드는 뺐다.
    @ViewBuilder
    private func analysisCards(ledger: MonthLedger, status: BudgetStatus) -> some View {
        if ledger.phase != .future {
            LedgerFlowChartCard(ledger: ledger, previous: store.ledger(for: month.previous), budget: status.budget)
        }
        LedgerCategoryCard(ledger: ledger)
        LedgerInstallmentCard(month: month, summaries: store.installmentSummaries(in: month))
        LedgerRecurringCard(month: month, items: store.recurringEntries(in: month)) {
            onNavigate(.recurringRules)
        }
        LedgerTrendChartCard(month: month)
        LedgerHistoryCard(ledger: ledger, filter: filterBinding)
    }

    private func emptyMonthCard(phase: MonthPhase) -> some View {
        let monthName = DateText.monthShort(month)
        let title: String
        let message: String
        let actionTitle: String
        switch phase {
        case .current:
            title = "아직 이번 달 기록이 없어요"
            message = "지출을 기록하면 소비 흐름과 카테고리를 한눈에 보여 드려요"
            actionTitle = "첫 지출 기록하기"
        case .past:
            title = monthName + "엔 기록이 없어요"
            message = "그때 쓴 돈도 지금 기록할 수 있어요"
            actionTitle = monthName + "에 기록하기"
        case .future:
            title = monthName + "에 잡힌 지출이 아직 없어요"
            message = "구독료나 통신비를 고정 지출로 등록하면 여기에 미리 보여 드려요"
            actionTitle = "고정 지출 추가하기"
        }
        return Card {
            EmptyStateView(
                symbol: phase == .future ? "calendar.badge.clock" : "square.and.pencil",
                title: title,
                message: message,
                actionTitle: actionTitle
            ) {
                if phase == .future {
                    router.present(.recurring(.create(kind: .expense)))
                } else {
                    router.quickAdd(.expense, now: Date())
                }
            }
        }
    }
}

// MARK: - Copy helpers

/// 가계부 화면들이 함께 쓰는 문구 도우미
enum LedgerCopy {
    /// 내역 제목: 입력한 내용 → 카테고리 이름 → "지출"/"수입"
    static func title(_ rawTitle: String, category: LedgerCategory?, kind: TransactionKind) -> String {
        let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if let name = category?.name.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            return name
        }
        return kind.displayName
    }

    /// 카테고리 이름 (없으면 "미분류")
    static func categoryName(_ category: LedgerCategory?) -> String {
        guard let name = category?.name.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
            return "미분류"
        }
        return name
    }

    /// 결제수단 이름 (없으면 종류 이름, 결제수단이 없으면 "결제수단 없음")
    static func methodName(_ method: PaymentMethod?) -> String {
        guard let method else { return "결제수단 없음" }
        let trimmed = method.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? method.kind.displayName : trimmed
    }

    /// 비교 대상 달의 이름: 이번 달 화면이면 "지난달", 다른 달이면 그 전 달 이름("10월")
    static func previousMonthName(of month: MonthKey, phase: MonthPhase) -> String {
        phase == .current ? "지난달" : DateText.monthShort(month.previous)
    }

    /// 비교 문장 앞부분: 이번 달 "지난달 이맘때보다", 지난 달 "10월보다"
    static func comparisonPrefix(of month: MonthKey, phase: MonthPhase) -> String {
        phase == .current ? "지난달 이맘때보다" : DateText.monthShort(month.previous) + "보다"
    }

    /// 같을 때 문장: "지난달 이맘때와 똑같이 썼어요" / "10월과 똑같이 들어왔어요"
    static func sameAmountText(of month: MonthKey, phase: MonthPhase, verb: String) -> String {
        let base = phase == .current ? "지난달 이맘때와" : DateText.monthShort(month.previous) + "과"
        return base + " 똑같이 " + verb
    }

    /// 실제(예정 제외) 금액 합계
    static func actualTotal(of entries: [LedgerEntry]) -> Won {
        entries.reduce(0) { partial, entry in
            entry.isPending ? partial : partial + entry.amount
        }
    }

    /// 예정 금액 합계
    static func pendingTotal(of entries: [LedgerEntry]) -> Won {
        entries.reduce(0) { partial, entry in
            entry.isPending ? partial + entry.amount : partial
        }
    }

    /// 1일 ~ day 일(포함) 실제 금액 합계
    static func actualTotal(of entries: [LedgerEntry], throughDay day: Int) -> Won {
        entries.reduce(0) { partial, entry in
            (entry.isPending || entry.day.day > day) ? partial : partial + entry.amount
        }
    }
}

// MARK: - Comparison line

/// "지난달보다 48,000원 덜 썼어요" 같은 안내 문장. 길면 여러 줄로 내려간다.
/// - `init(text:)`: 문장 전체를 한 색으로.
/// - `init(leading:highlight:trailing:)`: 금액 부분만 굵게 색을 입히고 나머지는 보조 글자색 (토스 느낌).
///   작은 글자에서도 읽히도록 색은 굵은 금액과 아이콘에만 쓴다.
struct LedgerComparisonLine: View {
    private let leading: String
    private let highlight: String?
    private let trailing: String
    private let symbol: String?
    private let color: Color
    private let symbolColor: Color?
    /// 여러 줄을 세로로 놓을 때 아이콘 칸의 폭 (글자가 같은 자리에서 시작한다). nil 이면 아이콘 크기 그대로
    private var symbolColumn: CGFloat? = nil

    /// 화면에 보이는 문장 그대로
    var fullText: String { leading + (highlight ?? "") + trailing }

    /// 문장 전체를 color 로
    init(text: String, symbol: String? = nil, color: Color = Theme.textSecondary) {
        self.leading = text
        self.highlight = nil
        self.trailing = ""
        self.symbol = symbol
        self.color = color
        self.symbolColor = nil
    }

    /// leading + highlight(굵게, color) + trailing. 아이콘은 symbolColor (없으면 color).
    init(leading: String, highlight: String, trailing: String, symbol: String? = nil, color: Color, symbolColor: Color? = nil) {
        self.leading = leading
        self.highlight = highlight
        self.trailing = trailing
        self.symbol = symbol
        self.color = color
        self.symbolColor = symbolColor
    }

    /// difference = 이번 - 기준 (음수 = 덜 씀). 덜 쓰면 초록, 더 쓰면 빨강.
    static func spending(difference: Won, prefix: String, sameText: String) -> LedgerComparisonLine {
        if difference < 0 {
            return LedgerComparisonLine(
                leading: prefix + " ",
                highlight: WonFormat.full(-difference),
                trailing: " 덜 썼어요",
                symbol: "arrow.down",
                color: Theme.successText
            )
        }
        if difference > 0 {
            return LedgerComparisonLine(
                leading: prefix + " ",
                highlight: WonFormat.full(difference),
                trailing: " 더 썼어요",
                symbol: "arrow.up",
                // 작은 글자(15pt 굵게)라 대비가 충분한 dangerText 를 쓴다 (successText 와 짝)
                color: Theme.dangerText
            )
        }
        return LedgerComparisonLine(text: sameText, symbol: "equal", color: Theme.textSecondary)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: symbolColumn == nil ? 5 : 8) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(symbolColor ?? color)
                    .frame(width: symbolColumn)
                    .accessibilityHidden(true)
            }
            Text(styledText)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(highlight == nil ? color : Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 아이콘을 같은 폭의 칸에 넣은 줄
    func withSymbolColumn(_ width: CGFloat) -> LedgerComparisonLine {
        var copy = self
        copy.symbolColumn = width
        return copy
    }

    /// 금액 부분에만 굵기·색을 준 문장
    private var styledText: AttributedString {
        var result = AttributedString(leading)
        if let highlight {
            var amount = AttributedString(highlight)
            let amountColor: Color = color
            let amountFont: Font = Font.subheadline.weight(.bold).monospacedDigit()
            amount.foregroundColor = amountColor
            amount.font = amountFont
            result.append(amount)
            result.append(AttributedString(trailing))
        }
        return result
    }
}
