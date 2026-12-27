import AppIntents
import SwiftUI
import WidgetKit

// 잠금 화면에서 빠른 입력 창으로 바로 가는 두 가지 길.
// 위젯과 우리 버튼 안에는 글자 칸을 넣을 수 없어서(아이폰 제한) 누르면 앱의 빠른 입력 창을 연다.
// 앱을 열지 않고 적는 길은 아이폰의 '단축어' 버튼으로 쓰는 "바로 적기"다 (App/Services/QuickAddIntent.swift).

/// 앱의 + 메뉴에 있는 빠른 입력과 같은 그림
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
        .description("누르면 빠른 입력 창이 바로 열려요")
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

/// 그림 + 작은 이름. 옆에 놓이는 남은 예산 위젯("남음 / 34.8만")과 글자 크기를 맞춘다.
private struct QuickEntryAccessoryView: View {
    @Environment(\.widgetRenderingMode) private var renderingMode

    private var ink: WidgetInk { WidgetInk(renderingMode) }

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 2) {
                Image(systemName: quickEntrySymbol)
                    .font(.system(size: 22, weight: .semibold))
                    // 연필이 오른쪽 위로 삐져나온 그림이라 살짝 옮겨야 가운데로 보인다
                    .offset(x: 1)
                Text("입력")
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(ink.primary)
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
