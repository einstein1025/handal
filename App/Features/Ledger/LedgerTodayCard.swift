import SwiftUI

/// "오늘 쓴 돈"과 그 금액, 오른쪽에 "전체 내역 ›", 아래에 오늘의 지출 세 줄까지. 이번 달 화면에만 둔다.
/// 누르면 고치는 창이 열린다. 새로 적은 줄은 위에서 살짝 내려오며 나타난다.
struct LedgerTodayCard: View {
    private let ledger: MonthLedger
    private let onShowHistory: () -> Void

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title3) private var titleSize: CGFloat = 18

    /// 보여 주는 줄 수. 넘으면 "N건 더 보기"로 전체 내역에 간다
    private let rowLimit = 3
    /// 글자 높이 위아래로 보이지 않게 넓힌 누르는 자리
    private let linkTouchPadding: CGFloat = 13
    /// 방금 적은 줄의 노란 면이 좌우로 더 나가는 길이
    private let glowBleed: CGFloat = 10

    /// - Parameters:
    ///   - ledger: 이번 달 가계부
    ///   - onShowHistory: "전체 내역" (내역 탭으로)
    init(ledger: MonthLedger, onShowHistory: @escaping () -> Void) {
        self.ledger = ledger
        self.onShowHistory = onShowHistory
    }

    var body: some View {
        let entries = todayEntries
        VStack(alignment: .leading, spacing: 6) {
            header(total: entries.reduce(0) { $0 + $1.amount })
            if entries.isEmpty {
                Text("오늘은 아직 쓴 돈이 없어요")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.top, 2)
                    .transition(.opacity)
            } else {
                rows(entries)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reduceMotion ? nil : Motion.settle, value: entries.map(\.id))
    }

    private var rowTransition: AnyTransition { reduceMotion ? .opacity : .dropIn }

    /// 오늘의 지출 (최신순)
    private var todayEntries: [LedgerEntry] {
        ledger.dayEntries(store.today).filter { $0.kind == .expense && !$0.isPending }
    }

    // MARK: Header

    private func header(total: Won) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("오늘 쓴 돈")
                .font(.system(size: titleSize, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .shrinksOnlyIfNeeded(0.85)
                .accessibilityAddTraits(.isHeader)
            if total > 0 {
                AmountText(total, size: 16, weight: .semibold, keepsSize: true)
                    .layoutPriority(1)
            }
            Spacer(minLength: 8)
            historyLink
        }
    }

    private var historyLink: some View {
        Button(action: onShowHistory) {
            HStack(spacing: 2) {
                Text("전체 내역")
                    .font(.subheadline.weight(.medium))
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
            .padding(.vertical, linkTouchPadding)
            .padding(.leading, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
        .fixedSize()
        // 누르는 자리만 넓히고 줄 높이에는 넣지 않는다
        .padding(.vertical, -linkTouchPadding)
        .layoutPriority(2)
    }

    // MARK: Rows

    private func rows(_ entries: [LedgerEntry]) -> some View {
        // 딱 한 건만 숨기느라 버튼을 두지는 않는다
        let limit = entries.count <= rowLimit + 1 ? entries.count : rowLimit
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(entries.prefix(limit))) { entry in
                row(entry)
                    .transition(rowTransition)
            }
            if entries.count > limit {
                moreButton(count: entries.count - limit)
            }
        }
    }

    private func row(_ entry: LedgerEntry) -> some View {
        Button {
            router.present(entry: entry)
        } label: {
            TransactionRow(
                entry: entry,
                category: store.category(entry.categoryID),
                paymentMethod: store.paymentMethod(entry.paymentMethodID)
            )
        }
        .buttonStyle(RowPressButtonStyle())
        .padding(.horizontal, glowBleed)
        .ledgerJustAddedGlow(entry.transactionID)
        .padding(.horizontal, -glowBleed)
    }

    private func moreButton(count: Int) -> some View {
        Button(action: onShowHistory) {
            Text(String(count) + "건 더 보기")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
    }
}
