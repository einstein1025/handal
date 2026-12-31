import SwiftUI

// MARK: - Installments

/// 이번 달 할부: 그 달에 회차가 있는 할부. "에어팟 1/3회차", 회차 칸 막대, 남은 금액과 끝나는 달.
/// 누르면 할부 내역, 길게 누르면 "남은 할부 한 번에 갚기" (확인 후).
struct LedgerInstallmentCard: View {
    private let month: MonthKey
    private let summaries: [InstallmentSummary]

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @State private var payoffTarget: InstallmentSummary? = nil

    init(month: MonthKey, summaries: [InstallmentSummary]) {
        self.month = month
        self.summaries = summaries
    }

    var body: some View {
        if !summaries.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionTotalHeader(title, count: summaries.count, total: monthTotal)
                    .padding(.bottom, 6)
                ForEach(Array(summaries.enumerated()), id: \.element.id) { index, summary in
                    row(summary, order: index)
                }
            }
            .shellClosesLocalSheets {
                payoffTarget = nil
            }
        }
    }

    private var title: String {
        month == store.currentMonth ? "이번 달 할부" : DateText.monthShort(month) + " 할부"
    }

    private var monthTotal: Won {
        summaries.reduce(0) { $0 + $1.monthAmount }
    }

    private func payoffBinding(for summary: InstallmentSummary) -> Binding<Bool> {
        Binding(
            get: { payoffTarget?.id == summary.id },
            set: { isPresented in
                if !isPresented && payoffTarget?.id == summary.id { payoffTarget = nil }
            }
        )
    }

    private func payoffMessage(_ summary: InstallmentSummary) -> String {
        let monthName = DateText.monthShort(month)
        let head: String = "남은 " + String(summary.remainingRounds) + "회차, " + WonFormat.full(summary.remainingAmount)
        let tail: String = "이 " + monthName + " 회차에 함께 나가요. 바로 되돌릴 수도 있어요"
        return head + tail
    }

    /// - Parameter order: 몇 번째 줄인지. 막대가 위에서부터 차례로 차오른다
    private func row(_ summary: InstallmentSummary, order: Int) -> some View {
        let category = store.category(summary.categoryID)
        let title = LedgerCopy.title(summary.title, category: category, kind: .expense)
        let isPending = summary.portion.day > store.today
        let canPayOff = !summary.isPaidOff && summary.remainingRounds > 0 && month >= store.currentMonth
        return Button {
            router.present(.transaction(.edit(id: summary.transactionID)))
        } label: {
            HStack(alignment: .top, spacing: 12) {
                LedgerIcon(title: summary.title, category: category, kind: .expense, isUpcoming: isPending)
                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(title)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(2)
                            .truncationMode(.tail)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(verbatim: roundText(summary))
                            .font(.footnote)
                            .monospacedDigit()
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                            .fixedSize()
                        Spacer(minLength: 8)
                        AmountText(
                            summary.monthAmount,
                            kind: .expense,
                            showsSign: true,
                            size: Theme.rowAmountSize,
                            weight: .regular,
                            isPending: isPending,
                            keepsSize: true
                        )
                            .layoutPriority(1)
                    }
                    steps(summary, isPending: isPending, order: order)
                    Text(verbatim: detailText(summary))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(summary.isLastRound ? Theme.successText : Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 10)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(RowPressButtonStyle())
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contextMenu {
            Button {
                router.present(.transaction(.edit(id: summary.transactionID)))
            } label: {
                Label("할부 내역 보기", systemImage: "doc.text")
            }
            if canPayOff {
                Button {
                    payoffTarget = summary
                } label: {
                    Label("남은 할부 한 번에 갚기", systemImage: "checkmark.circle")
                }
            }
            if summary.isPaidOff {
                Button {
                    store.cancelInstallmentPayoff(summary.transactionID)
                    Haptics.success()
                    store.showToast("한 번에 갚기를 취소했어요", systemImage: "arrow.uturn.backward")
                } label: {
                    Label("한 번에 갚기 취소", systemImage: "arrow.uturn.backward")
                }
            }
        }
        .confirmationDialog(
            "남은 할부를 한 번에 갚을까요?",
            isPresented: payoffBinding(for: summary),
            titleVisibility: .visible
        ) {
            Button("한 번에 갚기") {
                store.payOffInstallment(summary.transactionID, in: month)
                Haptics.success()
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text(payoffMessage(summary))
        }
    }

    /// 회차 칸 막대. 처음 보일 때 한 번 차오른다
    private func steps(_ summary: InstallmentSummary, isPending: Bool, order: Int) -> some View {
        let completed = completedRounds(summary, isPending: isPending)
        let delay: Double = 0.15 + 0.06 * Double(min(order, 5))
        return GrowingIn(delay: delay) { grown in
            RoundStepsBar(
                total: summary.totalRounds,
                completed: completed,
                tint: Theme.barFill,
                trackColor: Theme.barTrack,
                height: 5,
                grown: grown
            )
        }
    }

    /// "1/3회차"
    private func roundText(_ summary: InstallmentSummary) -> String {
        String(summary.round) + "/" + String(summary.totalRounds) + "회차"
    }

    /// 이미 나간 회차 수. 이번 달 회차가 아직 예정이면 그 칸은 비워 둔다.
    private func completedRounds(_ summary: InstallmentSummary, isPending: Bool) -> Int {
        if isPending {
            return max(summary.round - 1, 0)
        }
        if summary.portion.isPayoff || summary.isLastRound {
            return summary.totalRounds
        }
        return summary.round
    }

    /// "남은 금액 239,332원 · 2027년 2월에 끝나요"
    private func detailText(_ summary: InstallmentSummary) -> String {
        if summary.portion.isPayoff {
            return "이 회차에 남은 할부를 모두 갚아요"
        }
        if summary.isLastRound {
            return "마지막 회차예요. 할부가 끝나요"
        }
        let endText = DateText.monthTitle(summary.endMonth, hidingYear: store.currentMonth.year)
        return "남은 금액 " + WonFormat.full(summary.remainingAmount) + " · " + endText + "에 끝나요"
    }
}
