import SwiftUI

/// "오늘 지출 2건"과 오른쪽 끝의 "총 10,900원", 아래에 오늘의 지출 세 줄까지. 이번 달 화면에만 둔다.
/// 한 건뿐이면 바로 아래 줄에 금액이 있으니 합계를 적지 않는다 (날짜별 합계와 같은 규칙).
/// "전체 내역" 단추는 없다. 위의 "내역" 탭과 하는 일이 같다 (사용자가 만든 그림, 2026-12-31).
/// 누르거나 길게 누르면 내역 탭과 똑같이 움직인다 (`LedgerEntryRow`). 새로 적은 줄은 위에서 살짝 내려오며 나타난다.
struct LedgerTodayCard: View {
    private let ledger: MonthLedger
    private let onShowHistory: () -> Void

    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var deleteTarget: LedgerEntry? = nil

    /// 보여 주는 줄 수. 넘으면 "N건 더 보기"로 전체 내역에 간다
    private let rowLimit = 3

    /// - Parameters:
    ///   - ledger: 이번 달 가계부
    ///   - onShowHistory: "N건 더 보기" (내역 탭으로)
    init(ledger: MonthLedger, onShowHistory: @escaping () -> Void) {
        self.ledger = ledger
        self.onShowHistory = onShowHistory
    }

    var body: some View {
        let entries = todayEntries
        VStack(alignment: .leading, spacing: 6) {
            SectionTotalHeader("오늘 지출", count: entries.count, total: entries.reduce(0) { $0 + $1.amount })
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
        .animation(LedgerJustAddedGlow.rowAnimation(isAdding: !store.justAdded.isEmpty), value: entries.map(\.id))
        .shellClosesLocalSheets {
            deleteTarget = nil
        }
    }

    private var rowTransition: AnyTransition { reduceMotion ? .opacity : .dropIn }

    /// 오늘의 지출 (최신순)
    private var todayEntries: [LedgerEntry] {
        ledger.dayEntries(store.today).filter { $0.kind == .expense && !$0.isPending }
    }

    // MARK: Rows

    private func rows(_ entries: [LedgerEntry]) -> some View {
        // 딱 한 건만 숨기느라 버튼을 두지는 않는다
        let limit = entries.count <= rowLimit + 1 ? entries.count : rowLimit
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(entries.prefix(limit))) { entry in
                LedgerEntryRow(entry: entry, deleteTarget: $deleteTarget)
                    .transition(rowTransition)
            }
            if entries.count > limit {
                moreButton(count: entries.count - limit)
            }
        }
    }

    private func moreButton(count: Int) -> some View {
        Button(action: onShowHistory) {
            Text(String(count) + "건 더 보기")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
    }
}
