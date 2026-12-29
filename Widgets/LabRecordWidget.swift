import AppIntents
import SwiftUI
import WidgetKit

// 임시 시험: 단추 넷 (Shared/LabRecord.swift)

private struct LabRecordEntry: TimelineEntry { let date: Date }

private struct LabRecordProvider: TimelineProvider {
    func placeholder(in context: Context) -> LabRecordEntry { LabRecordEntry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (LabRecordEntry) -> Void) { completion(LabRecordEntry(date: Date())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LabRecordEntry>) -> Void) {
        completion(Timeline(entries: [LabRecordEntry(date: Date())], policy: .never))
    }
}

struct LabRecordWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HandalLabRecordWidget", provider: LabRecordProvider()) { _ in
            HStack(spacing: 2) {
                Button(intent: LabAskIntent()) { mark("A") }.accessibilityLabel("시험A")
                Button(intent: LabAskInsideIntent()) { mark("B") }.accessibilityLabel("시험B")
                Button(intent: LabChainIntent()) { mark("C") }.accessibilityLabel("시험C")
                Button(intent: LabAppAskIntent()) { mark("D") }.accessibilityLabel("시험D")
            }
            .buttonStyle(.plain)
            .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("시험 단추")
        .description("시험")
        .supportedFamilies([.accessoryRectangular])
    }

    private func mark(_ name: String) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.25))
            Text(verbatim: name).font(.system(size: 20, weight: .bold))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
