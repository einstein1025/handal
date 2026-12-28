import SwiftUI

// MARK: - Section

/// 결제수단별 지출: 카드 그림, 이름과 비율, 금액, 그 아래 가는 막대 (사용자가 준 시안 v4.3, 2026-12-29).
///
/// - 많이 쓴 순으로 넷까지. 다섯 곳이 넘으면 세 곳 + "그 외 N곳" (누르면 그 자리에서 펼친다).
/// - 실적 목표가 있는 카드는 안 썼어도 나온다. 누르면 카드 창(`AppSheet.paymentMethod`).
/// - 다음 달 이후는 미리 잡힌 지출로 나눠 본다. 이번 달이면 아래에 앞으로 나가고 들어올 돈을 작게 적는다.
struct LedgerSpendingSection: View {
    private let ledger: MonthLedger
    private let onShowHistory: (() -> Void)?

    @Environment(AppStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsAllCards = false

    /// 접었을 때 보여 주는 줄 수
    private let rowLimit = 4

    /// - Parameters:
    ///   - ledger: 그 달 가계부
    ///   - onShowHistory: 제목 오른쪽의 "전체 내역". nil 이면 두지 않는다
    init(ledger: MonthLedger, onShowHistory: (() -> Void)? = nil) {
        self.ledger = ledger
        self.onShowHistory = onShowHistory
    }

    private var isFuture: Bool { ledger.phase == .future }
    private var rowTransition: AnyTransition { reduceMotion ? .opacity : .dropIn }

    var body: some View {
        let shares = self.shares
        let notes = self.notes
        VStack(alignment: .leading, spacing: 0) {
            CardHeader(
                title: isFuture ? "결제수단별 예정 지출" : "결제수단별 지출",
                actionTitle: onShowHistory == nil ? nil : "전체 내역",
                action: onShowHistory
            )
            if shares.isEmpty {
                Text("아직 쓴 돈이 없어요")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.top, 8)
            } else {
                rows(shares)
                    .padding(.top, 8)
            }
            if !notes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(notes, id: \.self) { note in
                        Text(note)
                            .font(.footnote)
                            .monospacedDigit()
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Rows

    private func rows(_ shares: [LedgerCardShare]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(shares.enumerated()), id: \.element.id) { index, share in
                // 막대가 위에서부터 조금씩 늦게 차오른다
                button(share, delay: Double(min(index, 6)) * 0.05)
                    .transition(rowTransition)
            }
        }
    }

    @ViewBuilder
    private func button(_ share: LedgerCardShare, delay: Double) -> some View {
        switch share.role {
        case .method(let method):
            Button {
                Haptics.selection()
                router.present(.paymentMethod(id: method.id, month: ledger.month))
            } label: {
                LedgerMethodRow(share: share, delay: delay)
            }
            .buttonStyle(RowPressButtonStyle())
            .accessibilityLabel(share.spokenText)
            .accessibilityHint("두 번 탭하면 카드 창을 열어요")
        case .noMethod:
            LedgerMethodRow(share: share, delay: delay)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(share.spokenText)
        case .others, .collapse:
            Button {
                withAnimation(Motion.settle) {
                    showsAllCards.toggle()
                }
            } label: {
                LedgerMethodRow(share: share, delay: delay)
            }
            .buttonStyle(RowPressButtonStyle())
            .accessibilityLabel(share.spokenText)
        }
    }

    private var shares: [LedgerCardShare] {
        var list = usedShares
        if list.isEmpty {
            // 아직 쓴 돈이 없는 달에는 가진 카드를 그대로 보여 준다
            list = store.activePaymentMethods.map { method in
                LedgerCardShare(id: method.id.uuidString, role: .method(method), name: LedgerCopy.methodName(method), amount: 0, share: 0)
            }
        }
        return LedgerCardShare.fitting(list, limit: rowLimit, showsAll: showsAllCards)
    }

    /// 이 달에 쓴 결제수단 (많이 쓴 순) + 실적 목표가 있는데 아직 안 쓴 카드.
    /// 다음 달 이후는 미리 잡힌 지출로 나눠 본다.
    private var usedShares: [LedgerCardShare] {
        let totals = isFuture ? ledger.paymentMethodTotals(includePending: true) : ledger.expenseByPaymentMethod
        var list: [LedgerCardShare] = []
        var seen = Set<UUID>()
        for total in totals where total.amount > 0 {
            let method = store.paymentMethod(total.paymentMethodID)
            if let id = total.paymentMethodID {
                seen.insert(id)
            }
            list.append(LedgerCardShare(
                id: total.id,
                role: method.map { LedgerCardShare.Role.method($0) } ?? .noMethod,
                name: LedgerCopy.methodName(method),
                amount: total.amount,
                share: total.share
            ))
        }
        for method in store.activeCards where (method.monthlyTarget ?? 0) > 0 && !seen.contains(method.id) {
            list.append(LedgerCardShare(
                id: method.id.uuidString,
                role: .method(method),
                name: LedgerCopy.methodName(method),
                amount: 0,
                share: 0
            ))
        }
        return list
    }

    // MARK: Notes

    private var notes: [String] {
        [pendingExpenseNote, pendingIncomeNote].compactMap { $0 }
    }

    /// 이번 달에 아직 나가지 않은 지출 (예정): "앞으로 17,000원이 더 나갈 예정이에요"
    private var pendingExpenseNote: String? {
        guard ledger.phase == .current, ledger.pendingExpenseTotal > 0 else { return nil }
        return "앞으로 " + WonFormat.full(ledger.pendingExpenseTotal) + "이 더 나갈 예정이에요"
    }

    /// "10일에 알바비 420,000원이 들어올 예정이에요"
    private var pendingIncomeNote: String? {
        guard ledger.phase != .past else { return nil }
        let upcoming = ledger.entries
            .filter { $0.kind == .income && $0.isPending }
            .sorted { $0.date < $1.date }
        guard let first = upcoming.first else { return nil }
        let name = LedgerCopy.title(first.title, category: store.category(first.categoryID), kind: .income)
        let others: String = upcoming.count > 1 ? " 외 " + String(upcoming.count - 1) + "건" : ""
        let head: String = String(first.day.day) + "일에 " + name + " " + WonFormat.full(first.amount)
        return head + others + "이 들어올 예정이에요"
    }
}

// MARK: - Card share

/// 결제수단 한 곳에서 쓴 돈
struct LedgerCardShare: Identifiable {
    enum Role {
        case method(PaymentMethod)
        /// 결제수단 없이 적은 지출
        case noMethod
        /// 자리가 모자라 묶은 "그 외 N곳" (누르면 펼친다)
        case others(count: Int)
        /// 펼친 뒤 맨 끝의 "접기"
        case collapse
    }

    let id: String
    let role: Role
    let name: String
    let amount: Won
    /// 그 달 지출에서 차지하는 비율 0...1
    let share: Double

    /// limit 곳이 넘으면 앞의 limit - 1 곳 + "그 외 N곳", 펼쳤으면 전부 + "접기".
    static func fitting(_ shares: [LedgerCardShare], limit: Int, showsAll: Bool) -> [LedgerCardShare] {
        guard shares.count > limit, limit > 1 else { return shares }
        if showsAll {
            return shares + [LedgerCardShare(id: "more", role: .collapse, name: "접기", amount: 0, share: 0)]
        }
        let shown = shares.prefix(limit - 1)
        let rest = shares.dropFirst(limit - 1)
        let others = LedgerCardShare(
            id: "more",
            role: .others(count: rest.count),
            name: "그 외 " + String(rest.count) + "곳",
            amount: rest.reduce(0) { $0 + $1.amount },
            share: rest.reduce(0) { $0 + $1.share }
        )
        return Array(shown) + [others]
    }

    var spokenText: String {
        if case .collapse = role { return "카드 접기" }
        var parts = [name]
        if case .method(let method) = role, method.isArchived {
            parts.append("보관됨")
        }
        parts.append(WonFormat.full(amount))
        if share > 0 {
            parts.append("지출의 " + LedgerPercent.text(share))
        }
        return parts.joined(separator: ", ")
    }
}

/// 비율을 소수 첫째 자리까지 적는다: 0.4853 → "48.5%", 0.5 → "50%"
enum LedgerPercent {
    static func text(_ ratio: Double) -> String {
        guard ratio.isFinite else { return "0%" }
        let tenths = Int((min(max(ratio, 0), 1_000_000) * 1_000).rounded())
        let whole = WonFormat.number(tenths / 10)
        let rest = tenths % 10
        return rest == 0 ? whole + "%" : whole + "." + String(rest) + "%"
    }
}

// MARK: - Row

/// 카드 그림, 이름과 비율, 금액, 아래에 가는 막대
private struct LedgerMethodRow: View {
    let share: LedgerCardShare
    /// 막대가 차오르기 시작할 때까지 기다리는 시간
    let delay: Double

    private var isCollapse: Bool {
        if case .collapse = share.role { return true }
        return false
    }

    var body: some View {
        HStack(spacing: 12) {
            LedgerMethodMark(role: share.role)
                .frame(width: Theme.rowIconSize, height: Theme.rowIconSize)
            if isCollapse {
                Text(share.name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    figures
                    LedgerShareBar(share: share.share, delay: delay)
                }
            }
        }
        .padding(.vertical, 8)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }

    private var figures: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(share.name)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            if share.share > 0 {
                Text(LedgerPercent.text(share.share))
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            Spacer(minLength: 8)
            AmountText(share.amount, size: 16, weight: .semibold, keepsSize: true)
                .layoutPriority(1)
        }
    }
}

/// 줄 맨 앞의 그림: 사용자가 꾸민 카드 그대로, 현금은 지폐. 결제수단이 아닌 줄은 숫자나 화살표.
private struct LedgerMethodMark: View {
    let role: LedgerCardShare.Role

    var body: some View {
        mark
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.textSecondary)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var mark: some View {
        switch role {
        case .method(let method):
            if method.isCash {
                PaymentCardFace(method: method)
                    .frame(width: 27)
            } else {
                PaymentMethodIcon(method: method, size: 32)
            }
        case .noMethod:
            PaymentMethodIcon(method: nil, size: 32)
        case .others(let count):
            Text(verbatim: "+" + String(count))
        case .collapse:
            Image(systemName: "chevron.up")
        }
    }
}

// MARK: - Bar

/// 그 달 지출 가운데 얼마인지를 보여 주는 가는 막대
private struct LedgerShareBar: View {
    let share: Double
    let delay: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GrowingIn(delay: delay) { grown in
            Capsule()
                .fill(Theme.barTrack)
                .overlay {
                    LedgerShareFill(share: share * grown)
                        .fill(Theme.barFill)
                }
        }
        .frame(height: 4.5)
        .animation(reduceMotion ? nil : Motion.grow, value: share)
    }
}

/// 왼쪽 끝에서 share 만큼 찬 둥근 막대. 아주 적어도 점으로는 보인다.
private struct LedgerShareFill: Shape {
    var share: Double

    var animatableData: Double {
        get { share }
        set { share = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard share > 0 else { return Path() }
        let width = min(max(rect.width * CGFloat(share), rect.height), rect.width)
        let bar = CGRect(x: rect.minX, y: rect.minY, width: width, height: rect.height)
        return Path(roundedRect: bar, cornerRadius: rect.height / 2)
    }
}
