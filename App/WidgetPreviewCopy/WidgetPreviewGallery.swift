import SwiftUI
import WidgetKit

/// 임시: 위젯 모습을 시뮬레이터에서 찍기 위한 화면 (이 가지에서만 쓴다)
struct RootOrPreview: View {
    var body: some View {
        if let page = UserDefaults.standard.string(forKey: "WidgetPage") {
            WidgetPreviewGallery(page: page)
        } else {
            RootView()
        }
    }
}

struct WidgetPreviewGallery: View {
    let page: String

    private static func day(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        CalendarMath.date(on: DayKey(year: year, month: month, day: day), hour: hour, minute: minute)
    }

    private static let base = day(2026, 12, 16, 9, 41)

    private static func make(
        now: Date = base,
        shownAt: Date? = nil,
        budget: Won? = nil,
        hides: Bool = false,
        long: Bool = false,
        extra: Won = 0,
        empty: Bool = false,
        only: String? = nil
    ) -> WidgetSnapshot {
        var data = empty ? DefaultData.makeInitial() : SampleData.make(now: now)
        #if DEBUG
        if long { ScreenshotMode.applyLongTitles(to: &data, now: now) }
        #endif
        if let budget { data.settings.defaultMonthlyBudget = budget }
        data.settings.hideAmountsInWidgets = hides
        if let only { data.events = data.events.filter { $0.title == only } }
        if extra > 0 {
            let at = now.addingTimeInterval(-3600)
            data.transactions.append(TransactionRecord(
                kind: .expense, amount: extra, title: "큰 지출", date: at,
                categoryID: nil, paymentMethodID: PaymentMethod.cashID, note: "",
                createdAt: at, updatedAt: at
            ))
        }
        return WidgetSnapshotBuilder.snapshot(data: data, date: shownAt ?? now)
    }

    var body: some View {
        ZStack {
            background.ignoresSafeArea()
            content
        }
        .statusBarHidden()
    }

    private var background: some View {
        LinearGradient(
            colors: isLock ? [Color(red: 0.10, green: 0.13, blue: 0.30), Color(red: 0.30, green: 0.20, blue: 0.42)]
                : [Color(red: 0.62, green: 0.72, blue: 0.86), Color(red: 0.80, green: 0.74, blue: 0.84)],
            startPoint: .top, endPoint: .bottom
        )
    }

    private var isLock: Bool { page.hasPrefix("lock") || page == "tint" }

    private func home<V: View>(_ width: CGFloat, _ height: CGFloat, _ view: V) -> some View {
        view
            .padding(16)
            .frame(width: width, height: height)
            .background(Theme.widgetBackground)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func tinted<V: View>(_ width: CGFloat, _ height: CGFloat, _ view: V) -> some View {
        view
            .environment(\.widgetRenderingMode, .accented)
            .environment(\.colorScheme, .dark)
            .padding(16)
            .frame(width: width, height: height)
            .background(Color.black.opacity(0.45))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func budget(_ snapshot: WidgetSnapshot, _ side: CGFloat = 158) -> some View {
        home(side, side, BudgetSmallView(snapshot: snapshot, ink: WidgetInk(.fullColor)))
    }

    private func today(_ snapshot: WidgetSnapshot, _ side: CGFloat = 158) -> some View {
        home(side, side, TodayWidgetView(snapshot: snapshot))
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case "budget":
            VStack(spacing: 20) {
                HStack(spacing: 22) { budget(Self.make()); budget(Self.make(budget: 330_000)) }
                HStack(spacing: 22) { budget(Self.make(budget: 200_000)); budget(Self.make(budget: 0)) }
                HStack(spacing: 22) { budget(Self.make(hides: true)); budget(Self.make(budget: 15_000_000, extra: 1_234_567)) }
                HStack(spacing: 22) { budget(Self.make(), 148); budget(Self.make(budget: 12_000_000, extra: 1_234_567), 148) }
            }
        case "today":
            VStack(spacing: 20) {
                HStack(spacing: 22) {
                    today(Self.make())
                    today(Self.make(shownAt: Self.day(2026, 12, 16, 10, 20)))
                }
                HStack(spacing: 22) {
                    today(Self.make(long: true))
                    today(Self.make(shownAt: Self.day(2026, 12, 25, 9, 0)))
                }
                HStack(spacing: 22) {
                    today(Self.make(shownAt: Self.day(2026, 12, 16, 23, 0)))
                    today(Self.make(shownAt: Self.day(2026, 12, 29, 9, 0)))
                }
                HStack(spacing: 22) {
                    today(Self.make(long: true), 148)
                    today(Self.make(empty: true), 148)
                }
            }
        case "month":
            VStack(spacing: 18) {
                home(338, 158, MonthSummaryWidgetView(snapshot: Self.make()))
                home(338, 158, MonthSummaryWidgetView(snapshot: Self.make(budget: 200_000, long: true)))
                home(338, 158, MonthSummaryWidgetView(snapshot: Self.make(shownAt: Self.day(2026, 12, 29, 9, 0))))
                home(321, 148, MonthSummaryWidgetView(snapshot: Self.make(budget: 15_000_000, extra: 1_234_567)))
            }
        case "month2":
            VStack(spacing: 18) {
                home(338, 158, MonthSummaryWidgetView(snapshot: Self.make(budget: 0, empty: true)))
                home(338, 158, MonthSummaryWidgetView(snapshot: Self.make(hides: true)))
                home(338, 158, MonthSummaryWidgetView(snapshot: Self.make(shownAt: Self.day(2026, 12, 16, 10, 20))))
            }
        case "calendar":
            VStack(spacing: 22) {
                home(338, 354, CalendarWidgetView(snapshot: Self.make()))
                home(338, 354, CalendarWidgetView(snapshot: Self.make(now: Self.day(2026, 8, 19, 9, 41))))
            }
        case "calendar2":
            VStack(spacing: 22) {
                home(338, 354, CalendarWidgetView(snapshot: Self.make(budget: 200_000, long: true)))
                home(321, 324, CalendarWidgetView(snapshot: Self.make(shownAt: Self.day(2026, 12, 25, 9, 0))))
            }
        case "week":
            VStack(spacing: 20) {
                home(338, 158, WeekWidgetView(snapshot: Self.make()))
                home(338, 158, WeekWidgetView(snapshot: Self.make(long: true)))
                home(338, 158, WeekWidgetView(snapshot: Self.make(shownAt: Self.day(2026, 12, 29, 9, 0))))
                home(321, 148, WeekWidgetView(snapshot: Self.make(shownAt: Self.day(2026, 12, 25, 9, 0))))
            }
        case "tint":
            VStack(spacing: 22) {
                HStack(spacing: 22) {
                    tinted(158, 158, BudgetSmallView(snapshot: Self.make(), ink: WidgetInk(.accented)))
                    tinted(158, 158, TodayWidgetView(snapshot: Self.make()))
                }
                tinted(338, 158, WeekWidgetView(snapshot: Self.make()))
                tinted(338, 354, CalendarWidgetView(snapshot: Self.make()))
            }
        case "lock2":
            VStack(spacing: 34) {
                lockRow(Self.make(shownAt: Self.day(2026, 12, 16, 10, 20)))
                lockRow(Self.make(shownAt: Self.day(2026, 12, 16, 11, 30), budget: 15_000_000, long: true, extra: 1_234_567))
                lockRow(Self.make(budget: 293_908), width: 153, height: 68, outlined: true)
                lockRow(Self.make(shownAt: Self.day(2026, 12, 29, 9, 0), budget: 0))
                lockRow(Self.make(only: "치과"))
            }
            .environment(\.widgetRenderingMode, .vibrant)
            .environment(\.colorScheme, .dark)
        default:
            VStack(spacing: 34) {
                lockRow(Self.make())
                lockRow(Self.make(budget: 200_000, long: true))
                lockRow(Self.make(shownAt: Self.day(2026, 12, 25, 9, 0)))
                lockRow(Self.make(budget: 0, empty: true))
                lockRow(Self.make(hides: true))
            }
            .environment(\.widgetRenderingMode, .vibrant)
            .environment(\.colorScheme, .dark)
        }
    }

    private func lockRow(_ snapshot: WidgetSnapshot, width: CGFloat = 160, height: CGFloat = 72, outlined: Bool = false) -> some View {
        VStack(spacing: 8) {
            BudgetInlineView(snapshot: snapshot)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 250)
            HStack(spacing: 16) {
                BudgetCircularView(snapshot: snapshot, ink: WidgetInk(.vibrant))
                    .frame(width: 72, height: 72)
                AgendaAccessoryView(snapshot: snapshot)
                    .frame(width: width, height: height)
                    .overlay { if outlined { Rectangle().stroke(Color.white.opacity(0.35), lineWidth: 0.5) } }
            }
        }
        .foregroundStyle(.white)
    }
}
