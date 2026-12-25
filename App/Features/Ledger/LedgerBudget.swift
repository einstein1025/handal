import SwiftUI

// MARK: - Section

/// 2. 예산: 정한 금액과 "수정", 쓴 만큼 걸어온 오리, 남은 예산, 상태 한 줄. 예산이 없으면 "예산 정하기".
/// 결제수단 카드와 섞지 않고 따로 둔다 (사용자 요청 2026-12-26).
struct LedgerBudgetSection: View {
    private let status: BudgetStatus
    private let isMonthOverride: Bool
    private let onEdit: () -> Void

    /// - Parameters:
    ///   - status: 그 달 예산 상태
    ///   - isMonthOverride: 그 달만 따로 정한 예산인지 (제목 아래에 알려 준다)
    ///   - onEdit: "수정" / "예산 정하기"
    init(status: BudgetStatus, isMonthOverride: Bool, onEdit: @escaping () -> Void) {
        self.status = status
        self.isMonthOverride = isMonthOverride
        self.onEdit = onEdit
    }

    var body: some View {
        if status.hasBudget {
            budget
        } else {
            setup
        }
    }

    // MARK: No budget

    private var setup: some View {
        Card(spacing: 16) {
            CardHeader(title: "예산", subtitle: "정해 두면 남은 돈과 하루에 쓸 수 있는 돈을 알려 드려요")
            Button(action: onEdit) {
                Text(setupTitle)
            }
            .buttonStyle(FilledActionButtonStyle(isProminent: false))
        }
    }

    private var setupTitle: String {
        switch status.phase {
        case .current: return "이번 달 예산 정하기"
        case .past, .future: return DateText.monthShort(status.month) + " 예산 정하기"
        }
    }

    // MARK: Budget

    private var isOver: Bool { status.spent > status.budget }

    private var budget: some View {
        Card(spacing: 0) {
            CardHeader(
                title: "예산",
                subtitle: isMonthOverride ? DateText.monthShort(status.month) + "만 따로 정했어요" : nil,
                trailingText: WonFormat.full(status.budget),
                actionTitle: "수정",
                action: onEdit
            )
            LedgerBudgetRoad(
                progress: status.progress,
                planned: status.phase == .past ? status.progress : status.progressIncludingPending,
                isOver: isOver
            )
            .padding(.top, 10)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("예산의 " + String(status.percentUsed) + "% 사용")
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(remainingLabel)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .shrinksOnlyIfNeeded(0.8)
                Spacer(minLength: 0)
                AmountText(
                    isOver ? status.overAmount : status.remaining,
                    size: 20,
                    weight: .bold,
                    color: isOver ? Theme.dangerText : nil,
                    minimumScale: 0.5,
                    keepsSize: true
                )
                .layoutPriority(1)
            }
            .padding(.top, 14)
            .accessibilityElement(children: .combine)
            if let line = LedgerBudgetNote.line(for: status) {
                line
                    .padding(.top, 6)
            }
        }
    }

    private var remainingLabel: String {
        if isOver { return status.phase == .past ? "더 쓴 돈" : "넘은 돈" }
        return status.phase == .past ? "남긴 돈" : "남은 예산"
    }
}

// MARK: - Road

/// 예산 막대 위를 오리가 쓴 만큼 걸어온다. 처음 보일 때와 지출이 늘었을 때 걷고, 다 오면 가만히 서 있는다.
/// 옅은 노랑은 곧 나갈 예정 지출.
private struct LedgerBudgetRoad: View {
    /// 쓴 비율 (1보다 클 수 있다)
    let progress: Double
    /// 예정 지출까지 더한 비율
    let planned: Double
    let isOver: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 지금까지 걸어온 비율 0...1
    @State private var walked: Double = 0

    private let duckHeight: CGFloat = 58
    private let barHeight: CGFloat = 8
    /// 발이 막대 윗면에 닿게 살짝 겹친다
    private let footOverlap: CGFloat = 2

    private var goal: Double { LedgerBudgetRoad.clamped(progress) }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .bottomLeading) {
                bar(width: width)
                StandingDuck(height: duckHeight)
                    .modifier(DuckWalk(
                        position: duckOffset(walked, width: width),
                        goal: duckOffset(goal, width: width)
                    ))
                    .padding(.bottom, barHeight - footOverlap)
            }
            .frame(width: width, height: proxy.size.height, alignment: .bottomLeading)
        }
        .frame(height: duckHeight + barHeight - footOverlap)
        .onAppear {
            walk(after: 0.35)
        }
        .onChange(of: progress) {
            walk(after: 0.3)
        }
    }

    private func bar(width: CGFloat) -> some View {
        let plannedWidth = width * CGFloat(LedgerBudgetRoad.clamped(planned))
        let walkedWidth = width * CGFloat(walked)
        return ZStack(alignment: .leading) {
            Rectangle().fill(Theme.track)
            Rectangle()
                .fill(Theme.accentStrong.opacity(0.35))
                .frame(width: max(plannedWidth, walkedWidth))
            Rectangle()
                .fill(isOver ? Theme.danger : Theme.accentStrong)
                .frame(width: walkedWidth)
        }
        .frame(width: width, height: barHeight)
        .clipShape(Capsule())
    }

    /// 오리의 가운데가 쓴 자리에 오게. 양 끝에서는 화면 밖으로 나가지 않는다.
    private func duckOffset(_ ratio: Double, width: CGFloat) -> CGFloat {
        let duckWidth = StandingDuck.width(forHeight: duckHeight)
        let center = width * CGFloat(ratio)
        return min(max(center - duckWidth / 2, 0), max(0, width - duckWidth))
    }

    private func walk(after delay: Double) {
        let target = goal
        guard !reduceMotion else {
            walked = target
            return
        }
        let distance = abs(target - walked)
        guard distance > 0 else { return }
        withAnimation(Animation.easeInOut(duration: 0.5 + 1.3 * distance).delay(delay)) {
            walked = target
        }
    }

    static func clamped(_ ratio: Double) -> Double {
        ratio.isFinite ? min(max(ratio, 0), 1) : 0
    }
}

// MARK: - Budget note

/// 예산 상태 한 줄. 남은 금액·넘은 금액은 바로 위에 크게 있으므로 문장에서 되풀이하지 않는다.
/// 아이콘은 조심하라는 말에만 붙인다.
enum LedgerBudgetNote {
    static func line(for status: BudgetStatus) -> LedgerComparisonLine? {
        guard status.hasBudget else { return nil }
        if status.spent > status.budget {
            return overLine(status)
        }
        switch status.phase {
        case .past: return pastLine(status)
        case .future: return futureLine(status)
        case .current: return currentLine(status)
        }
    }

    private static func note(
        _ leading: String,
        highlight: String = "",
        trailing: String = "",
        symbol: String? = nil,
        tint: Color = Theme.textSecondary
    ) -> LedgerComparisonLine {
        LedgerComparisonLine(
            leading: leading,
            highlight: highlight,
            trailing: trailing,
            symbol: symbol,
            color: Theme.textPrimary,
            symbolColor: tint
        )
    }

    /// 이미 넘음: 지난 달은 결과로, 이번 달은 남은 날의 조언으로
    private static func overLine(_ status: BudgetStatus) -> LedgerComparisonLine {
        let symbol = "exclamationmark.triangle.fill"
        switch status.phase {
        case .past:
            return note("예산보다 조금 더 쓴 달이에요", symbol: symbol, tint: Theme.dangerText)
        case .current:
            if status.daysLeft > 1 {
                return note("남은 " + String(status.daysLeft) + "일은 꼭 필요한 곳에만 써 봐요", symbol: symbol, tint: Theme.dangerText)
            }
            return note("오늘은 지출을 쉬어 가요", symbol: symbol, tint: Theme.dangerText)
        case .future:
            return note("예산을 이미 넘었어요", symbol: symbol, tint: Theme.dangerText)
        }
    }

    private static func pastLine(_ status: BudgetStatus) -> LedgerComparisonLine? {
        if status.spent == 0 { return nil }
        if status.remaining == 0 {
            return note("예산을 딱 맞춰 다 썼어요")
        }
        if status.paceState == .comfortable {
            return note("예산 안에서 여유 있게 썼어요")
        }
        return note("예산에 맞춰 잘 썼어요")
    }

    private static func futureLine(_ status: BudgetStatus) -> LedgerComparisonLine? {
        if status.pendingExpense > status.budget {
            return note(
                "미리 잡힌 지출만으로 예산을 ",
                highlight: WonFormat.full(status.pendingExpense - status.budget),
                trailing: " 넘어요",
                symbol: "exclamationmark.circle.fill",
                tint: Theme.warningText
            )
        }
        guard status.pendingExpense > 0 else { return nil }
        return note(
            "미리 잡힌 지출을 빼면 ",
            highlight: WonFormat.full(status.remainingAfterPending),
            trailing: "을 쓸 수 있어요"
        )
    }

    private static func currentLine(_ status: BudgetStatus) -> LedgerComparisonLine {
        let daily = WonFormat.full(status.dailyAllowance)
        let isLastDay = status.daysLeft <= 1
        switch status.paceState {
        case .fast:
            if status.remainingAfterPending < 0 {
                return note(
                    "예정 지출까지 더하면 예산을 ",
                    highlight: WonFormat.full(-status.remainingAfterPending),
                    trailing: " 넘어요. 조금만 아껴 볼까요?",
                    symbol: "exclamationmark.circle.fill",
                    tint: Theme.warningText
                )
            }
            // 월말 예측 금액은 말하지 않는다. 남은 날 기준 금액만 알려 준다.
            guard status.dailyAllowance > 0 else {
                return note("조금 빨리 쓰고 있어요. 조금만 아껴 볼까요?", symbol: "exclamationmark.circle.fill", tint: Theme.warningText)
            }
            return note(
                isLastDay ? "조금 빨리 썼어요. 오늘은 " : "조금 빨리 쓰고 있어요. 하루 ",
                highlight: daily,
                trailing: " 안으로 써 볼까요?",
                symbol: "exclamationmark.circle.fill",
                tint: Theme.warningText
            )
        case .comfortable:
            return note(
                isLastDay ? "여유 있게 썼어요. 오늘은 " : "여유 있게 쓰고 있어요. 하루 ",
                highlight: daily,
                trailing: "까지 써도 괜찮아요"
            )
        case .onTrack, .noBudget, .over:
            if status.dailyAllowance <= 0 {
                return note("남은 예산을 다 썼어요. 이번 달은 지출을 쉬어 가요", symbol: "pause.circle.fill", tint: Theme.warningText)
            }
            return note(
                isLastDay ? "오늘 " : "하루 ",
                highlight: daily,
                trailing: isLastDay ? "까지 쓰면 예산에 딱 맞아요" : "씩 쓰면 딱 맞아요"
            )
        }
    }
}
