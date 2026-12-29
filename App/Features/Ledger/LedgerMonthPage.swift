import SwiftUI

/// 한 달의 요약·내역·분석 가운데 한 화면. `LedgerPagePager` 가 셋을 나란히 놓고 옆으로 넘긴다.
/// 화면마다 따로 위아래로 내려 보고, 오가도 보던 자리가 남는다. 다른 달로 가면 새로 만들어져 맨 위부터 보인다.
/// 같은 달, 같은 화면이면 다시 그리지 않게 `.equatable()` 을 붙여 쓴다.
/// 저장소 내용이 바뀌면 알아서 다시 그린다.
struct LedgerMonthPage: View, Equatable {
    private let month: MonthKey
    private let page: LedgerPage
    private let bottomInset: CGFloat
    private let historyScope: LedgerHistoryScope
    private let onScope: (LedgerHistoryScope) -> Void
    private let onShowPage: (LedgerPage) -> Void
    private let onEditBudget: (MonthKey) -> Void
    private let onNavigate: (LedgerDestination) -> Void

    @Environment(\.monthPagerMotion) private var pagerMotion
    @Environment(\.ledgerScrollMemory) private var memory
    /// 처음 자리를 잡았는지. 그 전의 맨 위 자리는 적어 두지 않는다 (적어 둔 자리를 지우지 않게)
    @State private var isPlaced = false

    /// - Parameters:
    ///   - month: 보여 줄 달
    ///   - page: 요약·내역·분석
    ///   - bottomInset: 탭 바에 가리는 높이. 마지막 줄 아래에 그만큼 더 비운다
    ///   - historyScope: 내역에서 고른 조건 (달이나 화면을 바꿔도 유지)
    ///   - onScope: 내역 조건을 바꿨을 때
    ///   - onShowPage: "전체 내역"처럼 옆 화면으로 보낼 때
    ///   - onEditBudget: 예산을 눌렀을 때
    ///   - onNavigate: 상세 화면을 밀어 넣을 때 (카테고리, 고정 지출·수입 관리)
    init(
        month: MonthKey,
        page: LedgerPage,
        bottomInset: CGFloat,
        historyScope: LedgerHistoryScope,
        onScope: @escaping (LedgerHistoryScope) -> Void,
        onShowPage: @escaping (LedgerPage) -> Void,
        onEditBudget: @escaping (MonthKey) -> Void,
        onNavigate: @escaping (LedgerDestination) -> Void
    ) {
        self.month = month
        self.page = page
        self.bottomInset = bottomInset
        self.historyScope = historyScope
        self.onScope = onScope
        self.onShowPage = onShowPage
        self.onEditBudget = onEditBudget
        self.onNavigate = onNavigate
    }

    /// 내역 조건은 내역 화면에만 쓰인다. 조건을 바꿀 때 옆의 요약과 분석까지 다시 그리지 않는다
    nonisolated static func == (lhs: LedgerMonthPage, rhs: LedgerMonthPage) -> Bool {
        guard lhs.month == rhs.month, lhs.page == rhs.page, lhs.bottomInset == rhs.bottomInset else { return false }
        return lhs.page != .history || lhs.historyScope == rhs.historyScope
    }

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView {
                content
                    .padding(.horizontal, Theme.screenPadding + 4)
                    .padding(.top, 14)
                    .padding(.bottom, 32 + bottomInset)
                    .onGeometryChange(for: Double.self) { proxy in
                        LedgerScrollMemory.share(in: proxy)
                    } action: { newValue in
                        if isPlaced {
                            memory?.keep(newValue, of: page, in: month)
                        }
                    }
                    .id(LedgerScrollSpot.whole)
            }
            .contentMargins(.bottom, bottomInset, for: .scrollIndicators)
            .monthPagerTracksScrolling(scrollName, motion: pagerMotion)
            .onAppear {
                place(scroller)
            }
            .onChange(of: topRequests) { _, _ in
                scroll(scroller, to: 0)
            }
            .onDisappear {
                // 굴러가던 중에 사라지면 멈췄다는 소식이 오지 않는다
                pagerMotion?.set(false, for: scrollName)
            }
        }
    }

    private var scrollName: String { "ledger-" + month.id + "-" + String(page.rawValue) }

    /// 맨 위부터 보여 달라고 한 횟수. 내역에만 있다
    private var topRequests: Int {
        guard page == .history, let memory else { return 0 }
        return memory.historyTopRequests
    }

    /// 버렸다가 다시 그린 화면이면 보던 자리로 돌려놓는다. 처음 보는 화면은 맨 위 그대로 둔다
    private func place(_ scroller: ScrollViewProxy) {
        guard !isPlaced else { return }
        let share = memory?.share(of: page, in: month) ?? 0
        guard share > 0 else {
            isPlaced = true
            return
        }
        scroll(scroller, to: share)
        // 처음 놓이는 순간에는 스크롤이 먹지 않을 때가 있어 한 번 더 맞춘다
        Task { @MainActor in
            scroll(scroller, to: share)
            isPlaced = true
        }
    }

    private func scroll(_ scroller: ScrollViewProxy, to share: Double) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            scroller.scrollTo(LedgerScrollSpot.whole, anchor: UnitPoint(x: 0.5, y: share))
        }
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case .summary:
            LedgerSummaryPage(
                month: month,
                onEditBudget: { onEditBudget(month) },
                onShowHistory: {
                    memory?.startHistoryFromTop()
                    onShowPage(.history)
                },
                onManageRecurring: { onNavigate(.recurringRules) }
            )
        case .history:
            LedgerHistoryPage(month: month, scope: historyScope, onScope: onScope)
        case .analysis:
            LedgerAnalysisPage(month: month, onNavigate: onNavigate)
        }
    }
}

/// 스크롤로 찾아갈 곳: 화면의 내용 전체
private enum LedgerScrollSpot: Hashable {
    case whole
}

/// 내역 탭에서 고른 조건. 달을 넘겨도 그대로 남는다.
struct LedgerHistoryScope: Hashable {
    var filter: LedgerHistoryFilter = .all
    /// 이 결제수단으로 쓴 것만 (nil 이면 모두)
    var paymentMethodID: UUID? = nil
}

// MARK: - Empty month

/// 기록이 하나도 없는 달의 안내 (세 화면이 함께 쓴다)
struct LedgerEmptyMonthCard: View {
    let month: MonthKey
    let phase: MonthPhase

    @Environment(AppRouter.self) private var router

    var body: some View {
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
        .frame(maxWidth: .infinity)
    }

    private var title: String {
        switch phase {
        case .current: return "아직 이번 달 기록이 없어요"
        case .past: return DateText.monthShort(month) + "엔 기록이 없어요"
        case .future: return DateText.monthShort(month) + "에 잡힌 지출이 아직 없어요"
        }
    }

    private var message: String {
        switch phase {
        case .current: return "지출을 기록하면 누적 지출과 카테고리를 한눈에 보여 드려요"
        case .past: return "그때 쓴 돈도 지금 기록할 수 있어요"
        case .future: return "구독료나 통신비를 고정 지출로 등록하면 여기에 미리 보여 드려요"
        }
    }

    private var actionTitle: String {
        switch phase {
        case .current: return "첫 지출 기록하기"
        case .past: return DateText.monthShort(month) + "에 기록하기"
        case .future: return "고정 지출 추가하기"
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
