import Foundation
import Observation

/// 화면 이동 상태: 선택한 탭, 캘린더·가계부가 함께 보는 달, 선택한 날, 띄울 시트.
@MainActor
@Observable
final class AppRouter {
    /// 선택한 탭
    var tab: AppTab = .calendar
    /// 캘린더와 가계부가 함께 보여주는 달
    var month: MonthKey
    /// 캘린더에서 선택한 날
    var selectedDay: DayKey
    /// 캘린더를 한 달로 볼지 한 주로 볼지 (머리글의 월·주)
    var calendarScope: CalendarScope = .month
    /// 가계부에서 보고 있는 화면 (요약·내역·분석). 바꿀 때는 `showLedgerPage`
    private(set) var ledgerPage: LedgerPage = .summary
    /// RootView 가 띄우는 시트
    var sheet: AppSheet? = nil
    /// 빠른 입력 창이 이어받을, 단축어로 적다 만 글 (창이 받으면 비운다)
    var quickEntryDrafts: [QuickAddLeftover] = []
    /// 탭 화면들이 스스로 띄운 시트(달 고르기, 예산 입력, 관리 화면 시트 등)를 닫으라는 신호.
    /// 값이 바뀔 때마다 `shellClosesLocalSheets` 를 붙인 화면이 자기 시트를 닫는다.
    private(set) var localSheetCloseRequests = 0
    /// 열려 있는 탭을 또 눌러 그 탭의 첫 화면으로 돌아가라는 신호. 값이 바뀌면 지금 탭의 화면이 안쪽 화면을 닫는다.
    private(set) var firstScreenRequests = 0

    /// 저장하지 않은 변경이 있는 편집 화면들 (딥링크가 덮어 입력을 잃지 않게)
    @ObservationIgnored private var dirtyEditors: Set<UUID> = []
    /// 받은 딥링크 차례 번호. 시트가 닫히기를 기다리는 동안 새 링크가 오면 이전 링크는 버린다.
    @ObservationIgnored private(set) var deepLinkSerial = 0

    private let calendar: Calendar

    init(now: Date = Date(), calendar: Calendar = .app) {
        self.calendar = calendar
        self.month = MonthKey(date: now, calendar: calendar)
        self.selectedDay = DayKey(date: now, calendar: calendar)
    }

    // MARK: - Sheets

    /// 시트를 띄운다 (이미 떠 있으면 바뀐다).
    func present(_ sheet: AppSheet) {
        self.sheet = sheet
    }

    func dismissSheet() {
        sheet = nil
    }

    /// 탭 화면들이 띄운 시트를 닫게 한다 (딥링크로 다른 화면을 열기 전에).
    func closeLocalSheets() {
        localSheetCloseRequests &+= 1
    }

    /// 지금 탭에서 들어가 있던 안쪽 화면을 모두 닫게 한다.
    func returnToFirstScreen() {
        firstScreenRequests &+= 1
    }

    /// 빠른 입력 창이 떠 있는지
    var isShowingQuickEntry: Bool {
        if case .quickEntry = sheet { return true }
        return false
    }

    /// 작성 중인 편집 화면이 하나라도 있는지
    var hasUnsavedEditor: Bool {
        !dirtyEditors.isEmpty
    }

    /// 편집 화면이 작성 중인지 알린다 (닫히면 false 로 알린다).
    func setEditor(_ id: UUID, isDirty: Bool) {
        if isDirty {
            dirtyEditors.insert(id)
        } else {
            dirtyEditors.remove(id)
        }
    }

    /// 딥링크를 받았다고 알리고 그 차례 번호를 돌려준다.
    func beginDeepLink() -> Int {
        deepLinkSerial &+= 1
        return deepLinkSerial
    }

    /// + 버튼(빠른 입력/지출/수입/일정) 처리. 날짜 규칙:
    /// - 캘린더 탭: 선택한 날 (선택한 날이 보고 있는 달이 아니면 이번 달은 오늘, 다른 달은 1일)
    /// - 가계부 탭: 보고 있는 달이 이번 달이면 오늘, 아니면 그 달 1일
    /// - 그 밖: 오늘
    /// 오늘이면 지금 시각, 다른 날이면 그 날의 지금과 같은 시·분을 쓴다.
    func quickAdd(_ kind: QuickAddKind, now: Date = Date()) {
        let day = quickAddDay(now: now)
        let today = DayKey(date: now, calendar: calendar)
        let date = day == today ? now : CalendarMath.combine(day: day, timeOf: now, calendar: calendar)
        sheet = AppRouter.createSheet(for: kind, date: date)
    }

    /// quickAdd 가 쓸 날짜
    func quickAddDay(now: Date = Date()) -> DayKey {
        let today = DayKey(date: now, calendar: calendar)
        let currentMonth = today.monthKey
        switch tab {
        case .calendar:
            if month.contains(selectedDay) { return selectedDay }
            return month == currentMonth ? today : month.day(1, calendar: calendar)
        case .ledger:
            return month == currentMonth ? today : month.day(1, calendar: calendar)
        case .manage:
            return today
        }
    }

    /// 종류별 새로 만들기 시트
    static func createSheet(for kind: QuickAddKind, date: Date) -> AppSheet {
        switch kind {
        case .quick: return .quickEntry(date: date)
        case .expense: return .transaction(.create(kind: .expense, date: date))
        case .income: return .transaction(.create(kind: .income, date: date))
        case .event: return .event(.create(date: date))
        }
    }

    /// 가계부 한 줄을 눌렀을 때 열 편집 시트.
    /// 아직 기록되지 않은 반복 항목은 반복 설정, 그 밖(할부 포함)은 원래 내역 편집.
    static func editorSheet(for entry: LedgerEntry) -> AppSheet? {
        if let transactionID = entry.transactionID {
            return .transaction(.edit(id: transactionID))
        }
        if let ruleID = entry.recurringRuleID {
            return .recurring(.edit(id: ruleID))
        }
        return nil
    }

    /// 일정 회차를 눌렀을 때 열 편집 시트 (반복 일정이면 회차 시작 시각을 함께 넘긴다)
    static func editorSheet(for occurrence: EventOccurrence) -> AppSheet {
        .event(.edit(id: occurrence.eventID, occurrenceStart: occurrence.isRepeating ? occurrence.start : nil))
    }

    /// 가계부 한 줄의 편집 시트를 띄운다.
    func present(entry: LedgerEntry) {
        if let target = AppRouter.editorSheet(for: entry) {
            sheet = target
        }
    }

    /// 일정 회차를 눌렀을 때 먼저 여는 창: 언제·어디서인지와 거기에 쓴 돈. 고치기는 그 창의 "수정"으로 간다.
    static func detailSheet(for occurrence: EventOccurrence) -> AppSheet {
        .eventDetail(id: occurrence.eventID, start: occurrence.start)
    }

    /// 일정 회차의 창을 띄운다.
    func present(occurrence: EventOccurrence) {
        sheet = AppRouter.detailSheet(for: occurrence)
    }

    // MARK: - Navigation

    /// 가계부의 요약·내역·분석을 바꾼다. 달은 그대로다.
    /// 옆으로 밀려 가는 움직임은 `LedgerPagePager` 와 `LedgerTabs` 가 스스로 하니 `withAnimation` 으로 감싸지 않는다.
    func showLedgerPage(_ page: LedgerPage) {
        guard page != ledgerPage else { return }
        ledgerPage = page
    }

    /// 그 날을 선택하고 날짜 시트를 띄운다 (관리 탭이면 캘린더 탭으로).
    func showDay(_ day: DayKey) {
        if tab == .manage {
            tab = .calendar
        }
        month = day.monthKey
        selectedDay = day
        sheet = .day(day)
    }

    /// 캘린더에서 그 날을 고른다. 한 주로 볼 때는 다른 달의 날도 누를 수 있어서 달도 함께 맞춘다.
    func show(day: DayKey) {
        if !month.contains(day) {
            month = day.monthKey
        }
        selectedDay = day
    }

    /// 이번 달·오늘로
    func goToToday(now: Date = Date()) {
        let today = DayKey(date: now, calendar: calendar)
        month = today.monthKey
        selectedDay = today
    }

    /// 다른 달로 (선택한 날이 그 달이 아니면 이번 달은 오늘, 다른 달은 1일로 맞춘다)
    func goTo(month target: MonthKey, now: Date = Date()) {
        month = target
        guard !target.contains(selectedDay) else { return }
        let today = DayKey(date: now, calendar: calendar)
        selectedDay = target == today.monthKey ? today : target.day(1, calendar: calendar)
    }

    /// 지금 보고 있는 달이 이번 달인지
    func isShowingCurrentMonth(now: Date = Date()) -> Bool {
        month == MonthKey(date: now, calendar: calendar)
    }

    // MARK: - Deep links

    /// 딥링크 처리. 처리했으면 true.
    /// handal://add/expense|income|event|quick, handal://day/yyyy-MM-dd, handal://calendar,
    /// handal://ledger, handal://ledger/yyyy-MM, handal://search
    @discardableResult
    func handle(url: URL, now: Date = Date()) -> Bool {
        guard let link = HandalDeepLink(url: url) else { return false }
        handle(link, now: now)
        return true
    }

    func handle(_ link: HandalDeepLink, now: Date = Date()) {
        switch link {
        case .addExpense:
            sheet = AppRouter.createSheet(for: .expense, date: now)
        case .addIncome:
            sheet = AppRouter.createSheet(for: .income, date: now)
        case .addEvent:
            sheet = AppRouter.createSheet(for: .event, date: now)
        case .quickEntry:
            // 오늘 쓰려고 열어 둔 창이 있으면 그대로 쓴다 (닫혔다가 다시 열리지 않게)
            if case .quickEntry(let date) = sheet,
               DayKey(date: date, calendar: calendar) == DayKey(date: now, calendar: calendar) { return }
            sheet = AppRouter.createSheet(for: .quick, date: now)
        case .day(let day):
            tab = .calendar
            month = day.monthKey
            selectedDay = day
            sheet = .day(day)
        case .calendar:
            tab = .calendar
            sheet = nil
            // 달력 위젯은 이번 달을 보여 주므로 앱도 이번 달로 맞춘다 (handal://ledger 와 같다)
            goTo(month: MonthKey(date: now, calendar: calendar), now: now)
        case .ledger(let target):
            tab = .ledger
            sheet = nil
            showLedgerPage(.summary)
            if let target {
                goTo(month: target, now: now)
            } else {
                goTo(month: MonthKey(date: now, calendar: calendar), now: now)
            }
        case .search:
            sheet = .search
        }
    }
}
