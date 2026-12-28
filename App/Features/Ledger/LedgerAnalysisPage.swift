import SwiftUI

/// 가계부 "분석": 카테고리별 지출 → 누적 지출 → 이번 달 할부 → 월별 지출 (사용자가 준 시안 v4.3, 2026-12-29).
/// 흰 바탕에 상자 없이 놓고 구역 사이에 얇은 선만 긋는다. 보여 줄 것이 없는 구역은 선까지 통째로 빠진다.
struct LedgerAnalysisPage: View {
    private let month: MonthKey
    private let onNavigate: (LedgerDestination) -> Void

    @Environment(AppStore.self) private var store
    @State private var showsCompare = false
    /// 비교 창에서 고른 카테고리. 창이 다 내려간 뒤에 연다
    @State private var pendingDestination: LedgerDestination? = nil

    /// - Parameters:
    ///   - month: 보여 줄 달
    ///   - onNavigate: 카테고리 내역을 밀어 넣을 때
    init(month: MonthKey, onNavigate: @escaping (LedgerDestination) -> Void) {
        self.month = month
        self.onNavigate = onNavigate
    }

    var body: some View {
        let content = LedgerAnalysisContent(month: month, store: store)
        VStack(alignment: .leading, spacing: 0) {
            if content.sections.isEmpty {
                LedgerEmptyMonthCard(month: month, phase: content.ledger.phase)
            } else {
                ForEach(content.sections) { section in
                    if section != content.sections.first {
                        InsetHairline()
                            .padding(.vertical, 24)
                    }
                    sectionView(section, content: content)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .plainCards()
        .sheet(isPresented: $showsCompare, onDismiss: { openPending() }) {
            LedgerCategoryCompareView(month: month) { categoryID in
                pendingDestination = LedgerDestination.category(categoryID: categoryID, kind: .expense, month: month)
                showsCompare = false
            }
            .shellSecurityCurtain()
        }
        .shellClosesLocalSheets {
            pendingDestination = nil
            showsCompare = false
        }
    }

    @ViewBuilder
    private func sectionView(_ section: LedgerAnalysisSection, content: LedgerAnalysisContent) -> some View {
        switch section {
        case .category:
            LedgerCategorySection(
                month: month,
                phase: content.ledger.phase,
                breakdown: content.breakdown,
                onNavigate: onNavigate,
                onCompare: { showsCompare = true }
            )
        case .flow:
            LedgerFlowChartCard(ledger: content.ledger, previous: content.previous, budget: content.budget)
        case .installments:
            LedgerInstallmentCard(month: month, summaries: content.installments)
        case .trend:
            LedgerTrendChartCard(model: content.trend)
        }
    }

    private func openPending() {
        guard let destination = pendingDestination else { return }
        pendingDestination = nil
        onNavigate(destination)
    }
}

// MARK: - Content

private enum LedgerAnalysisSection: Int, Identifiable {
    case category
    case flow
    case installments
    case trend

    var id: Int { rawValue }
}

/// 분석 화면이 보여 줄 값과 구역. 구역 사이의 선을 알맞게 그으려고 무엇이 보일지 먼저 정한다.
private struct LedgerAnalysisContent {
    let ledger: MonthLedger
    let previous: MonthLedger
    let budget: Won
    let breakdown: LedgerCategoryBreakdown
    let installments: [InstallmentSummary]
    let trend: LedgerTrendModel
    let sections: [LedgerAnalysisSection]

    @MainActor
    init(month: MonthKey, store: AppStore) {
        let ledger = store.ledger(for: month)
        let previous = store.ledger(for: month.previous)
        let breakdown = LedgerCategoryBreakdown(
            current: ledger,
            previous: previous,
            comparisons: store.categoryComparisons(for: month),
            category: { store.category($0) }
        )
        let installments = store.installmentSummaries(in: month)
        let trend = LedgerTrendModel(
            totals: store.monthlyTrend(endingAt: month, count: 6),
            focused: month,
            currentMonth: store.currentMonth
        )

        var sections: [LedgerAnalysisSection] = []
        if !ledger.isEmpty {
            if !breakdown.slices.isEmpty { sections.append(.category) }
            // 다음 달 이후는 쌓인 지출이 없다
            if ledger.phase != .future { sections.append(.flow) }
            if !installments.isEmpty { sections.append(.installments) }
            if trend.hasData { sections.append(.trend) }
        }

        self.ledger = ledger
        self.previous = previous
        self.budget = store.budgetStatus(for: month).budget
        self.breakdown = breakdown
        self.installments = installments
        self.trend = trend
        self.sections = sections
    }
}
