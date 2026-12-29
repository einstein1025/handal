import SwiftUI

// MARK: - Section

/// 예산: "이번 달 예산 ›"과 사용률, 남은(넘은) 돈, 막대, 예산 금액, 안내 한 줄. 흰 바탕에 상자 없이 둔다 (사용자가 준 시안 v4.3, 2026-12-29).
/// 예산을 넘은 달에는 안내 한 줄이 없다 (사용자 요청 2026-12-29).
/// 오리는 오른쪽에서 남은(넘은) 돈과 같은 높이에 발을 딛고 있고, 어디를 눌러도 예산 창이 열린다 (오리를 누르면 오리가 움직인다).
/// 줄 사이 간격과 오리의 크기·자리는 사용자가 그린 그림에서 잰 값이다 (2026-12-29).
/// 예산이 없으면 정해 보라는 한 줄.
struct LedgerBudgetSection: View {
    private let status: BudgetStatus
    private let isMonthOverride: Bool
    private let onEdit: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var amountSize: CGFloat = 20

    /// 글자 오른쪽에서 오리가 걷는 길의 폭
    private let roadWidth: CGFloat = 150
    /// 서 있는 오리는 제목보다 위로 올라온다. 거기도 눌리게 위의 빈 곳까지 버튼을 넓히되 높이에는 넣지 않는다
    private let headroom: CGFloat = 24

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
                    .padding(.top, headroom)
            }
            .buttonStyle(SoftPressButtonStyle(scale: 0.98))
            // 오리 머리가 위의 글자에 붙지 않게 조금만 비운다
            .padding(.top, 4 - headroom)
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
            .padding(.top, 8)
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

    /// 막대 위: 왼쪽에 글자, 오른쪽에 오리. 오리의 발은 남은(넘은) 돈의 글자 밑줄에 맞추고, 키는 이 구역의 높이에 넣지 않는다.
    /// 글자가 커지면 겹치지 않게 오리가 글자 아래로 내려간다.
    @ViewBuilder
    private func stage(_ gauge: LedgerBudgetGauge) -> some View {
        if dynamicTypeSize > .large {
            VStack(alignment: .leading, spacing: 6) {
                figures(gauge)
                duck(roadWidth: nil)
            }
            .padding(.bottom, 16)
        } else {
            figures(gauge)
                .padding(.trailing, roadWidth)
                .overlay(alignment: Alignment(horizontal: .trailing, vertical: .lastTextBaseline)) {
                    duck(roadWidth: roadWidth)
                        .alignmentGuide(.lastTextBaseline) { size in size[.bottom] }
                }
                .padding(.bottom, 20)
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
        VStack(alignment: .leading, spacing: 10) {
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

/// 예산 막대 위에서 걸어와 쓴 만큼의 자리에 서는 오리. 그 달을 처음 볼 때와 지출이 달라졌을 때만 걷고, 다 오면 쉬면서 꼼지락거린다.
/// 걸어오는 동안 배가 불러 온다: 절반부터 배가 볼록해지고, 80%부터 땀을 흘리고, 예산을 넘으면 끝에서 기절한다 (사용자 요청 2026-12-28).
/// 왼쪽의 글자를 가리지 않게 오른쪽 길(roadWidth) 안에서만 걷는다. 움직임은 `DuckMotion`, 그림은 `StandingDuck`, 크기는 `LedgerDuckSize`.
/// 서 있을 때나 누웠을 때나 이 뷰의 아랫변을 딛는다. 누우면 더 크게 그려져 왼쪽 위로 삐져나온다.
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

    init(month: MonthKey, progress: Double, isOver: Bool, roadWidth: CGFloat?) {
        self.month = month
        self.progress = progress
        self.isOver = isOver
        self.roadWidth = roadWidth
        _trip = State(initialValue: LedgerDuckMemory.trips[month])
    }

    private var goal: Double { progress.isFinite ? min(max(progress, 0), 1) : 0 }

    /// 이 달의 요약을 보고 있을 때만 움직인다 (내역·분석을 볼 때는 미리 그려 두기만 한다)
    private var isShown: Bool {
        router.tab == .ledger && router.month == month && router.ledgerPage == .summary
    }

    /// 화면을 다 가리는 창이 떠 있으면 보이지 않는 오리를 그리지 않는다. 반만 올라오는 창 뒤에서는 계속 움직인다
    private var isCovered: Bool {
        switch router.sheet {
        case nil, .day?, .eventDetail?, .linkEvent?: return false
        default: return true
        }
    }

    var body: some View {
        content
            .frame(height: LedgerDuckSize.standing)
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
        let grown = LedgerDuckSize.grown(fall: pose.fall)
        let height = LedgerDuckSize.height(grown: grown)
        return GeometryReader { proxy in
            StandingDuck(pose: pose, height: height)
                .scaleEffect(x: facesLeft ? -1 : 1)
                .contentShape(DuckTouchArea(isLying: pose.look == .fainted))
                .onTapGesture {
                    Haptics.lightImpact()
                    // 뛰는 동안 또 누르면 하던 것을 마저 한다
                    if let tappedAt, Date().timeIntervalSince(tappedAt) < 0.62 { return }
                    tappedAt = Date()
                }
                // 커져도 오른쪽 끝과 딛는 자리는 그대로다
                .frame(width: LedgerDuckSize.standingWidth, height: LedgerDuckSize.standing, alignment: .bottomTrailing)
                .offset(y: -LedgerDuckSize.lyingDrop * grown)
                .background(alignment: .bottomTrailing) {
                    LedgerDuckShadow(grown: grown)
                }
                .offset(x: duckOffset(ratio, width: proxy.size.width))
        }
    }

    /// 길의 왼쪽 끝이 0, 오른쪽 끝이 1
    private func duckOffset(_ ratio: Double, width: CGFloat) -> CGFloat {
        let road = min(roadWidth ?? width, width)
        let steps = max(0, road - LedgerDuckSize.standingWidth - LedgerDuckSize.trailing)
        return width - road + steps * CGFloat(ratio)
    }

    // MARK: Motion

    private func pose(at now: Date) -> DuckPose {
        guard let trip else { return DuckPose() }
        let resting = trip.pose(at: now)
        guard let tappedAt else { return resting }
        let start = trip.pose(at: tappedAt).look
        var pose = DuckMotion.tapped(now.timeIntervalSince(tappedAt), as: start, on: resting)
        // 오리가 커져서 바로 위에 수입 금액이 있으므로 닿지 않게 낮게 뛴다
        pose.hop *= start == .calm ? 0.45 : 0.8
        pose.squash = min(pose.squash, 1.03)
        return pose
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

/// 달마다 오리가 마지막으로 걸은 길. 달이나 화면을 오가다 요약 화면이 새로 만들어져도
/// 맨 앞에서 다시 걸어오지 않고 서 있던 자리에 그대로 있게 한다 (앱을 새로 켜면 다시 걸어온다).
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

/// 예산 막대 위 오리의 크기와 자리 (사용자가 그린 그림에서 잰 값, 2026-12-29).
/// 누운 그림은 서 있는 그림보다 크게 그리므로 넘어지는 동안 그만큼 커지고, 일어나는 동안 다시 작아진다.
enum LedgerDuckSize {
    /// 서 있을 때의 키와 폭
    static let standing: CGFloat = 74
    static let standingWidth: CGFloat = 45
    /// 누운 그림을 그리는 키와, 그때 누운 오리가 보이는 크기
    static let lying: CGFloat = 118
    static let lyingSize = CGSize(width: 120, height: 56)
    /// 길 오른쪽 끝에 남기는 자리
    static let trailing: CGFloat = 6
    /// 누운 오리의 손끝이 바닥보다 내려온 길이. 그만큼 올려서 손끝이 바닥에 닿게 한다
    static let lyingDrop: CGFloat = 2.7

    /// 넘어진 정도(`DuckPose.fall`)만큼 커진 정도 0(서 있음)...1(누움).
    /// 넘어가는 중간에 위의 글자에 닿지 않게 처음에는 천천히, 바닥에 닿을 때 다 커진다.
    static func grown(fall: Double) -> CGFloat {
        CGFloat(fall * fall)
    }

    /// 커진 정도에 맞는 그림의 키
    static func height(grown: CGFloat) -> CGFloat {
        standing + (lying - standing) * grown
    }
}

/// 오리 밑의 옅은 그림자. 가장자리로 갈수록 저절로 사라지고, 어두운 화면에서는 거의 보이지 않는다.
/// 매 순간 다시 그리므로 흐리게 만드는 대신 번지는 색으로 칠한다.
private struct LedgerDuckShadow: View {
    /// 0(서 있음)...1(누움)
    let grown: CGFloat

    private static let color: Color = .dynamic(light: "#B78E37", dark: "#000000")
    private static let stops: [Gradient.Stop] = [
        Gradient.Stop(color: color.opacity(0.13), location: 0),
        Gradient.Stop(color: color.opacity(0.113), location: 0.25),
        Gradient.Stop(color: color.opacity(0.07), location: 0.5),
        Gradient.Stop(color: color.opacity(0.022), location: 0.75),
        Gradient.Stop(color: color.opacity(0), location: 1),
    ]

    private var width: CGFloat { 58 + 82 * grown }
    private var height: CGFloat { 10 + 12 * grown }

    /// 오른쪽 끝에서 오리 몸 가운데까지
    private var middle: CGFloat {
        let standing = LedgerDuckSize.standingWidth / 2
        return standing + (LedgerDuckSize.lyingSize.width / 2 - standing) * grown
    }

    var body: some View {
        EllipticalGradient(stops: LedgerDuckShadow.stops, center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            .frame(width: width, height: height)
            .offset(x: width / 2 - middle, y: height / 2 - 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 오리를 누를 수 있는 자리. 누우면 왼쪽으로 넓어지고 위쪽의 빈 곳은 빠진다.
private struct DuckTouchArea: Shape {
    let isLying: Bool

    func path(in rect: CGRect) -> Path {
        guard isLying else { return Path(rect) }
        let size = LedgerDuckSize.lyingSize
        return Path(CGRect(x: rect.maxX - size.width, y: rect.maxY - size.height, width: size.width, height: size.height))
    }
}

// MARK: - Budget note

/// 예산 상태 한 줄. 남은 금액은 바로 위에 크게 있으므로 문장에서 되풀이하지 않는다.
/// 예산을 넘은 달에는 아무 말도 하지 않는다 (사용자 요청 2026-12-29).
/// 월말 예측 금액은 말하지 않는다 (사용자 결정 2026-12-05). 남은 날로 나눈 하루 금액만 알려 준다.
enum LedgerBudgetNote {
    static func text(for status: BudgetStatus) -> String? {
        guard status.hasBudget, !LedgerBudgetGauge(status: status).isOver else { return nil }
        switch status.phase {
        case .past: return pastText(status)
        case .future: return futureText(status)
        case .current: return currentText(status)
        }
    }

    private static func pastText(_ status: BudgetStatus) -> String? {
        if status.spent == 0 { return nil }
        if status.remaining == 0 { return "예산을 딱 맞춰 다 썼어요" }
        return status.paceState == .comfortable ? "예산 안에서 여유 있게 썼어요" : "예산에 맞춰 잘 썼어요"
    }

    /// 다음 달 이후의 남은 금액은 미리 잡힌 지출을 이미 뺀 것이다
    private static func futureText(_ status: BudgetStatus) -> String? {
        status.pendingExpense > 0 ? "미리 잡힌 지출을 뺀 금액이에요" : nil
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
