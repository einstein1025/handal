import SwiftUI
import WidgetKit

/// 오리 위젯: 예산을 쓴 만큼 고리가 차고 오리 배가 불러 온다. 지출을 적으면 영수증을 받아먹는다.
/// - 잠금 화면 원형: 고리와 오리. 일정·기록 위젯과 나란히 놓으면 사용자가 그린 잠금 화면이 된다.
/// - 홈 화면 중간: 일정 · 오리 · 기록을 한 칸에. 여기서는 오리가 노란색 그대로 나온다.
struct DuckWidget: Widget {
    static let kind = DuckMealStore.widgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: DuckWidget.kind, provider: DuckTimelineProvider()) { entry in
            DuckWidgetView(entry: entry)
        }
        .configurationDisplayName("오리 예산")
        .description("지출을 적으면 오리가 영수증을 먹고, 쓴 만큼 배가 불러 와요")
        .supportedFamilies([.accessoryCircular, .systemMedium])
        // 원과 목록이 넓게 들어가도록 여백은 직접 잡는다
        .contentMarginsDisabled()
    }
}

// MARK: - Entry

/// 고리와 오리가 보여 줄 한 장면
struct DuckScene {
    let step: DuckMealStep
    let look: DuckLook
    /// 영수증을 받아먹는 오리. 단계를 넘으면 무는 순간 이 오리로 바뀐다.
    /// 예산을 넘길 때만은 먹던 오리가 다 먹고 나서 기절한다.
    let eater: DuckLook
    /// 고리가 찬 정도 (쓴 돈 / 예산)
    let ratio: Double
    let hasBudget: Bool
    /// 기록 버튼이 눌린 모습인지. 곧 영수증이 나올 때만 잠깐 그렇다
    let isPressed: Bool

    /// - Parameters:
    ///   - before: 영수증을 먹기 전의 지출. 먹은 뒤이거나 먹을 것이 없으면 쓰지 않는다.
    ///   - isServed: 앱이 닫혀서 영수증을 내보내기로 했는지. 아직이면 언제 나올지 몰라서 버튼을 눌러 두지 않는다.
    init(step: DuckMealStep, budget: BudgetStatus, before: Won?, isServed: Bool) {
        self.step = step
        isPressed = isServed && step == .waiting
        hasBudget = budget.hasBudget
        func share(_ spent: Won?) -> Double {
            budget.hasBudget ? Double(spent ?? budget.spent) / Double(budget.budget) : 0
        }
        ratio = share(step.isBeforeEating ? before : nil)
        let first = DuckLook(spent: share(before))
        let last = DuckLook(spent: share(nil))
        eater = last == .fainted ? first : last
        switch step {
        case .waiting: look = first
        case .eating: look = eater
        case .cheering, .done: look = last
        }
    }
}

struct DuckEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let scene: DuckScene

    init(date: Date, snapshot: WidgetSnapshot, step: DuckMealStep = .done, before: Won? = nil, isServed: Bool = false) {
        self.date = date
        self.snapshot = snapshot
        scene = DuckScene(step: step, budget: snapshot.budget, before: before, isServed: isServed)
    }
}

// MARK: - Provider

/// 다른 위젯과 같은 타임라인 앞에 영수증 먹는 장면을 끼운다.
struct DuckTimelineProvider: TimelineProvider {
    /// 영수증을 먹는 장면 뒤에 함께 담는 항목 수
    private static let nextEntries = 6

    func placeholder(in context: Context) -> DuckEntry {
        let entry = WidgetTimelineProvider().placeholder(in: context)
        return DuckEntry(date: entry.date, snapshot: entry.snapshot)
    }

    func getSnapshot(in context: Context, completion: @escaping (DuckEntry) -> Void) {
        WidgetTimelineProvider().getSnapshot(in: context) { entry in
            completion(DuckEntry(date: entry.date, snapshot: entry.snapshot))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DuckEntry>) -> Void) {
        let place = context.family == .systemMedium ? DuckMealStore.home : DuckMealStore.lock
        WidgetTimelineProvider().getTimeline(in: context) { timeline in
            let now = Date()
            let store = DuckMealStore()
            let entries = timeline.entries.map { DuckEntry(date: $0.date, snapshot: $0.snapshot) }
            guard let first = entries.first, let meal = store.load(for: place), meal.month == first.snapshot.month else {
                completion(Timeline(entries: entries, policy: timeline.policy))
                return
            }
            let plan = meal.plan(at: now, start: store.start(of: meal, for: place, at: now))
            guard !plan.isEmpty else {
                completion(Timeline(entries: entries, policy: timeline.policy))
                return
            }
            // 먹는 동안에도 일정이 끝나거나 날이 바뀌면 그때의 목록을 보여 준다
            let moments = Set(plan.map(\.date) + entries.dropFirst().map(\.date)).sorted()
            let scenes = moments.prefix(plan.count + DuckTimelineProvider.nextEntries).map { moment in
                DuckEntry(
                    date: moment,
                    snapshot: (entries.last { $0.date <= moment } ?? first).snapshot,
                    step: plan.last { $0.date <= moment }?.step ?? .done,
                    before: meal.before,
                    // 카드를 닫기까지 오래 기다릴 때는 기록 버튼을 눌러 두지 않는다
                    isServed: meal.served != nil && meal.isBehindCard != true
                )
            }
            // 장면이 많으면 위젯이 늦게 뜬다. 뒤의 일정은 몇 개만 담고, 그다음 것부터는 그때 다시 받는다
            let isCut = moments.count > scenes.count
            completion(Timeline(entries: scenes, policy: isCut ? .after(moments[scenes.count]) : timeline.policy))
        }
    }
}

// MARK: - Views

private struct DuckWidgetView: View {
    let entry: DuckEntry

    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        Group {
            if family == .systemMedium {
                DuckHomeView(entry: entry, isFullColor: renderingMode == .fullColor)
                    .containerBackground(for: .widget) {
                        SlatePanel.fill
                    }
            } else {
                DuckLockView(entry: entry)
                    .containerBackground(for: .widget) {
                        Color.clear
                    }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
    }
}

/// 잠금 화면 원 하나
private struct DuckLockView: View {
    let entry: DuckEntry

    var body: some View {
        GeometryReader { proxy in
            let diameter = min(proxy.size.width, proxy.size.height)
            ZStack {
                AccessoryWidgetBackground()
                    .clipShape(Circle())
                DuckRingView(
                    scene: entry.scene,
                    diameter: diameter,
                    isLock: true,
                    // 위젯끼리는 건너갈 수 없어서, 옆에 놓인 기록 위젯 쪽에서 원 안으로 들어온다
                    flight: ReceiptFlight(start: CGSize(width: diameter * 0.74, height: -diameter * 0.08), rise: diameter * 0.2)
                )
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WidgetBudgetCopy.longLine(entry.snapshot))
        .widgetURL(HandalDeepLink.ledger(nil).url)
    }
}

/// 홈 화면: 일정 · 오리 · 기록
private struct DuckHomeView: View {
    let entry: DuckEntry
    let isFullColor: Bool

    private var agenda: AgendaList { entry.snapshot.homeAgenda }

    var body: some View {
        GeometryReader { proxy in
            // 사용자가 그린 위젯의 비율: 원 하나가 폭의 5분의 1
            let margin = proxy.size.width * 0.04
            let diameter = min(proxy.size.width * 0.2, proxy.size.height - margin * 2)
            let gap = proxy.size.width * 0.024
            HStack(spacing: gap) {
                Link(destination: HandalDeepLink.calendar.url) {
                    AgendaListView(agenda: agenda, ink: isFullColor ? .onSlate : .single, metrics: .home(rows: agenda.rowCount))
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                Link(destination: HandalDeepLink.ledger(nil).url) {
                    ZStack {
                        disc
                        DuckRingView(
                            scene: entry.scene,
                            diameter: diameter,
                            isLock: false,
                            flight: ReceiptFlight(start: CGSize(width: diameter + gap, height: -diameter * 0.12), rise: diameter * 0.33)
                        )
                    }
                    .frame(width: diameter, height: diameter)
                }
                .accessibilityLabel(WidgetBudgetCopy.longLine(entry.snapshot))
                // 영수증이 기록 버튼 위로 나온다
                .zIndex(1)
                Link(destination: HandalDeepLink.quickEntry.url) {
                    ZStack {
                        disc
                        RecordRipple(step: entry.scene.step, isPressed: entry.scene.isPressed, diameter: diameter)
                        RecordMark(plusSize: diameter * 0.3, textSize: diameter * 0.185)
                            .foregroundStyle(.white)
                    }
                    .frame(width: diameter, height: diameter)
                }
                .accessibilityLabel("기록하기")
            }
            .padding(.horizontal, margin)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private var disc: some View {
        Circle()
            .fill(Color.white.opacity(0.15))
    }
}

/// 영수증이 나올 때 기록 버튼이 눌렸다 놓이면서 퍼지는 동그라미.
/// 동그라미는 작을 때 진하고 커지면서 사라지므로, 장면이 한 번 바뀌는 것만으로 퍼졌다가 없어진다.
private struct RecordRipple: View {
    let step: DuckMealStep
    let isPressed: Bool
    let diameter: CGFloat

    var body: some View {
        // 퍼지기 전의 동그라미는 더하기 그림 뒤에 숨어 있다
        let isSmall = step == .waiting
        return ZStack {
            Circle()
                .fill(Color.white)
                .frame(width: diameter, height: diameter)
                .opacity(isPressed ? 0.12 : 0)
                .animation(.easeOut(duration: 0.3), value: isPressed)
            Circle()
                .stroke(Color.white, lineWidth: diameter * 0.014)
                .frame(width: diameter * 0.56, height: diameter * 0.56)
                .scaleEffect(isSmall ? 0.01 : 1)
                .opacity(isSmall ? 0.9 : 0)
                .offset(y: -diameter * 0.12)
                // 처음 모습으로 돌아갈 때는 보이지 않게 바로 돌아간다
                .animation(step == .eating ? .easeOut(duration: 0.5) : nil, value: step.rawValue)
        }
        .accessibilityHidden(true)
    }
}

/// 더하기 그림과 "기록"
struct RecordMark: View {
    let plusSize: CGFloat
    let textSize: CGFloat

    var body: some View {
        VStack(spacing: textSize * 0.32) {
            Image(systemName: "plus")
                .font(.system(size: plusSize, weight: .medium))
            Text("기록")
                .font(.system(size: textSize, weight: .semibold))
                .lineLimit(1)
        }
    }
}
