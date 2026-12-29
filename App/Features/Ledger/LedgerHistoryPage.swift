import SwiftUI

/// 가계부 "내역" 탭의 한 달 (사용자가 준 시안 v4.3, 2026-12-29).
/// 위: 전체·지출·수입 칩 + 결제수단으로 골라 보는 단추. 아래: "예정" 묶음과 날짜별 줄 (`LedgerEntryList`).
/// 날짜 옆의 합계도 고른 조건에 맞는 줄만 더한다.
/// 고른 조건은 바깥(`LedgerScreen`)이 갖고 있어 달을 넘겨도 그대로다. 스크롤은 `LedgerMonthPage` 가 맡는다.
struct LedgerHistoryPage: View {
    private let month: MonthKey
    private let scope: LedgerHistoryScope
    private let onScope: (LedgerHistoryScope) -> Void

    @Environment(AppStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - month: 보여 줄 달
    ///   - scope: 고른 조건 (전체·지출·수입, 결제수단)
    ///   - onScope: 조건을 바꿨을 때
    init(month: MonthKey, scope: LedgerHistoryScope, onScope: @escaping (LedgerHistoryScope) -> Void) {
        self.month = month
        self.scope = scope
        self.onScope = onScope
    }

    var body: some View {
        let ledger = store.ledger(for: month)
        if ledger.isEmpty {
            LedgerEmptyMonthCard(month: month, phase: ledger.phase)
        } else {
            content(ledger)
        }
    }

    private func content(_ ledger: MonthLedger) -> some View {
        // 고른 결제수단이 그사이 지워졌으면 고르지 않은 것으로 본다
        let method = store.paymentMethod(scope.paymentMethodID)
        let pool: [LedgerEntry] = entries(of: ledger, method: method)
        let shown: [LedgerEntry] = entries(pool, matching: scope.filter)
        return VStack(alignment: .leading, spacing: 0) {
            filterBar(pool: pool, method: method, choices: methodChoices(in: ledger))
            if let method {
                methodChip(method)
                    .transition(reduceMotion ? AnyTransition.opacity : AnyTransition.dropIn)
            }
            results(shown, method: method)
                // 조건을 바꾸면 목록이 통째로 부드럽게 바뀐다 (줄이 하나하나 오르내리지 않게)
                .id(LedgerHistoryScope(filter: scope.filter, paymentMethodID: method?.id))
                .transition(.opacity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Entries

    private func entries(of ledger: MonthLedger, method: PaymentMethod?) -> [LedgerEntry] {
        guard let method else { return ledger.entries }
        return ledger.paymentMethodEntries(method.id)
    }

    private func entries(_ pool: [LedgerEntry], matching filter: LedgerHistoryFilter) -> [LedgerEntry] {
        guard let kind = filter.kind else { return pool }
        return pool.filter { $0.kind == kind }
    }

    /// 고를 수 있는 결제수단: 지금 쓰는 것 + 보관했지만 이 달에 쓴 적이 있는 것
    private func methodChoices(in ledger: MonthLedger) -> [PaymentMethod] {
        let used = Set(ledger.entries.compactMap { $0.paymentMethodID })
        return store.allPaymentMethods.filter { method in
            !method.isArchived || used.contains(method.id) || method.id == scope.paymentMethodID
        }
    }

    private func update(_ change: (inout LedgerHistoryScope) -> Void) {
        var next = scope
        change(&next)
        guard next != scope else { return }
        withAnimation(Motion.settle) {
            onScope(next)
        }
    }

    // MARK: - Filter bar

    private func filterBar(pool: [LedgerEntry], method: PaymentMethod?, choices: [PaymentMethod]) -> some View {
        HStack(spacing: 8) {
            filterChips(pool: pool)
                .frame(maxWidth: .infinity, alignment: .leading)
            if choices.count > 1 || method != nil {
                methodMenu(choices: choices, method: method)
                    // 누르는 자리는 44 그대로 두고 그림만 본문 오른쪽 끝에 맞춘다
                    .padding(.trailing, -8)
            }
        }
    }

    /// 칩이 한 줄에 다 들어가지 않으면(큰 글자 등) 꽉 찬 세그먼트로 바꾼다.
    private func filterChips(pool: [LedgerEntry]) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                ForEach(LedgerHistoryFilter.allCases) { option in
                    ChipButton(
                        option.title,
                        count: count(of: option, in: pool),
                        isSelected: scope.filter == option,
                        action: { update { $0.filter = option } }
                    )
                }
            }
            SegmentedPicker(selection: filterBinding, options: LedgerHistoryFilter.allCases) { option in
                option.title
            }
        }
    }

    /// 칩에 적을 건수. 하나도 없으면 적지 않는다
    private func count(of option: LedgerHistoryFilter, in pool: [LedgerEntry]) -> Int? {
        let count = entries(pool, matching: option).count
        return count > 0 ? count : nil
    }

    private var filterBinding: Binding<LedgerHistoryFilter> {
        Binding(
            get: { scope.filter },
            set: { newValue in update { $0.filter = newValue } }
        )
    }

    // MARK: - Payment method

    private var methodBinding: Binding<UUID?> {
        Binding(
            get: { store.paymentMethod(scope.paymentMethodID)?.id },
            set: { newValue in
                Haptics.selection()
                update { next in
                    next.paymentMethodID = newValue
                    // 수입에는 결제수단이 없어서 그대로 두면 빈 목록만 보인다
                    if newValue != nil && next.filter == .income {
                        next.filter = .all
                    }
                }
            }
        )
    }

    private func methodMenu(choices: [PaymentMethod], method: PaymentMethod?) -> some View {
        Menu {
            Picker("결제수단", selection: methodBinding) {
                Text("모든 결제수단")
                    .tag(Optional<UUID>.none)
                ForEach(choices) { choice in
                    Text(LedgerCopy.methodName(choice))
                        .tag(Optional<UUID>.some(choice.id))
                }
            }
        } label: {
            methodMenuLabel(isActive: method != nil)
        }
        .menuOrder(.fixed)
        .menuStyle(.button)
        .buttonStyle(SoftPressButtonStyle(scale: 0.86))
        .accessibilityLabel("결제수단으로 골라 보기")
        .accessibilityValue(method.map { LedgerCopy.methodName($0) } ?? "모든 결제수단")
    }

    private func methodMenuLabel(isActive: Bool) -> some View {
        Image(systemName: "slider.horizontal.3")
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(isActive ? Theme.accentText : Theme.textSecondary)
            .frame(width: 34, height: 34)
            .background(isActive ? Theme.accentSoft : Color.clear, in: Circle())
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
            .pops(on: isActive)
    }

    /// 고른 결제수단. 누르면 다시 모두 보인다
    private func methodChip(_ method: PaymentMethod) -> some View {
        let name = LedgerCopy.methodName(method)
        return Button {
            clearMethod()
        } label: {
            HStack(spacing: 6) {
                PaymentMethodIcon(method: method, size: 18)
                Text(name)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 28)
            .background(Theme.elevated, in: Capsule())
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
        .accessibilityLabel(name + "만 보고 있어요")
        .accessibilityHint("두 번 누르면 모든 결제수단을 보여 줘요")
    }

    private func clearMethod() {
        Haptics.selection()
        update { $0.paymentMethodID = nil }
    }

    // MARK: - Results

    @ViewBuilder
    private func results(_ shown: [LedgerEntry], method: PaymentMethod?) -> some View {
        if !shown.isEmpty {
            // 결제수단을 골랐으면 줄마다 이름을 되풀이하지 않는다
            LedgerEntryList(entries: shown, showsPaymentName: method == nil)
        } else if method != nil {
            EmptyStateView(
                symbol: "creditcard",
                title: scope.filter == .income ? "수입에는 결제수단이 없어요" : "이 달엔 이 결제수단으로 쓴 내역이 없어요",
                isCompact: true,
                actionTitle: "모든 결제수단 보기"
            ) {
                clearMethod()
            }
        } else {
            EmptyStateView(
                symbol: scope.filter == .income ? "banknote" : "tray",
                title: scope.filter == .income ? "이 달엔 수입 내역이 없어요" : "이 달엔 지출 내역이 없어요",
                message: "위에서 다른 것을 고르거나 + 버튼으로 기록해 보세요",
                isCompact: true
            )
        }
    }
}

#Preview {
    ScrollView {
        LedgerHistoryPage(month: MonthKey.current(), scope: LedgerHistoryScope()) { _ in }
            .padding(.horizontal, 20)
    }
    .environment(AppStore.preview)
    .environment(AppRouter())
}
