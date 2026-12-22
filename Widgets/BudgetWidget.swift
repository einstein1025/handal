import SwiftUI
import WidgetKit

/// 남은 예산 위젯: 홈 화면 작은 크기 + 잠금 화면 원형·한 줄.
struct BudgetWidget: Widget {
    static let kind = "HandalBudgetWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: BudgetWidget.kind, provider: WidgetTimelineProvider()) { entry in
            BudgetWidgetView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("남은 예산")
        .description("이번 달 예산과 남은 금액을 보여줘요")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryInline])
    }
}

private struct BudgetWidgetView: View {
    let snapshot: WidgetSnapshot

    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        content
            .dynamicTypeSize(...DynamicTypeSize.large)
            .containerBackground(for: .widget) {
                containerFill
            }
            .widgetURL(HandalDeepLink.ledger(nil).url)
    }

    /// 홈 화면은 Theme 바탕. 잠금 화면(액세서리) 위젯은 투명 바탕 위에 그려야
    /// 비비드 모드에서 불투명한 면이 글자를 덮지 않는다.
    private var containerFill: Color {
        switch family {
        case .accessoryCircular, .accessoryInline, .accessoryRectangular:
            return Color.clear
        default:
            return Theme.widgetBackground
        }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            BudgetCircularView(snapshot: snapshot)
        case .accessoryInline:
            BudgetInlineView(snapshot: snapshot)
        default:
            BudgetSmallView(snapshot: snapshot, ink: WidgetInk(renderingMode))
        }
    }
}

// MARK: - Small

/// [링 65%]            [12월]
///
/// 남은 예산
/// 347,700원
/// 하루 12,400원
private struct BudgetSmallView: View {
    let snapshot: WidgetSnapshot
    let ink: WidgetInk

    private var status: BudgetStatus { snapshot.budget }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            topRow
            Spacer(minLength: 4)
            figures
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilitySummary)
    }

    private var topRow: some View {
        HStack(alignment: .top, spacing: 6) {
            gauge
            Spacer(minLength: 0)
            WidgetMonthTag(text: DateText.monthShort(snapshot.month), ink: ink)
        }
    }

    @ViewBuilder
    private var gauge: some View {
        if status.hasBudget {
            ZStack {
                RingGauge(
                    progress: status.progress,
                    tint: ink.tinted(WidgetBudgetCopy.tint(for: status)),
                    lineWidth: 6,
                    trackColor: ink.track
                )
                .widgetAccentable()
                Text(verbatim: WonFormat.percent(status.progress))
                    .font(.system(size: 11, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(ink.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 7)
            }
            .frame(width: 44, height: 44)
        } else {
            Image(systemName: "wonsign")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(ink.accent)
                .frame(width: 44, height: 44)
                .background(ink.softFill, in: Circle())
                .widgetAccentable()
        }
    }

    private var figures: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: headline)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(snapshot.isOverBudget ? ink.tinted(Theme.dangerText) : ink.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(verbatim: amountText)
                .font(.system(size: 22, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(snapshot.isOverBudget ? ink.tinted(Theme.danger) : ink.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .contentTransition(.numericText())
            Text(verbatim: footnote.text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(footnote.color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    private var headline: String {
        guard status.hasBudget else { return "이번 달 지출" }
        return snapshot.isOverBudget ? "예산 초과" : "남은 예산"
    }

    private var amountText: String {
        guard status.hasBudget else { return snapshot.amount(status.spent) }
        return snapshot.amount(snapshot.isOverBudget ? status.overAmount : status.remaining)
    }

    private var footnote: (text: String, color: Color) {
        guard status.hasBudget else {
            return ("예산을 정해 보세요", ink.accent)
        }
        if snapshot.isOverBudget {
            if snapshot.hidesAmounts {
                return ("예산을 넘었어요", ink.secondary)
            }
            return ("예산 " + WonFormat.full(status.budget), ink.secondary)
        }
        if status.phase != .current {
            return ("예산 " + snapshot.amount(status.budget), ink.secondary)
        }
        if status.paceState == .fast {
            // 월말 예측은 쓰지 않는다. 쓴 비율은 링에 이미 있으니 남은 날 기준 하루 금액을 알려 준다.
            let warn = ink.tinted(Theme.warningText)
            if status.remainingAfterPending < 0 {
                return ("예정 지출 더하면 넘어요", warn)
            }
            if status.dailyAllowance <= 0 {
                return ("더 쓰면 넘어요", warn)
            }
            if snapshot.hidesAmounts {
                return ("조금 아껴 써요", warn)
            }
            return ("하루 " + WonFormat.full(status.dailyAllowance) + " 안으로", warn)
        }
        if status.dailyAllowance <= 0 {
            return ("더 쓰면 넘어요", ink.tinted(Theme.warningText))
        }
        if snapshot.hidesAmounts {
            let calm = status.paceState == .comfortable ? "여유 있어요" : "잘 쓰고 있어요"
            return (calm, ink.secondary)
        }
        return ("하루 " + WonFormat.full(status.dailyAllowance), ink.secondary)
    }

    private var accessibilitySummary: String {
        let spokenAmount = snapshot.hidesAmounts ? "금액 숨김" : amountText
        var parts: [String] = [headline + " " + spokenAmount]
        if status.hasBudget {
            parts.append("예산의 " + WonFormat.percent(status.progress) + " 사용")
        }
        parts.append(footnote.text)
        return parts.joined(separator: ", ")
    }
}

// MARK: - Lock Screen circular

/// 배터리처럼 남은 예산만큼 차 있는 원형 게이지.
/// 가운데 두 줄: "남음 / 34.8만", 넘었으면 "초과 / 5.8만" (금액 숨기기면 "남음 / 35%", "예산 / 초과").
private struct BudgetCircularView: View {
    let snapshot: WidgetSnapshot

    private var status: BudgetStatus { snapshot.budget }

    var body: some View {
        if status.hasBudget {
            gauge
        } else {
            spendingBadge
        }
    }

    private var remainingRatio: Double {
        guard status.budget > 0 else { return 0 }
        let ratio = Double(status.remaining) / Double(status.budget)
        return min(max(ratio, 0), 1)
    }

    private var centerCaption: String {
        if snapshot.isOverBudget {
            return snapshot.hidesAmounts ? "예산" : "초과"
        }
        return "남음"
    }

    private var centerValue: String {
        if snapshot.isOverBudget {
            return snapshot.hidesAmounts ? "초과" : WonFormat.compact(status.overAmount)
        }
        if snapshot.hidesAmounts {
            return WonFormat.percent(remainingRatio)
        }
        return WonFormat.compact(status.remaining)
    }

    private var spokenText: String {
        if snapshot.hidesAmounts && !snapshot.isOverBudget {
            return "남은 예산 " + WonFormat.percent(remainingRatio)
        }
        return WidgetBudgetCopy.longLine(snapshot)
    }

    private var gauge: some View {
        Gauge(value: remainingRatio, in: 0...1) {
            Text("남은 예산")
        } currentValueLabel: {
            VStack(spacing: 0) {
                Text(verbatim: centerCaption)
                    .font(.system(size: 9, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(verbatim: centerValue)
                    // "71.4만"처럼 긴 금액이 테두리에 닿지 않는 크기
                    .font(.system(size: 12, weight: .bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetAccentable()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenText)
    }

    private var spendingBadge: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Text(verbatim: DateText.monthShort(snapshot.month))
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .widgetAccentable()
                Text(verbatim: snapshot.compactAmount(status.spent))
                    .font(.system(size: 15, weight: .bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .padding(.horizontal, 6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(WidgetBudgetCopy.longLine(snapshot))
    }
}

// MARK: - Lock Screen inline

/// 잠금 화면 시계 위 한 줄 (원 표시 아이콘 + 문구). 자리가 모자라면 짧은 표기로 바꾼다.
private struct BudgetInlineView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        ViewThatFits {
            inlineLabel(WidgetBudgetCopy.longLine(snapshot))
            inlineLabel(WidgetBudgetCopy.shortLine(snapshot))
        }
    }

    private func inlineLabel(_ text: String) -> some View {
        Label {
            Text(verbatim: text)
        } icon: {
            Image(systemName: snapshot.isOverBudget ? "exclamationmark.circle" : "wonsign.circle")
        }
    }
}
