import AppIntents
import SwiftUI
import WidgetKit

// 잠금 화면에서 빠른 입력 창으로 바로 가는 두 가지 길.
// 위젯과 우리 버튼 안에는 글자 칸을 넣을 수 없어서(아이폰 제한) 누르면 앱의 빠른 입력 창을 연다.
// 앱을 열지 않고 적는 길은 아이폰의 '단축어' 위젯이나 버튼에 맞춰 쓰는 "바로 적기"다 (App/Services/QuickAddIntent.swift).
// 우리 위젯 단추로는 안 된다: iOS 26.2에서 네 가지로 눌러 봤지만 글자 칸이 뜨지 않았다 (2026-12-29, SPEC §9).

/// 앱의 + 메뉴에 있는 빠른 입력과 같은 그림 (맨 아래 버튼)
private let quickEntrySymbol = "square.and.pencil"

// MARK: - Lock Screen widget

/// 잠금 화면 원형 위젯: 누르면 빠른 입력 창이 열린다.
struct QuickEntryWidget: Widget {
    static let kind = "HandalQuickEntryWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: QuickEntryWidget.kind, provider: QuickEntryProvider()) { _ in
            QuickEntryAccessoryView()
        }
        .configurationDisplayName("빠른 입력")
        .description("누르면 앱의 빠른 입력 창이 열려요")
        .supportedFamilies([.accessoryCircular])
    }
}

/// 늘 같은 모습이라 새로 고칠 것이 없다
private struct QuickEntryProvider: TimelineProvider {
    struct Entry: TimelineEntry {
        let date: Date
    }

    func placeholder(in context: Context) -> Entry {
        Entry(date: Date())
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [Entry(date: Date())], policy: .never))
    }
}

/// 더하기 + "기록". 오리 위젯과 나란히 놓이는 모양이다 (사용자가 그린 잠금 화면 2026-12-28).
private struct QuickEntryAccessoryView: View {
    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            RecordMark(plusSize: 23, textSize: 13)
                .foregroundStyle(.primary)
                .widgetAccentable()
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("빠른 입력")
        // 잠금 화면 위젯은 투명 바탕 (불투명한 면은 비비드 모드에서 글자를 덮는다)
        .containerBackground(for: .widget) {
            Color.clear
        }
        .widgetURL(HandalDeepLink.quickEntry.url)
    }
}

// MARK: - Control

/// 잠금 화면 맨 아래(손전등·카메라 자리), 제어 센터, 동작 버튼에 넣는 버튼. iOS 18부터 있다.
@available(iOS 18.0, *)
struct QuickEntryControl: ControlWidget {
    static let kind = "HandalQuickEntryControl"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: QuickEntryControl.kind) {
            ControlWidgetButton(action: OpenQuickEntryIntent()) {
                Label("빠른 입력", systemImage: quickEntrySymbol)
            }
        }
        .displayName("빠른 입력")
        .description("한 줄로 적어 지출, 수입, 일정을 기록해요")
    }
}
