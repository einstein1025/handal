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
    /// 고리가 찬 정도 (쓴 돈 / 예산)
    let ratio: Double
    let hasBudget: Bool

    /// - Parameter before: 영수증을 먹기 전의 지출. 먹은 뒤이거나 먹을 것이 없으면 쓰지 않는다.
    init(step: DuckMealStep, budget: BudgetStatus, before: Won?) {
        self.step = step
        hasBudget = budget.hasBudget
        func share(_ spent: Won?) -> Double {
            budget.hasBudget ? Double(spent ?? budget.spent) / Double(budget.budget) : 0
        }
        // 고리가 먼저 늘고, 다 삼킨 다음에 오리가 바뀐다
        ratio = share(step.isBeforeSwallowing ? before : nil)
        look = DuckLook(spent: share(step == .done ? nil : before))
    }
}

struct DuckEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let scene: DuckScene

    init(date: Date, snapshot: WidgetSnapshot, step: DuckMealStep = .done, before: Won? = nil) {
        self.date = date
        self.snapshot = snapshot
        scene = DuckScene(step: step, budget: snapshot.budget, before: before)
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
            guard let first = entries.first, let meal = store.load(), meal.month == first.snapshot.month else {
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
                    before: meal.before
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
                    receiptStart: CGSize(width: diameter * 0.2, height: -diameter * 0.23)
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
                            receiptStart: CGSize(width: diameter + gap, height: -diameter * 0.12)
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
