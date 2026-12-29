import SwiftUI

// MARK: - Section

/// 예산: "이번 달 예산 ›"과 사용률, 남은(넘은) 돈, 막대, 예산 금액, 안내 한 줄. 흰 바탕에 상자 없이 둔다 (사용자가 준 시안 v4.3, 2026-12-29).
/// 오리는 오른쪽 막대 위에 서 있고, 어디를 눌러도 예산 창이 열린다 (오리를 누르면 오리가 움직인다).
/// 예산이 없으면 정해 보라는 한 줄.
struct LedgerBudgetSection: View {
    private let status: BudgetStatus
    private let isMonthOverride: Bool
    private let onEdit: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var amountSize: CGFloat = 20

    /// 글자 오른쪽에서 오리가 걷는 길의 폭
    private let roadWidth: CGFloat = 150
    /// 오리의 발이 막대 윗면에 닿게 살짝 겹친다
    private let footOverlap: CGFloat = 2

    /// - Parameters:
    ///   - status: 그 달 예산 상태
    ///   - isMonthOverride: 그 달만 따로 정한 예산인지 (예산 금액 옆에 알려 준다)
    ///   - onEdit: 예산을 정하거나 고치는 창 열기
    init(status: BudgetStatus, isMonthOverride: Bool, onEdit: @escaping () -> Void) {
        self.status = status
        self.isMonthOverride = isMonthOverride
        self.onEdit = onEdit
    }

    var body: some View {
        if status.hasBudget {
            Button(action: onEdit) {
                budget
            }
            .buttonStyle(SoftPressButtonStyle(scale: 0.98))
            .accessibilityLabel(spokenText)
            .accessibilityHint("두 번 탭하면 예산을 고칠 수 있어요")
        } else {
            Button(action: onEdit) {
                setup
            }
            .buttonStyle(SoftPressButtonStyle(scale: 0.97))
        }
    }

    // MARK: No budget

    private var setup: some View {
        HStack(spacing: 8) {
            Text("예산을 정하면 얼마나 남았는지 보여 드려요")
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .accessibilityHidden(true)
        }
        .foregroundStyle(Theme.accentText)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(minHeight: 44)
        .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
    }

    // MARK: Budget

    private var budget: some View {
        let gauge = LedgerBudgetGauge(status: status)
        return VStack(alignment: .leading, spacing: 0) {
            stage(gauge)
                .padding(.bottom, -footOverlap)
                // 오리가 막대와 100% 눈금 앞에 선다
                .zIndex(1)
            LedgerBudgetBar(gauge: gauge)
            LedgerBudgetMarkRow(mark: gauge.mark) {
                Text(budgetText)
                    .font(.footnote)
                Text(verbatim: "100%")
                    .font(.footnote.weight(.medium))
            }
            .monospacedDigit()
            .lineLimit(1)
            .foregroundStyle(Theme.textSecondary)
            .padding(.top, 7)
            if let note = LedgerBudgetNote.text(for: status) {
                Text(note)
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 막대 위: 왼쪽에 글자, 오른쪽에 오리. 글자가 커지면 겹치지 않게 오리가 글자 아래로 내려간다.
    @ViewBuilder
    private func stage(_ gauge: LedgerBudgetGauge) -> some View {
        if dynamicTypeSize > .large {
            VStack(alignment: .leading, spacing: 6) {
                figures(gauge)
                duck(roadWidth: nil)
            }
        } else {
            ZStack(alignment: .bottomLeading) {
                figures(gauge)
                    .padding(.trailing, roadWidth)
                    .padding(.bottom, 13)
                duck(roadWidth: roadWidth)
            }
        }
    }

    private func duck(roadWidth: CGFloat?) -> some View {
        LedgerBudgetDuck(
            month: status.month,
            progress: status.progress,
            isOver: status.spent > status.budget,
            roadWidth: roadWidth
        )
    }

    private func figures(_ gauge: LedgerBudgetGauge) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                title
                if let badge = badgeText(gauge) {
                    TagLabel(
                        badge,
                        foreground: gauge.isOver ? Theme.overText : Theme.accentText,
                        background: gauge.isOver ? Theme.dangerSoft : Theme.accentSoft
                    )
                    .monospacedDigit()
                }
            }
            Text(amountText(gauge))
                .font(.system(size: amountSize, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(gauge.isOver ? Theme.overText : Theme.textPrimary)
                .contentTransition(.numericText(value: Double(gauge.amount)))
                .shrinksOnlyIfNeeded(0.6)
                .animation(Theme.snappy, value: gauge.amount)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var title: some View {
        HStack(spacing: 4) {
            Text(titleText)
                .font(.subheadline.weight(.medium))
                .shrinksOnlyIfNeeded(0.8)
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(Theme.textSecondary)
    }

    // MARK: Text

    private var titleText: String {
        status.phase == .current ? "이번 달 예산" : DateText.monthShort(status.month) + " 예산"
    }

    /// "116.7% 사용". 다음 달 이후는 미리 잡힌 지출만큼이라 "18.8% 예정"
    private func badgeText(_ gauge: LedgerBudgetGauge) -> String? {
        if status.phase == .future {
            return gauge.ratio > 0 ? LedgerPercent.text(gauge.ratio) + " 예정" : nil
        }
        return LedgerPercent.text(gauge.ratio) + " 사용"
    }

    private func amountText(_ gauge: LedgerBudgetGauge) -> String {
        WonFormat.full(gauge.amount) + (gauge.isOver ? " 초과" : " 남음")
    }

    /// "예산 800,000원", 그 달만 따로 정했으면 "예산 800,000원 · 12월만"
    private var budgetText: String {
        let text = "예산 " + WonFormat.full(status.budget)
        return isMonthOverride ? text + " · " + DateText.monthShort(status.month) + "만" : text
    }

    private var spokenText: String {
        let gauge = LedgerBudgetGauge(status: status)
        var parts: [String] = [titleText + " " + WonFormat.full(status.budget)]
        if isMonthOverride {
            parts.append(DateText.monthShort(status.month) + "만 따로 정했어요")
        }
        if let badge = badgeText(gauge) {
            parts.append(badge)
        }
        parts.append(amountText(gauge))
        if let note = LedgerBudgetNote.text(for: status) {
            parts.append(note)
        }
        return parts.joined(separator: ", ")
    }
}

// MARK: - Gauge

/// 예산 막대를 그리는 값. 자리는 모두 막대 길이의 몇 배(0...1)인지로 적는다.
/// 예산을 넘으면 막대 전체가 쓴 돈이 되고, 예산(100%) 자리는 예산 ÷ 쓴 돈이다.
struct LedgerBudgetGauge: Equatable {
    /// 100% 눈금의 자리. 넘지 않았으면 막대 끝
    let mark: Double
    /// 쓴 만큼
    let spent: Double
    /// 예정 지출까지 더한 만큼
    let planned: Double
    /// 예산의 몇 배를 썼는지. 반올림하기 전 값
    let ratio: Double
    /// 딱 맞춰 쓴 것은 넘은 것이 아니다
    let isOver: Bool
    /// 남은 금액. 넘었으면 넘은 금액
    let amount: Won

    init(status: BudgetStatus) {
        let withPlanned: Won = status.spent + status.pendingExpense
        // 아직 오지 않은 달은 쓴 돈이 없으니 미리 잡힌 지출로 견준다
        let used: Won = status.phase == .future ? withPlanned : status.spent
        let over = status.budget > 0 && used > status.budget
        let whole = Double(max(over ? used : status.budget, 1))
        isOver = over
        mark = over ? Double(status.budget) / whole : 1
        spent = min(Double(status.spent) / whole, 1)
        planned = min(Double(status.phase == .past ? status.spent : withPlanned) / whole, 1)
        ratio = status.budget > 0 ? Double(used) / Double(status.budget) : 0
        amount = over ? used - status.budget : status.budget - used
    }
}

// MARK: - Bar

/// 노랑은 쓴 만큼, 옅은 노랑은 곧 나갈 예정 지출, 100% 눈금 뒤는 넘긴 만큼
private struct LedgerBudgetBar: View {
    let gauge: LedgerBudgetGauge

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GrowingIn { grown in
            fills(grown)
                .clipShape(Capsule())
                .overlay {
                    // 눈금 양옆을 조금 비워서 막대와 나뉘어 보인다
                    LedgerBudgetTick(mark: gauge.mark, width: 6, overhang: 0)
                        .fill(Theme.background)
                }
                .overlay {
                    LedgerBudgetTick(mark: gauge.mark, width: 2, overhang: 3)
                        .fill(Theme.textSecondary)
                }
        }
        .frame(height: 8)
        .animation(reduceMotion ? nil : Motion.grow, value: gauge)
    }

    private func fills(_ grown: Double) -> some View {
        ZStack {
            Rectangle()
                .fill(Theme.barTrack)
            LedgerBudgetSpan(from: 0, to: gauge.mark, filled: gauge.planned * grown)
                .fill(Theme.budgetBar.opacity(0.45))
            LedgerBudgetSpan(from: gauge.mark, to: 1, filled: gauge.planned * grown)
                .fill(Theme.budgetOver.opacity(0.45))
            LedgerBudgetSpan(from: 0, to: gauge.mark, filled: gauge.spent * grown)
                .fill(Theme.budgetBar)
            LedgerBudgetSpan(from: gauge.mark, to: 1, filled: gauge.spent * grown)
                .fill(Theme.budgetOver)
        }
    }
}

/// 막대의 from 부터 to 까지 가운데 filled 까지 찬 부분. 다 차지 않았으면 끝이 둥글다.
private struct LedgerBudgetSpan: Shape {
    var from: Double
    var to: Double
    var filled: Double

    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { AnimatablePair(from, AnimatablePair(to, filled)) }
        set {
            from = newValue.first
            to = newValue.second.first
            filled = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let end = min(filled, to)
        guard end > from else { return Path() }
        let area = CGRect(
            x: rect.minX + rect.width * CGFloat(from),
            y: rect.minY,
            width: rect.width * CGFloat(end - from),
            height: rect.height
        )
        let radius: CGFloat = filled < to ? min(rect.height / 2, area.width) : 0
        return UnevenRoundedRectangle(bottomTrailingRadius: radius, topTrailingRadius: radius).path(in: area)
    }
}

/// 100% 눈금. 막대 밖으로 나가지 않는다.
private struct LedgerBudgetTick: Shape {
    var mark: Double
    let width: CGFloat
    /// 막대 위아래로 나온 길이
    let overhang: CGFloat

    var animatableData: Double {
        get { mark }
        set { mark = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let x = min(max(rect.width * CGFloat(mark) - width / 2, 0), max(0, rect.width - width))
        let line = CGRect(x: rect.minX + x, y: rect.minY - overhang, width: width, height: rect.height + overhang * 2)
        return Path(roundedRect: line, cornerRadius: overhang > 0 ? width / 2 : 0)
    }
}

/// 막대 아래 글자 두 개: 예산 금액과, 눈금 바로 밑의 "100%". 눈금이 왼쪽에 있으면 예산 금액이 오른쪽으로 비켜난다.
private struct LedgerBudgetMarkRow: Layout {
    var mark: Double

    private let gap: CGFloat = 10

    init(mark: Double) {
        self.mark = mark
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        var natural: CGFloat = gap
        var height: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            natural += size.width
            height = max(height, size.height)
        }
        guard let width = proposal.width, width.isFinite else {
            return CGSize(width: natural, height: height)
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let caption = subviews[0].sizeThatFits(.unspecified)
        let label = subviews[1].sizeThatFits(.unspecified)
        let room = max(0, bounds.width - label.width)
        var labelX = min(max(bounds.width * CGFloat(mark) - label.width / 2, 0), room)
        var captionX: CGFloat = 0
        if labelX < caption.width + gap {
            if labelX + label.width + gap + caption.width <= bounds.width {
                captionX = bounds.width - caption.width
            } else {
                labelX = min(caption.width + gap, room)
            }
        }
        subviews[0].place(at: CGPoint(x: bounds.minX + captionX, y: bounds.minY), anchor: .topLeading, proposal: .unspecified)
        subviews[1].place(at: CGPoint(x: bounds.minX + labelX, y: bounds.minY), anchor: .topLeading, proposal: .unspecified)
    }
}

// MARK: - Duck

/// 막대 위를 걸어와 쓴 만큼의 자리에 서는 오리. 그 달을 처음 볼 때와 지출이 달라졌을 때만 걷고, 다 오면 쉬면서 꼼지락거린다.
/// 걸어오는 동안 배가 불러 온다: 절반부터 배가 볼록해지고, 80%부터 땀을 흘리고, 예산을 넘으면 끝에서 기절한다 (사용자 요청 2026-12-28).
/// 왼쪽의 글자를 가리지 않게 오른쪽 길(roadWidth) 안에서만 걷는다. 움직임은 `DuckMotion`, 그림은 `StandingDuck`.
private struct LedgerBudgetDuck: View {
    let month: MonthKey
    /// 쓴 비율 (1보다 클 수 있다)
    let progress: Double
    let isOver: Bool
    /// 오른쪽 끝에서 잰 길의 폭. nil 이면 막대 전체
    let roadWidth: CGFloat?

    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 마지막으로 걸어온 길. 아직 한 번도 안 보였으면 nil (오리는 맨 앞에서 기다린다)
    @State private var trip: DuckTrip?
    @State private var isWalking = false
    @State private var tappedAt: Date? = nil
    /// 위아래로 내려서 오리가 안 보이면 멈춘다
    @State private var isInSight = true

    private let duckHeight: CGFloat = 64

    init(month: MonthKey, progress: Double, isOver: Bool, roadWidth: CGFloat?) {
        self.month = month
        self.progress = progress
        self.isOver = isOver
        self.roadWidth = roadWidth
        _trip = State(initialValue: LedgerDuckMemory.trips[month])
    }

    private var goal: Double { progress.isFinite ? min(max(progress, 0), 1) : 0 }

    /// 이 달을 보고 있을 때만 움직인다 (옆 달은 미리 그려 두기만 한다)
    private var isShown: Bool { router.tab == .ledger && router.month == month }

    /// 화면을 다 가리는 창이 떠 있으면 보이지 않는 오리를 그리지 않는다. 반만 올라오는 창 뒤에서는 계속 움직인다
    private var isCovered: Bool {
        switch router.sheet {
        case nil, .day?, .eventDetail?, .linkEvent?: return false
        default: return true
        }
    }

    var body: some View {
        content
            .frame(height: duckHeight)
            .onGeometryChange(for: Bool.self) { proxy in
                guard let visible = proxy.bounds(of: .scrollView(axis: .vertical)) else { return true }
                return visible.intersects(CGRect(origin: .zero, size: proxy.size))
            } action: { newValue in
                isInSight = newValue
            }
            .onChange(of: isShown, initial: true) {
                walkIfNeeded(after: 0.35)
            }
            .onChange(of: isCovered) {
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
    }

    @ViewBuilder
    private var content: some View {
        if reduceMotion {
            scene(ratio: goal, pose: DuckMotion.still(isOver ? .fainted : DuckLook(walkedTo: goal)), facesLeft: false)
        } else {
            TimelineView(.animation(minimumInterval: isWalking ? nil : 1.0 / 30, paused: !(isShown && isInSight && !isCovered))) { context in
                let now = context.date
                scene(
                    ratio: trip?.ratio(at: now) ?? 0,
                    pose: pose(at: now),
                    facesLeft: trip?.facesLeft(at: now) ?? false
                )
            }
        }
    }

    private func scene(ratio: Double, pose: DuckPose, facesLeft: Bool) -> some View {
        GeometryReader { proxy in
            StandingDuck(pose: pose, height: duckHeight)
                .scaleEffect(x: facesLeft ? -1 : 1)
                .contentShape(DuckTouchArea(extraLeft: pose.look == .fainted ? lyingOverhang : 0))
                .onTapGesture {
                    Haptics.lightImpact()
                    // 뛰는 동안 또 누르면 하던 것을 마저 한다
                    if let tappedAt, Date().timeIntervalSince(tappedAt) < 0.62 { return }
                    tappedAt = Date()
                }
                .offset(x: duckOffset(ratio, width: proxy.size.width))
        }
    }

    /// 누운 오리가 서 있던 자리보다 왼쪽으로 나온 길이
    private var lyingOverhang: CGFloat {
        StandingDuck.lyingWidth(forHeight: duckHeight) - StandingDuck.width(forHeight: duckHeight)
    }

    /// 길의 왼쪽 끝이 0, 오른쪽 끝이 1
    private func duckOffset(_ ratio: Double, width: CGFloat) -> CGFloat {
        let road = min(roadWidth ?? width, width)
        let steps = max(0, road - StandingDuck.width(forHeight: duckHeight))
        return width - road + steps * CGFloat(ratio)
    }

    // MARK: Motion

    private func pose(at now: Date) -> DuckPose {
        guard let trip else { return DuckPose() }
        let pose = trip.pose(at: now)
        guard let tappedAt else { return pose }
        return DuckMotion.tapped(now.timeIntervalSince(tappedAt), as: trip.pose(at: tappedAt).look, on: pose)
    }

    /// 보고 있는 달이고 갈 자리가 달라졌으면 지금 자리에서 걸어간다. 창에 가려 있으면 창이 닫힌 뒤에 걷는다
    private func walkIfNeeded(after delay: Double) {
        guard isShown, !isCovered, !reduceMotion else { return }
        let target = goal
        guard trip?.to != target || trip?.isOver != isOver else { return }
        let now = Date()
        let from = trip?.ratio(at: now) ?? 0
        let before = trip?.pose(at: now) ?? DuckPose()
        // 누워 있었으면 일어날 시간을 준다
        let wait = before.fall > 0 ? max(delay, 0.55) : delay
        let next = DuckTrip(
            from: from,
            to: target,
            start: now.addingTimeInterval(wait),
            // 막대 전체가 아니라 오른쪽 길만 걸으므로 그만큼 덜 걸린다
            duration: from == target ? 0 : DuckMotion.walkDuration(distance: (target - from) * 0.7),
            isOver: isOver,
            wait: wait,
            before: before,
            wasFacingLeft: trip?.facesLeft(at: now) ?? false
        )
        trip = next
        LedgerDuckMemory.trips[month] = next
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
}

/// 달마다 오리가 마지막으로 걸은 길. 요약·내역·분석을 오가면 요약 화면이 새로 만들어지는데,
/// 그때마다 맨 앞에서 다시 걸어오지 않고 서 있던 자리에 그대로 있게 한다 (앱을 새로 켜면 다시 걸어온다).
@MainActor
private enum LedgerDuckMemory {
    static var trips: [MonthKey: DuckTrip] = [:]
}

/// 오리가 걸어가는 길: 어디에서 어디까지, 언제부터 몇 초 동안 (자리는 길의 몇 배)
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

/// 예산 상태 한 줄. 남은 금액과 넘은 금액은 바로 위에 크게 있으므로 문장에서 되풀이하지 않는다.
/// 월말 예측 금액은 말하지 않는다 (사용자 결정 2026-12-05). 남은 날로 나눈 하루 금액만 알려 준다.
enum LedgerBudgetNote {
    static func text(for status: BudgetStatus) -> String? {
        guard status.hasBudget else { return nil }
        if status.spent > status.budget {
            return overText(status)
        }
        switch status.phase {
        case .past: return pastText(status)
        case .future: return futureText(status)
        case .current: return currentText(status)
        }
    }

    /// 이미 넘음: 지난 달은 결과로, 이번 달은 남은 날의 조언으로
    private static func overText(_ status: BudgetStatus) -> String {
        switch status.phase {
        case .past:
            return "예산보다 조금 더 쓴 달이에요"
        case .current:
            if status.daysLeft > 1 {
                return "남은 " + String(status.daysLeft) + "일은 꼭 필요한 곳에만 써 봐요"
            }
            return "오늘은 지출을 쉬어 가요"
        case .future:
            return "예산을 이미 넘었어요"
        }
    }

    private static func pastText(_ status: BudgetStatus) -> String? {
        if status.spent == 0 { return nil }
        if status.remaining == 0 { return "예산을 딱 맞춰 다 썼어요" }
        return status.paceState == .comfortable ? "예산 안에서 여유 있게 썼어요" : "예산에 맞춰 잘 썼어요"
    }

    /// 다음 달 이후의 남은 금액은 미리 잡힌 지출을 이미 뺀 것이다
    private static func futureText(_ status: BudgetStatus) -> String? {
        if status.pendingExpense > status.budget { return "미리 잡힌 지출만으로 예산을 넘어요" }
        return status.pendingExpense > 0 ? "미리 잡힌 지출을 뺀 금액이에요" : nil
    }

    private static func currentText(_ status: BudgetStatus) -> String {
        let daily = WonFormat.full(status.dailyAllowance)
        let isLastDay = status.daysLeft <= 1
        switch status.paceState {
        case .fast:
            if status.remainingAfterPending < 0 {
                return "예정 지출까지 더하면 예산을 " + WonFormat.full(-status.remainingAfterPending) + " 넘어요"
            }
            guard status.dailyAllowance > 0 else {
                return "조금 빨리 쓰고 있어요. 조금만 아껴 볼까요?"
            }
            return (isLastDay ? "조금 빨리 썼어요. 오늘은 " : "조금 빨리 쓰고 있어요. 하루 ") + daily + " 안으로 써 볼까요?"
        case .comfortable:
            return (isLastDay ? "여유 있게 썼어요. 오늘은 " : "여유 있게 쓰고 있어요. 하루 ") + daily + "까지 써도 괜찮아요"
        case .onTrack, .noBudget, .over:
            if status.dailyAllowance <= 0 {
                return "남은 예산을 다 썼어요. 이번 달은 지출을 쉬어 가요"
            }
            return isLastDay ? "오늘 " + daily + "까지 쓰면 예산에 딱 맞아요" : "하루 " + daily + "씩 쓰면 딱 맞아요"
        }
    }
}
