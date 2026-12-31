import SwiftUI
import UIKit

#if DEBUG
/// 화면 캡처 모드 (Debug 빌드에서만 있다. 아이폰에 설치하는 Release 빌드에는 들어가지 않는다).
///
/// GitHub Actions 의 `screenshots.yml` 이 시뮬레이터에서 앱을 아래 실행 인자로 켜고 화면을 찍는다.
/// - `-HandalScreenshot <장면>`: `Scene` 의 이름 (calendar, ledger, manage …)
/// - `-HandalScreenshotPage <n>`: 화면 높이만큼 n 번 아래로 내린 모습 (0 = 맨 위)
///
/// 예시 데이터를 쓰고, 디스크·위젯·알림은 건드리지 않는다 (`AppStore.screenshot`).
/// 이름이 틀리면 캡처 모드가 꺼진 채로 평소처럼 켜진다.
enum ScreenshotMode {
    enum Scene: String, CaseIterable {
        case onboarding
        case calendar
        case day
        case ledger
        case manage
        case budget
        case payments
        case recurring
        case categories
        /// 설정 > 도움말: 잠금 화면에서 빠른 입력
        case lockGuide
        case search
        case expense
        case event
        /// 저장해 둔 지출을 고치는 창
        case expenseEdit
        /// 새 일정을 쓰다가 창을 아래로 밀었을 때의 확인 창
        case leave
        /// 새 고정 지출 창 (금액만 적는 단계)
        case recurringAdd
        /// 새 지출 창에서 금액을 적고 "다음"을 누른 모습 (내용·카테고리를 고르는 단계)
        case expenseNext
        /// 가계부에서 카드를 눌렀을 때의 카드 창
        case card
        /// 새 지출을 저장한 직후 (영수증 알림)
        case saved
        /// 카드 창에서 "꾸미기"를 누른 모습 (무늬와 색 고르기)
        case cardStyle
        /// 일정도 내역도 없는 날의 하루 상세
        case emptyDay
        /// 빠른 입력 창에 몇 줄 적은 모습
        case quick
        /// 빠른 입력에 한 줄 적고 있는 모습 (자판이 올라와 있다)
        case quickTyping
        /// 구독만 보는 달력
        case subscriptions
        /// 예산을 넘긴 가계부 (오리가 배불러 힘들어한다)
        case overBudget
        /// 가계부의 내역 · 분석 탭 (요약은 `ledger`)
        case ledgerHistory
        case ledgerAnalysis
        /// 가계부에서 지난달을 볼 때
        case ledgerPast
        /// 달력 보기 방식: 스택형 · 목록 (상세형은 `calendar`)
        case calendarStack
        case calendarList
        /// 달력에서 "일정명 표시"를 켠 모습, "주"를 고른 모습
        case calendarNames
        case calendarWeek
        /// 달력에서 수입과 지출이 여러 건인 날을 고른 모습
        case calendarMixed
        /// 달력에서 지출을 이어 둔 일정이 있는 날을 고른 모습
        case calendarDay
        /// 달력에서 한 건만 적은 날을 고른 모습 (날짜 옆에 합계가 없어야 한다)
        case calendarSingle
        /// 이어 둔 지출이 한 건뿐인 일정이 있는 날: 달력 아래 카드와 하루 창 (같은 금액이 두 번 나오지 않아야 한다)
        case calendarOneLinked
        case dayOneLinked
        /// 일정 창 (그 일정에 쓴 돈)
        case eventDetail
        /// 이어 둔 지출이 한 건뿐인 일정 창 (합계와 막대가 없어야 한다)
        case eventDetailSingle
        /// 일정에 지출 여러 건을 잇는 창
        case linkExpenses
        /// 지출 한 건을 어느 일정에 이을지 고르는 창
        case linkEvent

        /// 이 장면이 보여 줄 탭
        var tab: AppTab {
            switch self {
            case .onboarding, .calendar, .day, .event, .leave, .emptyDay, .subscriptions,
                 .calendarStack, .calendarList, .calendarNames, .calendarWeek, .calendarMixed,
                 .calendarDay, .calendarSingle, .calendarOneLinked, .dayOneLinked,
                 .eventDetail, .eventDetailSingle, .linkExpenses:
                return .calendar
            case .ledger, .search, .expense, .expenseEdit, .expenseNext, .card, .saved, .cardStyle, .quick, .quickTyping,
                 .overBudget, .ledgerHistory, .ledgerAnalysis, .ledgerPast, .linkEvent:
                return .ledger
            case .manage, .budget, .payments, .recurring, .categories, .lockGuide, .recurringAdd:
                return .manage
            }
        }

        /// 탭 위에 띄울 시트 (없으면 nil)
        @MainActor
        func sheet(store: AppStore) -> AppSheet? {
            switch self {
            case .day:
                return .day(store.today)
            case .emptyDay:
                let day = (1...60).lazy.map { store.today.adding(days: $0) }.first {
                    store.occurrences(on: $0).isEmpty && store.entries(on: $0).isEmpty
                }
                return day.map { .day($0) }
            case .search:
                return .search
            case .subscriptions:
                return .subscriptions(month: store.currentMonth)
            case .expense, .expenseNext:
                return .transaction(.create(kind: .expense, date: store.now))
            case .quick, .quickTyping:
                return .quickEntry(date: store.now)
            case .event, .leave:
                return .event(.create(date: store.now))
            case .recurringAdd:
                return .recurring(.create(kind: .expense))
            case .expenseEdit:
                let latest = store.data.transactions
                    .filter { $0.kind == .expense && !$0.isInstallment && $0.recurringRuleID == nil }
                    .max { $0.date < $1.date }
                return latest.map { .transaction(.edit(id: $0.id)) }
            case .card, .cardStyle:
                return store.activeCards.first.map { .paymentMethod(id: $0.id, month: store.currentMonth) }
            case .dayOneLinked:
                return ScreenshotMode.linkedEvent(in: store).map { .day($0.firstDay) }
            case .eventDetail, .eventDetailSingle:
                return ScreenshotMode.linkedEvent(in: store).map { .eventDetail(id: $0.id, start: $0.start) }
            case .linkExpenses:
                return ScreenshotMode.linkedEvent(in: store).map { .linkExpenses(eventID: $0.id, start: $0.start) }
            case .linkEvent:
                let linked = store.data.transactions.first { $0.eventLink != nil }
                return linked.map { .linkEvent(transactionID: $0.id) }
            case .onboarding, .calendar, .ledger, .manage, .budget, .payments, .recurring, .categories, .lockGuide, .saved, .overBudget,
                 .ledgerHistory, .ledgerAnalysis, .ledgerPast, .calendarStack, .calendarList,
                 .calendarNames, .calendarWeek, .calendarMixed, .calendarDay, .calendarSingle, .calendarOneLinked:
                return nil
            }
        }

        /// 가계부 안에서 보여 줄 탭 (가계부 장면이 아니면 요약)
        var ledgerPage: LedgerPage {
            switch self {
            case .ledgerHistory, .linkEvent: return .history
            case .ledgerAnalysis: return .analysis
            default: return .summary
            }
        }

        /// 달력 보기 방식
        var calendarStyle: CalendarStyle {
            switch self {
            case .calendarStack: return .stack
            case .calendarList: return .list
            default: return .detail
            }
        }
    }

    static let scene: Scene? = UserDefaults.standard.string(forKey: "HandalScreenshot").flatMap(Scene.init(rawValue:))
    static let page: Int = max(0, UserDefaults.standard.integer(forKey: "HandalScreenshotPage"))
    /// `-HandalScreenshotLong YES`: 긴 제목이 잘리지 않는지 보려고 예시 데이터의 제목을 길게 바꾼다
    static let longTitles: Bool = UserDefaults.standard.bool(forKey: "HandalScreenshotLong")

    /// 장면을 다 맞췄다는 신호 파일 (앱 데이터 폴더의 tmp 안). 내용은 "장면-쪽수".
    /// 캡처 쪽(screenshots.yml)은 이 파일이 생길 때까지 기다렸다가 찍는다.
    /// 시뮬레이터가 느린 날에도 켜지는 중인 빈 화면이나 덜 내린 화면을 찍지 않으려는 것.
    static let readyFileName = "handal-screenshot-ready"

    /// 지출을 이어 둔 일정 (예시 데이터의 지난 여행)
    @MainActor
    static func linkedEvent(in store: AppStore) -> CalendarEvent? {
        let ids = Set(store.data.transactions.compactMap { $0.eventLink?.eventID })
        return store.data.events.first { ids.contains($0.id) }
    }

    /// 여행에 이어 둔 지출을 첫날의 한 건만 남긴다
    @MainActor
    static func keepOneLinkedExpense(in store: AppStore) {
        guard let event = linkedEvent(in: store),
              let occurrence = store.occurrence(eventID: event.id, start: event.start) else { return }
        // 최신순이라 마지막이 첫날 아침에 쓴 것이다
        let first = store.spending(for: occurrence).records.suffix(1).map(\.id)
        store.setLinkedTransactions(Set(first), for: occurrence)
        store.toast = nil
    }

    /// 한 건만 적은 가장 가까운 지난 날
    @MainActor
    static func singleEntryDay(in store: AppStore) -> DayKey? {
        (0...60).lazy.map { store.today.adding(days: -$0) }.first {
            store.entries(on: $0).count == 1 && store.occurrences(on: $0).isEmpty
        }
    }

    /// 탭·시트·스크롤을 장면에 맞춘다. 화면이 그려진 뒤 조금씩 기다렸다가 바꾸고, 다 되면 신호 파일을 남긴다.
    @MainActor
    static func stage(_ scene: Scene, store: AppStore, router: AppRouter) async {
        let readyURL = FileManager.default.temporaryDirectory.appendingPathComponent(readyFileName)
        try? FileManager.default.removeItem(at: readyURL)
        router.tab = scene.tab
        router.showLedgerPage(scene.ledgerPage)
        if store.settings.calendarStyle != scene.calendarStyle {
            store.updateSettings { $0.calendarStyle = scene.calendarStyle }
        }
        if scene == .calendarNames {
            addBusyDay(to: store)
            store.updateSettings { $0.showEventNamesInCalendar = true }
        }
        if scene == .calendarWeek {
            router.calendarScope = .week
        }
        if scene == .calendarMixed {
            addMixedDay(to: store)
        }
        if scene == .calendarOneLinked || scene == .dayOneLinked || scene == .eventDetailSingle {
            keepOneLinkedExpense(in: store)
        }
        if scene == .calendarDay || scene == .calendarOneLinked, let event = linkedEvent(in: store) {
            router.selectedDay = event.firstDay
        }
        if scene == .calendarSingle, let day = singleEntryDay(in: store) {
            if router.month != day.monthKey {
                router.goTo(month: day.monthKey, now: store.now)
            }
            router.selectedDay = day
        }
        if scene == .ledgerPast {
            router.goTo(month: store.currentMonth.previous, now: store.now)
        }
        if scene == .overBudget {
            // 쓴 돈의 80%로 예산을 줄인다
            store.setDefaultBudget(max(10_000, store.ledger(for: store.currentMonth).expenseTotal / 10 * 8))
        }
        if scene == .subscriptions {
            addUpcomingSubscriptions(to: store)
        }
        if scene == .ledger || scene == .ledgerHistory {
            addMeals(to: store)
        }
        // 가게 아이콘까지 다 받은 모습을 찍는다 (처음 한 번만 오래 걸린다)
        await BrandIconStore.shared.load()
        try? await Task.sleep(nanoseconds: 600_000_000)
        if let sheet = scene.sheet(store: store) {
            router.present(sheet)
            // 시트가 다 올라올 때까지
            try? await Task.sleep(nanoseconds: 800_000_000)
            if scene == .leave {
                await typeAndPullDown()
            }
            if page > 0 {
                await scrollMainContent(toPage: page)
            }
        } else if page > 0 {
            try? await Task.sleep(nanoseconds: 900_000_000)
            await scrollMainContent(toPage: page)
        } else if scene == .ledger || scene == .ledgerPast || scene == .saved || scene == .overBudget {
            // 카드가 다 올라오고 오리가 예산 막대 위를 다 걸어올 때까지 (예산을 넘으면 넘어질 때까지)
            try? await Task.sleep(nanoseconds: scene == .overBudget ? 6_400_000_000 : 4_600_000_000)
        } else if scene == .ledgerHistory || scene == .ledgerAnalysis || scene == .calendarDay || scene == .calendarSingle
                    || scene == .calendarOneLinked || scene == .calendarNames || scene == .calendarWeek || scene == .calendarMixed {
            // 방금 더한 줄의 노란빛이 가시고 그래프가 다 차오를 때까지
            try? await Task.sleep(nanoseconds: 2_600_000_000)
        }
        if scene == .saved {
            // `showToast` 로 띄우면 느린 날에는 찍기 전에 사라진다. 찍을 때까지 그대로 둔다
            store.toast = Toast(
                message: "지출을 저장했어요",
                receipt: ToastReceipt(title: "스타벅스", amount: 6_100, kind: .expense)
            )
        }
        try? Data((scene.rawValue + "-" + String(page)).utf8).write(to: readyURL, options: .atomic)
    }

    /// 아직 안 나간 구독(점선 동그라미)도 보이게 내일과 모레 나갈 것을 더한다
    @MainActor
    private static func addUpcomingSubscriptions(to store: AppStore) {
        let category = store.categories(for: .expense).first { $0.name == "구독" }
        let rules = [("스포티파이", 11_990, 1), ("디즈니플러스", 9_900, 2)].map { title, amount, days in
            RecurringRule(
                kind: .expense,
                title: title,
                amount: amount,
                categoryID: category?.id,
                dayOfMonth: store.today.adding(days: days).day,
                startMonth: store.currentMonth
            )
        }
        store.save(newTransactions: [], rules: rules)
        store.toast = nil
    }

    /// 오늘에 일정을 넷 더한다 (이름은 두 개까지, 나머지는 "외 N건"인지 본다)
    @MainActor
    private static func addBusyDay(to store: AppStore) {
        let titles = ["팀 회의", "자동제어 기말 발표", "헬스장", "저녁 약속"]
        for (index, title) in titles.enumerated() {
            let start = CalendarMath.date(on: store.today, hour: 9 + index * 3, minute: 0, calendar: store.calendar)
            store.save(CalendarEvent(title: title, start: start, end: start.addingTimeInterval(3_600), createdAt: store.now))
        }
        store.toast = nil
    }

    /// 오늘에 수입 한 건과 지출 두 건을 더한다 (합계를 따로 적는지 본다)
    @MainActor
    private static func addMixedDay(to store: AppStore) {
        let records: [(String, Won, TransactionKind)] = [("양꼬치", 30_000, .expense), ("양꼬치", 96_000, .expense), ("용돈", 100_000, .income)]
        let transactions = records.map { title, amount, kind in
            TransactionRecord(
                kind: kind,
                amount: amount,
                title: title,
                date: store.now,
                categoryID: store.categories(for: kind).first?.id,
                paymentMethodID: kind == .expense ? store.activeCards.first?.id : nil
            )
        }
        store.save(newTransactions: transactions, rules: [])
        store.toast = nil
    }

    /// 여러 카페와 음식점의 아이콘이 내역에 보이게 오늘 쓴 것을 더한다
    @MainActor
    private static func addMeals(to store: AppStore) {
        let meals = [
            ("컴포즈커피", 1_800, "카페"), ("베스킨라빈스", 4_300, "식비"), ("BBQ 황금올리브", 23_000, "식비"),
            ("던킨 먼치킨", 7_900, "카페"), ("빕스", 45_900, "식비"), ("신전떡볶이", 12_000, "식비"), ("김치찌개", 9_000, "식비"),
        ]
        let categories = store.categories(for: .expense)
        let transactions = meals.map { title, amount, category in
            TransactionRecord(
                kind: .expense,
                amount: amount,
                title: title,
                date: store.now,
                categoryID: categories.first { $0.name == category }?.id,
                paymentMethodID: store.activeCards.first?.id
            )
        }
        store.save(newTransactions: transactions, rules: [])
        store.toast = nil
    }

    /// 떠 있는 입력 창에 글자를 넣고, 손으로 창을 아래로 민 것과 같은 신호를 보낸다.
    @MainActor
    private static func typeAndPullDown() async {
        // 제목 칸에 저절로 커서가 들어갈 때까지 (최대 5초)
        for _ in 0..<20 {
            if let field = firstResponder() as? UIKeyInput {
                field.insertText("친구랑 영화 보기")
                break
            }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        try? await Task.sleep(nanoseconds: 600_000_000)
        let sheet = appWindows().compactMap { $0.rootViewController?.presentedViewController }.first
        if let presentation = sheet?.presentationController {
            presentation.delegate?.presentationControllerDidAttemptToDismiss?(presentation)
        }
        try? await Task.sleep(nanoseconds: 1_000_000_000)
    }

    @MainActor
    private static func firstResponder() -> UIView? {
        func find(in view: UIView) -> UIView? {
            if view.isFirstResponder { return view }
            for child in view.subviews {
                if let found = find(in: child) { return found }
            }
            return nil
        }
        for window in appWindows() {
            if let found = find(in: window) { return found }
        }
        return nil
    }

    @MainActor
    private static func appWindows() -> [UIWindow] {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .filter { !$0.isHidden && $0.alpha > 0 }
    }

    /// 목록은 내려야 아래쪽 줄이 만들어져 전체 길이가 늘어난다. 한 화면씩 내리며 길이를 다시 잰다.
    /// 느린 시뮬레이터에서는 길이가 늦게 늘어나므로, 끝에 닿은 것처럼 보이면 조금씩 기다렸다가 다시 내린다.
    @MainActor
    private static func scrollMainContent(toPage page: Int) async {
        let pause: UInt64 = 250_000_000
        // 스크롤 영역이 아직 안 그려졌으면 최대 약 5초 기다린다
        var waits = 0
        while scrollMainContent(page: 0) == nil {
            waits += 1
            if waits > 20 { return }
            try? await Task.sleep(nanoseconds: pause)
        }
        for step in 1...page {
            var retries = 0
            while scrollMainContent(page: step) == false {
                // 끝에서 멈췄다. 2초 동안 길이가 더 늘지 않으면 진짜 끝이라 더 내리지 않는다
                retries += 1
                if retries > 8 { return }
                try? await Task.sleep(nanoseconds: pause)
            }
            try? await Task.sleep(nanoseconds: 150_000_000)
        }
    }

    /// 긴 제목 확인용: 예시 데이터의 제목 몇 개를 길게 바꾸고, 오늘에 긴 일정·내역을 더한다.
    static func applyLongTitles(to data: inout AppData, now: Date, calendar: Calendar = .app) {
        let today = DayKey(date: now, calendar: calendar)
        let longEventTitles: [String: String] = [
            "치과": "연세바른치과 스케일링이랑 사랑니 발치 상담",
            "제주 여행": "제주도 가족 여행 (렌터카 픽업, 우도 배편 예약 확인)",
            "동기 모임": "대학 동기 모임 겸 민수 취업 축하 파티",
        ]
        for index in data.events.indices {
            if let long = longEventTitles[data.events[index].title] {
                data.events[index].title = long
            }
        }
        data.events.append(CalendarEvent(
            title: "엄마랑 백화점에서 겨울 코트랑 목도리 고르고 저녁 먹기",
            start: CalendarMath.date(on: today, hour: 14, minute: 0, calendar: calendar),
            end: CalendarMath.date(on: today, hour: 16, minute: 0, calendar: calendar),
            color: .orange,
            createdAt: now
        ))

        // 오늘 아직 오지 않은 시각은 쓰지 않는다 (미래 내역 금지)
        let spentAt = max(today.date(calendar: calendar), now.addingTimeInterval(-120))
        data.transactions.append(TransactionRecord(
            kind: .expense,
            amount: 23_500,
            title: "편의점에서 친구 생일 케이크랑 초, 음료수 잔뜩 산 것",
            date: spentAt,
            categoryID: DefaultData.categoryID(named: "식비", kind: .expense, in: data),
            paymentMethodID: PaymentMethod.cashID,
            note: "민수 생일 파티 준비. 영수증은 지갑에 있음",
            createdAt: spentAt,
            updatedAt: spentAt
        ))

        if let ruleIndex = data.recurringRules.firstIndex(where: { $0.title == "넷플릭스" }) {
            let longTitle = "넷플릭스 프리미엄 (가족 넷이 나눠 내는 요금)"
            let ruleID = data.recurringRules[ruleIndex].id
            data.recurringRules[ruleIndex].title = longTitle
            for index in data.transactions.indices where data.transactions[index].recurringRuleID == ruleID {
                data.transactions[index].title = longTitle
            }
        }
        if let methodIndex = data.paymentMethods.firstIndex(where: { $0.name == "국민카드" }) {
            data.paymentMethods[methodIndex].name = "KB국민 톡톡 신용카드 (생활비·교통 전용)"
        }
    }

    /// 화면에서 가장 큰 세로 스크롤 영역을 page 번째 화면까지 내린다 (앞 화면과 조금 겹치게).
    /// 끝을 넘으면 맨 아래에서 멈춘다. 캡처 쪽은 앞 장과 똑같은 사진이 나오면 버린다.
    /// 스크롤할 영역이 없으면 nil, 원하는 곳까지 내렸으면 true, 끝에 걸려 덜 내렸으면 false.
    @MainActor
    @discardableResult
    private static func scrollMainContent(page: Int) -> Bool? {
        var best: UIScrollView? = nil
        var bestArea: CGFloat = 0

        // 미리 그려 둔 캘린더의 옆 달과 가계부의 옆 화면(화면 밖)의 스크롤 영역은 건너뛴다
        func isOnScreen(_ view: UIView) -> Bool {
            guard let window = view.window else { return false }
            let frame = view.convert(view.bounds, to: window)
            return window.bounds.contains(CGPoint(x: frame.midX, y: window.bounds.midY))
        }

        func visit(_ view: UIView) {
            // 위아래 막대(내비게이션·탭 바)에 가린 만큼도 스크롤할 수 있으니 여백까지 더해서 본다
            if let scroll = view as? UIScrollView,
               !(scroll is UITextView),
               !scroll.isHidden, scroll.alpha > 0,
               scroll.contentSize.height + scroll.adjustedContentInset.top + scroll.adjustedContentInset.bottom
                > scroll.bounds.height + 1,
               scroll.contentSize.width <= scroll.bounds.width + 1,
               isOnScreen(scroll) {
                let area = scroll.bounds.width * scroll.bounds.height
                if area > bestArea {
                    best = scroll
                    bestArea = area
                }
            }
            for child in view.subviews {
                visit(child)
            }
        }

        for window in appWindows() {
            // 창(시트)이 떠 있으면 그 창 안의 목록을 내린다
            var top = window.rootViewController
            while let next = top?.presentedViewController {
                top = next
            }
            if let top, top !== window.rootViewController {
                visit(top.view)
            } else {
                visit(window)
            }
        }

        guard let scroll = best else { return nil }
        let inset = scroll.adjustedContentInset
        let visibleHeight = scroll.bounds.height - inset.top - inset.bottom
        let step = max(visibleHeight - 80, visibleHeight * 0.8)
        let top = -inset.top
        let bottom = max(top, scroll.contentSize.height - scroll.bounds.height + inset.bottom)
        let wanted = top + step * CGFloat(page)
        let target = min(wanted, bottom)
        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: target), animated: false)
        scroll.layoutIfNeeded()
        return wanted <= bottom + 0.5
    }
}
#endif

extension View {
    /// 화면 캡처 모드일 때 탭·시트·스크롤을 맞춘다. Release 빌드와 평소 실행에서는 아무것도 하지 않는다.
    @ViewBuilder
    func handalScreenshotStage(store: AppStore, router: AppRouter) -> some View {
        #if DEBUG
        if let scene = ScreenshotMode.scene {
            self.task {
                await ScreenshotMode.stage(scene, store: store, router: router)
            }
        } else {
            self
        }
        #else
        self
        #endif
    }
}
