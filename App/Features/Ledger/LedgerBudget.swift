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
                month: status.month,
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
                    size: 19,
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

/// 예산 막대 위를 오리가 쓴 만큼 걸어온다. 그 달을 처음 볼 때와 지출이 늘었을 때 걷고, 다 오면 쉬면서 꼼지락거린다.
/// 걸어오는 동안 배가 불러 온다: 절반부터 배가 볼록해지고, 80%부터 땀을 흘리고, 예산을 넘으면 끝에서 기절한다 (사용자 요청 2026-12-28).
/// 옅은 노랑은 곧 나갈 예정 지출. 움직임은 `DuckMotion`, 그림은 `StandingDuck`.
private struct LedgerBudgetRoad: View {
    let month: MonthKey
    /// 쓴 비율 (1보다 클 수 있다)
    let progress: Double
    /// 예정 지출까지 더한 비율
    let planned: Double
    let isOver: Bool

    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 마지막으로 걸어온 길. 아직 한 번도 안 보였으면 nil (오리는 맨 앞에서 기다린다)
    @State private var trip: DuckTrip? = nil
    @State private var isWalking = false
    @State private var tappedAt: Date? = nil
    /// 위아래로 내려서 오리가 안 보이면 멈춘다
    @State private var isInSight = true

    private let duckHeight: CGFloat = 58
    private let barHeight: CGFloat = 8
    /// 발이 막대 윗면에 닿게 살짝 겹친다
    private let footOverlap: CGFloat = 2

    private var goal: Double { LedgerBudgetRoad.clamped(progress) }

    /// 이 달을 보고 있을 때만 움직인다 (옆 달은 미리 그려 두기만 한다)
    private var isShown: Bool { router.tab == .ledger && router.month == month }

    var body: some View {
        content
            .frame(height: duckHeight + barHeight - footOverlap)
            .onGeometryChange(for: Bool.self) { proxy in
                guard let visible = proxy.bounds(of: .scrollView(axis: .vertical)) else { return true }
                return visible.intersects(CGRect(origin: .zero, size: proxy.size))
            } action: { newValue in
                isInSight = newValue
            }
            .onChange(of: isShown, initial: true) {
                walkIfNeeded(after: 0.35)
            }
            .onChange(of: progress) {
                walkIfNeeded(after: 0.3)
            }
            .onChange(of: reduceMotion) {
                walkIfNeeded(after: 0.35)
            }
            .task(id: trip) {
                await followTrip()
            }
            .task {
                let wait = UserDefaults.standard.double(forKey: "DuckTap")
                guard wait > 0 else { return }
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                tappedAt = Date()
            }
    }

    @ViewBuilder
    private var content: some View {
        if reduceMotion {
            scene(ratio: goal, pose: DuckMotion.still(isOver ? .fainted : DuckLook(walkedTo: goal)), isRed: isOver, facesLeft: false)
        } else {
            TimelineView(.animation(minimumInterval: isWalking ? nil : 1.0 / 30, paused: !(isShown && isInSight))) { context in
                let now = context.date
                scene(
                    ratio: trip?.ratio(at: now) ?? 0,
                    pose: pose(at: now),
                    isRed: trip?.isFainted(at: now) ?? false,
                    facesLeft: trip?.facesLeft(at: now) ?? false
                )
            }
        }
    }

    private func scene(ratio: Double, pose: DuckPose, isRed: Bool, facesLeft: Bool) -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .bottomLeading) {
                bar(width: width, walked: ratio, isRed: isRed)
                StandingDuck(pose: pose, height: duckHeight)
                    .scaleEffect(x: facesLeft ? -1 : 1)
                    .contentShape(DuckTouchArea(extraLeft: pose.look == .fainted ? lyingOverhang : 0))
                    .onTapGesture {
                        Haptics.lightImpact()
                        // 뛰는 동안 또 누르면 하던 것을 마저 한다
                        if let tappedAt, Date().timeIntervalSince(tappedAt) < 0.62 { return }
                        tappedAt = Date()
                    }
                    .offset(x: duckOffset(ratio, width: width))
                    .padding(.bottom, barHeight - footOverlap)
            }
            .frame(width: width, height: proxy.size.height, alignment: .bottomLeading)
        }
    }

    private func bar(width: CGFloat, walked: Double, isRed: Bool) -> some View {
        let plannedWidth = width * CGFloat(LedgerBudgetRoad.clamped(planned))
        let walkedWidth = width * CGFloat(walked)
        return ZStack(alignment: .leading) {
            Rectangle().fill(Theme.track)
            Rectangle()
                .fill(Theme.accentStrong.opacity(0.35))
                .frame(width: max(plannedWidth, walkedWidth))
            Rectangle()
                .fill(isRed ? Theme.danger : Theme.accentStrong)
                .frame(width: walkedWidth)
        }
        .frame(width: width, height: barHeight)
        .clipShape(Capsule())
    }

    /// 누운 오리가 서 있던 자리보다 왼쪽으로 나온 길이
    private var lyingOverhang: CGFloat {
        StandingDuck.lyingWidth(forHeight: duckHeight) - StandingDuck.width(forHeight: duckHeight)
    }

    /// 오리의 가운데가 쓴 자리에 오게. 양 끝에서는 화면 밖으로 나가지 않는다.
    private func duckOffset(_ ratio: Double, width: CGFloat) -> CGFloat {
        let duckWidth = StandingDuck.width(forHeight: duckHeight)
        let center = width * CGFloat(ratio)
        return min(max(center - duckWidth / 2, 0), max(0, width - duckWidth))
    }

    // MARK: Motion

    private func pose(at now: Date) -> DuckPose {
        guard let trip else { return DuckPose() }
        let pose = trip.pose(at: now)
        guard let tappedAt else { return pose }
        return DuckMotion.tapped(now.timeIntervalSince(tappedAt), as: trip.pose(at: tappedAt).look, on: pose)
    }

    /// 보고 있는 달이고 갈 자리가 달라졌으면 지금 자리에서 걸어간다
    private func walkIfNeeded(after delay: Double) {
        guard isShown, !reduceMotion else { return }
        let target = goal
        guard trip?.to != target || trip?.isOver != isOver else { return }
        let now = Date()
        let from = trip?.ratio(at: now) ?? 0
        let before = trip?.pose(at: now) ?? DuckPose()
        // 누워 있었으면 일어날 시간을 준다
        let wait = before.fall > 0 ? max(delay, 0.55) : delay
        trip = DuckTrip(
            from: from,
            to: target,
            start: now.addingTimeInterval(wait),
            duration: from == target ? 0 : DuckMotion.walkDuration(distance: target - from),
            isOver: isOver,
            wait: wait,
            before: before,
            wasFacingLeft: trip?.facesLeft(at: now) ?? false
        )
    }

    /// 걷고 넘어지는 동안만 화면을 촘촘히 그린다
    private func followTrip() async {
        guard let trip else { return }
        let left = trip.settled.timeIntervalSinceNow + (trip.isOver ? 0.8 : 0)
        guard left > 0 else {
            isWalking = false
            return
        }
        isWalking = true
        try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000_000))
        if !Task.isCancelled {
            isWalking = false
        }
    }

    static func clamped(_ ratio: Double) -> Double {
        ratio.isFinite ? min(max(ratio, 0), 1) : 0
    }
}

/// 오리가 걸어가는 길: 어디에서 어디까지, 언제부터 몇 초 동안 (자리는 막대의 몇 배)
struct DuckTrip: Equatable {
    var from: Double
    var to: Double
    var start: Date
    var duration: Double
    /// 예산을 넘었는지. 넘었으면 끝까지 걸어간 뒤 기절한다.
    var isOver = false
    /// 걷기 전에 바로 서는 시간 (초)과 그때 하고 있던 몸짓, 보고 있던 쪽
    var wait: Double = 0
    var before = DuckPose()
    var wasFacingLeft = false

    var end: Date { start.addingTimeInterval(duration) }

    /// 다 와서 (기절할 때는 바닥에 누워서) 자리를 잡은 때
    var settled: Date { isOver ? end.addingTimeInterval(DuckMotion.landing) : end }

    /// 지출을 지워서 되돌아갈 때는 왼쪽을 본다. 몸을 바로 세운 다음에 돌아선다.
    func facesLeft(at now: Date) -> Bool {
        now < start ? wasFacingLeft : to < from
    }

    func isFainted(at now: Date) -> Bool { isOver && now >= settled }

    func ratio(at now: Date) -> Double {
        guard duration > 0 else { return to }
        return from + (to - from) * DuckMotion.travel(now.timeIntervalSince(start) / duration)
    }

    /// 걷는 동안 모습이 바뀌는 때 (걷기 시작한 뒤 지난 초)
    var changes: [Double] {
        guard duration > 0, from != to else { return [] }
        return DuckLook.marks.compactMap { mark in
            guard mark > min(from, to), mark <= max(from, to) else { return nil }
            return duration * DuckMotion.arrival(at: (mark - from) / (to - from))
        }
    }

    func pose(at now: Date) -> DuckPose {
        let elapsed = now.timeIntervalSince(start)
        var pose: DuckPose
        if elapsed < 0 {
            pose = DuckMotion.easing(before, by: DuckMotion.smooth(elapsed, -wait, 0))
            pose.look = DuckLook(walkedTo: from)
        } else if elapsed < duration {
            pose = DuckMotion.walking(elapsed: elapsed, duration: duration, look: DuckLook(walkedTo: ratio(at: now)))
        } else {
            pose = DuckMotion.resting(elapsed - duration, look: isOver ? .fainted : DuckLook(walkedTo: to))
        }
        if pose.look == .tired {
            // 멈추거나 다시 걸어도 땀방울이 끊기지 않게 시계에 맞춘다
            let clock = now.timeIntervalSinceReferenceDate / 1.9
            pose.bigSweat = clock.truncatingRemainder(dividingBy: 1)
            pose.smallSweat = (clock + 0.55).truncatingRemainder(dividingBy: 1)
        }
        guard pose.fall == 0 else { return pose }
        for change in changes {
            pose = DuckMotion.changing(elapsed - change, on: pose)
        }
        return pose
    }
}

/// 오리를 누를 수 있는 자리. 누우면 왼쪽으로 넓어진다.
private struct DuckTouchArea: Shape {
    let extraLeft: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX - extraLeft, y: rect.minY, width: rect.width + extraLeft, height: rect.height))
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
