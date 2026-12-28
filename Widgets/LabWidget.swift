import SwiftUI
import WidgetKit

// 임시 시험판 2: 빠르기가 다른 움직임을 한 그림에 어떻게 나눠 맡기는지 본다. 앱에는 넣지 않는다.

struct LabEntry: TimelineEntry {
    let date: Date
    let turn: Int
    let step: DuckMealStep
    var b: Bool { step != .waiting && step != .done }
}

struct LabProvider: TimelineProvider {
    func placeholder(in context: Context) -> LabEntry { LabEntry(date: Date(), turn: 0, step: .waiting) }
    func getSnapshot(in context: Context, completion: @escaping (LabEntry) -> Void) { completion(LabEntry(date: Date(), turn: 0, step: .waiting)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LabEntry>) -> Void) {
        let now = Date()
        var entries = [LabEntry(date: now, turn: 0, step: .waiting)]
        var start = now.addingTimeInterval(5)
        for turn in 0..<6 {
            if turn > 0 { entries.append(LabEntry(date: start.addingTimeInterval(-1.4), turn: turn, step: .waiting)) }
            for step in [DuckMealStep.flying, .eating, .cheering, .done] {
                entries.append(LabEntry(date: start.addingTimeInterval(step.delay), turn: turn, step: step))
            }
            start = start.addingTimeInterval(DuckMealStep.done.delay + 3)
        }
        completion(Timeline(entries: entries, policy: .never))
    }
}

struct LabWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HandalLabWidget", provider: LabProvider()) { entry in
            LabView(entry: entry).containerBackground(for: .widget) { SlatePanel.fill }
        }
        .configurationDisplayName("시험판")
        .description("시험판")
        .supportedFamilies([.systemLarge])
        .contentMarginsDisabled()
    }
}

private struct LabView: View {
    let entry: LabEntry
    private var b: Bool { entry.b }
    private var x: CGFloat { b ? 22 : -22 }
    private var slow: Animation { .easeInOut(duration: 0.9) }

    private var paper: some View {
        Image("DuckReceipt").resizable().interpolation(.high).keepsColor().frame(width: 16, height: 24)
    }

    private var arc: some View {
        let angle: Double = b ? -55 : 55
        return paper
            .scaleEffect(b ? 1 : 0.09)
            .scaleEffect(b ? 1 : 1.83)
            .scaleEffect(b ? 1 : 1.83)
            .rotationEffect(.degrees((b ? -8 : -40) - angle))
            .offset(y: -26)
            .rotationEffect(.degrees(angle))
            .offset(CGSize(width: 0, height: 14))
            .animation(b ? .timingCurve(0.45, 0.05, 0.5, 1, duration: 0.9) : nil, value: b)
    }

    private var slurp: some View {
        paper
            .offset(y: b ? -26 : 0)
            .rotationEffect(.degrees(-8), anchor: .top)
            .animation(b ? slow : nil, value: b)
            .frame(width: 24, height: 26, alignment: .top)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 12))
    }

    private func shown(_ fade: Double) -> some View {
        Rectangle().frame(width: 300, height: 300).opacity(b ? 1 : 0)
            .animation(b && fade > 0 ? .linear(duration: fade) : nil, value: b)
    }

    @ViewBuilder
    private func cell(_ number: Int) -> some View {
        switch number {
        case 1: arc
        case 2: arc.mask { shown(0.12) }
        case 3: slurp.mask { shown(0) }
        case 4: ZStack {
            slurp.opacity(b ? 1 : 0)
            slurp.opacity(b ? 1 : 0)
            slurp.opacity(b ? 1 : 0)
            slurp.opacity(b ? 1 : 0)
            slurp.opacity(b ? 1 : 0)
            slurp.opacity(b ? 1 : 0)
        }
        case 5: slurp.opacity(b ? 8 : 0)
        case 6: slurp.mask { Rectangle().frame(width: 30, height: 30).scaleEffect(b ? 40 : 0.001, anchor: .top).animation(b ? slow : nil, value: b) }
        case 7: paper.scaleEffect(b ? 1 : 0.3).animation(.easeOut(duration: 0.2), value: b).geometryGroup().offset(x: x).animation(slow, value: b)
        default: paper.offset(x: x).animation(slow, value: b).compositingGroup().opacity(b ? 1 : 0.1).animation(.linear(duration: 0.1), value: b)
        }
    }

    private func box(_ number: Int) -> some View {
        ZStack {
            Rectangle().stroke(Color.white.opacity(0.25), lineWidth: 0.5)
            cell(number)
        }
        .frame(width: 78, height: 78)
        .overlay(alignment: .topLeading) { Text("\(number)").font(.system(size: 9)).foregroundStyle(.yellow).padding(2) }
    }

    // MARK: 진짜 오리

    /// 적기 전과 뒤의 지출 (예산 100만)
    private var spending: (before: Won, after: Won) {
        switch entry.turn {
        case 0: return (100_000, 200_000)
        case 1: return (300_000, 600_000)
        case 2: return (650_000, 700_000)
        case 3: return (700_000, 860_000)
        case 4: return (900_000, 1_150_000)
        default: return (1_100_000, 1_300_000)
        }
    }

    private var scene: DuckScene {
        let month = MonthKey(year: 2026, month: 12)
        let budget = BudgetStatus(
            month: month, phase: .current, budget: 1_000_000, spent: spending.after, pendingExpense: 0,
            remaining: 0, remainingAfterPending: 0, progress: 0, progressIncludingPending: 0,
            daysInMonth: 31, daysElapsed: 28, daysLeft: 4, dailyAllowance: 0, expectedPace: 0, projectedTotal: 0, paceState: .onTrack
        )
        return DuckScene(step: entry.step, budget: budget, before: spending.before, isServed: true)
    }

    private var home: some View {
        let diameter: CGFloat = 96
        let gap: CGFloat = 11.5
        return HStack(spacing: gap) {
            ZStack {
                Circle().fill(Color.white.opacity(0.15))
                DuckRingView(scene: scene, diameter: diameter, isLock: false,
                             flight: ReceiptFlight(start: CGSize(width: diameter + gap, height: -diameter * 0.12), rise: diameter * 0.33))
            }
            .frame(width: diameter, height: diameter)
            .zIndex(1)
            ZStack {
                Circle().fill(Color.white.opacity(0.15))
                RecordMark(plusSize: diameter * 0.3, textSize: diameter * 0.185).foregroundStyle(.white)
            }
            .frame(width: diameter, height: diameter)
        }
    }

    private var lock: some View {
        let diameter: CGFloat = 96
        return ZStack {
            Circle().fill(Color.white.opacity(0.15))
            DuckRingView(scene: scene, diameter: diameter, isLock: true,
                         flight: ReceiptFlight(start: CGSize(width: diameter * 0.74, height: -diameter * 0.08), rise: diameter * 0.2))
        }
        .frame(width: diameter, height: diameter)
        .clipped()
    }

    var body: some View {
        VStack(spacing: 6) {
            VStack(spacing: 2) {
                HStack(spacing: 2) { box(1); box(2); box(3); box(4) }
                HStack(spacing: 2) { box(5); box(6); box(7); box(8) }
            }
            HStack(spacing: 14) { home; lock }
            Text("\(entry.turn) - \(entry.step.rawValue)").font(.system(size: 12, weight: .bold)).foregroundStyle(.white).frame(height: 14)
        }
    }
}
