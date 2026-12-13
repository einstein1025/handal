import SwiftUI
import WidgetKit

/// 이번 달 요약 위젯 (중간 크기): 왼쪽 지출·예산, 오른쪽 다가오는 일정.
struct MonthSummaryWidget: Widget {
    static let kind = "HandalMonthSummaryWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: MonthSummaryWidget.kind, provider: WidgetTimelineProvider()) { entry in
            MonthSummaryWidgetView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("이번 달 요약")
        .description("이번 달 지출과 남은 예산, 다가오는 일정을 함께 보여줘요")
        .supportedFamilies([.systemMedium])
    }
}

/// 12월 지출              | 다가오는 일정    (+ 지출)
/// 652,300원              | | 팀 회의
///                        | | 오늘 오후 2:00
/// [=========|----]       | | 엄마 생신
/// 남은 예산 347,700원     | | 내일
private struct MonthSummaryWidgetView: View {
    let snapshot: WidgetSnapshot

    @Environment(\.widgetRenderingMode) private var renderingMode

    private var ink: WidgetInk { WidgetInk(renderingMode) }
    private var status: BudgetStatus { snapshot.budget }

    /// 왼쪽 제목 줄과 오른쪽 + 버튼 줄의 높이 (두 열의 첫 줄을 맞춘다)
    private var headerHeight: CGFloat { 24 }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            spendingColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Rectangle()
                .fill(ink.hairline)
                .frame(width: 1)
                .padding(.vertical, 2)
            agendaColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
        .containerBackground(for: .widget) {
            Theme.widgetBackground
        }
        .widgetURL(HandalDeepLink.ledger(nil).url)
    }

    // MARK: Spending (left)

    private var spendingColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: DateText.monthShort(snapshot.month) + " 지출")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(ink.secondary)
                .lineLimit(1)
                .frame(height: headerHeight)
            Text(verbatim: snapshot.amount(status.spent))
                .font(.system(size: 24, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(ink.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .contentTransition(.numericText())
                .padding(.top, 2)
            Spacer(minLength: 8)
            budgetBlock
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spendingAccessibilityText)
    }

    /// "12월 지출 652,300원, 예산의 65%, 남은 예산 347,700원" (금액 숨기기면 금액을 읽지 않는다)
    private var spendingAccessibilityText: String {
        let title = DateText.monthShort(snapshot.month) + " 지출"
        var parts: [String] = []
        if snapshot.hidesAmounts {
            parts.append(title + " 금액 숨김")
            if status.hasBudget {
                parts.append("예산의 " + WonFormat.percent(status.progress))
            }
            return parts.joined(separator: ", ")
        }
        parts.append(title + " " + WonFormat.full(status.spent))
        if status.hasBudget {
            parts.append("예산의 " + WonFormat.percent(status.progress))
            if snapshot.isOverBudget {
                parts.append("예산 초과 " + WonFormat.full(status.overAmount))
            } else {
                parts.append("남은 예산 " + WonFormat.full(status.remaining))
            }
        }
        return parts.joined(separator: ", ")
    }

    @ViewBuilder
    private var budgetBlock: some View {
        if status.hasBudget {
            VStack(alignment: .leading, spacing: 6) {
                ProgressBar(
                    progress: status.progress,
                    tint: ink.tinted(WidgetBudgetCopy.tint(for: status)),
                    marker: ink.isFullColor ? status.expectedPace : nil,
                    height: 6,
                    trackColor: ink.track,
                    surface: Theme.widgetBackground
                )
                .widgetAccentable()
                .padding(.vertical, 5)
                .accessibilityLabel("예산 사용률")
                remainingLine
            }
        } else {
            Text("예산을 정하면 남은 금액도 알려 드려요")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(ink.secondary)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var remainingLine: some View {
        HStack(spacing: 4) {
            Text(verbatim: snapshot.isOverBudget ? "예산 초과" : "남은 예산")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(snapshot.isOverBudget ? ink.tinted(Theme.dangerText) : ink.secondary)
                .lineLimit(1)
                .fixedSize()
            Text(verbatim: snapshot.amount(snapshot.isOverBudget ? status.overAmount : status.remaining))
                .font(.system(size: 12, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(snapshot.isOverBudget ? ink.tinted(Theme.dangerText) : ink.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .layoutPriority(1)
        }
    }

    // MARK: Agenda (right)

    private var agendaColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text("다가오는 일정")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(ink.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                addLink
            }
            .frame(height: headerHeight)
            if snapshot.upcoming.isEmpty {
                emptyAgenda
            } else {
                ViewThatFits(in: .vertical) {
                    upcomingList(limit: 3)
                    upcomingList(limit: 2)
                    upcomingList(limit: 1)
                }
            }
        }
    }

    /// 지출 바로 기록하기. 일정 열 머리에 있어도 무엇을 더하는지 헷갈리지 않게 "+ 지출"로 적는다.
    /// 보이는 알약은 24pt, 누르는 영역은 사방 8pt 더 넓다.
    private var addLink: some View {
        Link(destination: HandalDeepLink.addExpense.url) {
            HStack(spacing: 2) {
                Image(systemName: "plus")
                    .font(.system(size: 10, weight: .bold))
                Text("지출")
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundStyle(ink.accent)
            .padding(.horizontal, 9)
            .frame(height: headerHeight)
            .background(ink.softFill, in: Capsule())
            .padding(8)
            .contentShape(Rectangle())
        }
        .padding(-8)
        .widgetAccentable()
        .accessibilityLabel("지출 기록하기")
    }

    private func upcomingList(limit: Int) -> some View {
        let shown = Array(snapshot.upcoming.prefix(limit))
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(shown) { occurrence in
                Link(destination: HandalDeepLink.day(max(EventExpander.firstDay(of: occurrence), snapshot.today)).url) {
                    WidgetEventLine(
                        title: WidgetEventText.title(occurrence),
                        detail: WidgetEventText.upcomingDetail(occurrence, now: snapshot.date, today: snapshot.today),
                        color: occurrence.color,
                        ink: ink,
                        highlightsDetail: snapshot.isInProgress(occurrence)
                    )
                }
            }
        }
    }

    private var emptyAgenda: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("일주일 안에 잡힌 일정이 없어요")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(ink.secondary)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            Link(destination: HandalDeepLink.addEvent.url) {
                HStack(spacing: 3) {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                    Text("일정 추가")
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(ink.accent)
                .padding(.vertical, 4)
            }
            .widgetAccentable()
        }
    }
}
