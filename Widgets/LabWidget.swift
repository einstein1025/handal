import SwiftUI
import WidgetKit

// 임시 시험판: 어떻게 그려야 위젯이 앞뒤 장면을 이어 그리는지 한눈에 본다. 앱에는 넣지 않는다.

struct LabEntry: TimelineEntry {
    let date: Date
    let index: Int
    var b: Bool { index % 2 == 1 }
}

struct LabProvider: TimelineProvider {
    func placeholder(in context: Context) -> LabEntry { LabEntry(date: Date(), index: 0) }
    func getSnapshot(in context: Context, completion: @escaping (LabEntry) -> Void) { completion(LabEntry(date: Date(), index: 0)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LabEntry>) -> Void) {
        let now = Date()
        var entries = [LabEntry(date: now, index: 0)]
        var when: TimeInterval = 4
        // 3초 간격 여섯 번, 그다음 1초 간격 열 번
        for index in 1...6 { entries.append(LabEntry(date: now.addingTimeInterval(when), index: index)); when += 3 }
        for index in 7...16 { entries.append(LabEntry(date: now.addingTimeInterval(when), index: index)); when += 1 }
        completion(Timeline(entries: entries, policy: .never))
    }
}

struct LabWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HandalLabWidget", provider: LabProvider()) { entry in
            LabView(entry: entry).containerBackground(for: .widget) { Color(red: 0.2, green: 0.27, blue: 0.33) }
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

    private var drawn: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2).fill(Color.white)
            VStack(spacing: 3) {
                Capsule().fill(Color.gray).frame(width: 10, height: 2)
                Capsule().fill(Color.gray).frame(width: 7, height: 2)
            }
        }
        .frame(width: 16, height: 24)
    }

    private var arc: some View {
        let angle: Double = b ? -55 : 55
        return paper
            .scaleEffect(b ? 1 : 0.3)
            .animation(.easeOut(duration: 0.25), value: entry.index)
            .rotationEffect(.degrees((b ? -8 : -40) - angle))
            .offset(y: -26)
            .rotationEffect(.degrees(angle))
            .offset(CGSize(width: 0, height: 14))
            .animation(.timingCurve(0.45, 0.05, 0.5, 1, duration: 0.9), value: entry.index)
    }

    private func slurp(_ index: Int) -> some View {
        paper
            .offset(y: b ? -26 : 0)
            .rotationEffect(.degrees(-8), anchor: .top)
            .animation(slow, value: entry.index)
            .frame(width: 24, height: 26, alignment: .top)
    }

    @ViewBuilder
    private func cell(_ number: Int) -> some View {
        switch number {
        case 1: paper.offset(x: x).animation(slow, value: entry.index)
        case 2: paper.offset(x: x)
        case 3: paper.scaleEffect(b ? 1 : 0.3).offset(x: x).animation(slow, value: entry.index)
        case 4: arc
        case 5: Circle().fill(Color.white).frame(width: 14, height: 14).offset(x: x).animation(slow, value: entry.index)
        case 6: drawn.offset(x: x).animation(slow, value: entry.index)
        case 7: paper.offset(x: x).animation(slow, value: entry.index).opacity(b ? 1 : 0).animation(.linear(duration: 0.15), value: entry.index)
        case 8: paper.offset(x: x).animation(slow, value: entry.index).opacity(b ? 1 : 0.02).animation(.linear(duration: 0.15), value: entry.index)
        case 9: slurp(9).clipShape(UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 12))
        case 10: slurp(10).clipShape(UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 12))
                .opacity(b ? 1 : 0).animation(.linear(duration: 0.05), value: entry.index)
        case 11: slurp(11).mask(alignment: .top) { Rectangle() }
        case 12: arc.opacity(b ? 1 : 0).animation(.linear(duration: 0.15), value: entry.index)
        case 13: arc.scaleEffect(b ? 1 : 0.01)
        case 14: paper.offset(x: x).animation(b ? slow : nil, value: entry.index).opacity(b ? 1 : 0.02).animation(b ? .linear(duration: 0.15) : nil, value: entry.index)
        case 15: Circle().stroke(Color.white, lineWidth: 1.5).frame(width: 40, height: 40).scaleEffect(b ? 1 : 0.01).opacity(b ? 0 : 0.9).animation(b ? .easeOut(duration: 0.5) : nil, value: entry.index)
        default: drawn.geometryGroup().offset(x: x).animation(slow, value: entry.index)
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

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 2) { box(1); box(2); box(3); box(4) }
            HStack(spacing: 2) { box(5); box(6); box(7); box(8) }
            HStack(spacing: 2) { box(9); box(10); box(11); box(12) }
            HStack(spacing: 2) { box(13); box(14); box(15); box(16) }
            Text("장면 \(entry.index)").font(.system(size: 12, weight: .bold)).foregroundStyle(.white).frame(height: 14)
        }
    }
}
