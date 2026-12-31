import Foundation
import Observation

/// 앱의 단일 데이터 저장소.
///
/// - 읽기: `data`, 조회 함수(`paymentMethod(_:)`, `category(_:)` …), 계산 결과(`ledger(for:)`, `budgetStatus(for:)` …).
///   계산 결과는 데이터 버전·오늘 날짜별로 캐시된다 (캐시는 관찰 대상이 아님. 대신 `version`, `now` 를 읽어
///   화면이 데이터 변경에 반응한다).
/// - 쓰기: 아래 변경 함수만 사용한다. 변경할 때마다 버전 증가 → 캐시 무효화 → 디스크 저장 →
///   위젯 새로고침(디바운스) → 알림 재예약(디바운스).
@MainActor
@Observable
final class AppStore {
    // MARK: - Observed state

    /// 모든 데이터 (읽기 전용. 변경은 함수로)
    private(set) var data: AppData
    /// 기준 시각 (`refreshNow()` 에서 갱신)
    private(set) var now: Date
    /// 데이터가 바뀔 때마다 1씩 증가
    private(set) var version: Int = 0
    /// 캘린더를 보는 방식(모양, 일정명 표시)만 바뀐 횟수. 화면에서는 `calendarStyle`, `showsEventNamesInCalendar` 로 읽는다
    private var calendarStyleRevision: Int = 0
    /// 화면 아래 토스트 (RootView 가 보여준다)
    var toast: Toast? = nil
    /// 잠금 화면을 보여줄지
    var isLocked: Bool
    /// 방금 새로 적은 내역들. 목록에서 그 줄이 잠깐 노랗게 빛난다 (`LedgerJustAddedGlow`)
    private(set) var justAdded: Set<UUID> = []

    // MARK: - Dependencies

    /// 미리보기용 저장소 (디스크에 쓰지 않는다)
    let isPreview: Bool
    let calendar: Calendar
    private let fileStore: DataFileStore
    private let sideEffectsEnabled: Bool
    /// 적은 뒤로 위젯이 아직 보이지 않았는지
    @ObservationIgnored private var widgetsAreStale = false
    /// 되돌리기나 백업 불러오기로 바꾸는 중인지. 새로 적은 지출이 아니라서 오리에게 영수증을 주지 않는다
    @ObservationIgnored private var isPuttingBack = false

    /// 지금 파일에 저장할 수 있는지. 재시동 뒤 잠금을 풀기 전처럼 파일을 읽지 못했으면 false
    var canSaveToDisk: Bool { !isPreview && !writesSuspended }

    /// 위젯과 데이터를 함께 쓰는지 (App Group 폴더에 저장하는지). false 면 위젯에 내용이 보이지 않는다.
    var sharesDataWithWidgets: Bool { fileStore.usesAppGroup }

    // MARK: - Caches (관찰하지 않음)

    @ObservationIgnored private var cacheVersion: Int = -1
    @ObservationIgnored private var cacheDay: DayKey? = nil
    @ObservationIgnored private var ledgerCache: [MonthKey: MonthLedger] = [:]
    @ObservationIgnored private var budgetCache: [MonthKey: BudgetStatus] = [:]
    @ObservationIgnored private var insightsCache: [MonthKey: MonthInsights] = [:]
    @ObservationIgnored private var occurrenceCache: [MonthKey: [DayKey: [EventOccurrence]]] = [:]
    @ObservationIgnored private var recurringCache: [MonthKey: [RecurringMonthItem]] = [:]
    @ObservationIgnored private var installmentCache: [MonthKey: [InstallmentSummary]] = [:]
    /// 일정에 연결한 지출 (일정 id 별). 처음 물어볼 때 한 번에 만든다
    @ObservationIgnored private var linkedRecordsCache: [UUID: [TransactionRecord]]? = nil

    // MARK: - Tasks & flags

    @ObservationIgnored private var toastTask: Task<Void, Never>? = nil
    @ObservationIgnored private var notificationTask: Task<Void, Never>? = nil
    @ObservationIgnored private var justAddedTask: Task<Void, Never>? = nil
    /// 예산 경고 토스트가 다른 일반 토스트에 바로 덮이지 않게
    @ObservationIgnored private var priorityToastUntil: Date? = nil
    @ObservationIgnored private var isAuthenticating: Bool = false
    /// 파일을 읽지 못했을 때는 원래 파일을 덮어쓰지 않는다
    @ObservationIgnored private var writesSuspended: Bool = false
    /// 마지막으로 파일에 적을 때 난 오류 (잘 적었으면 nil). 화면 없이 저장할 때 확인한다
    @ObservationIgnored private var lastSaveError: Error? = nil
    /// 단축어로 적은 뒤 앱을 열면 다시 보여 줄 되돌리기
    @ObservationIgnored private var shortcutToast: (toast: Toast, savedAt: Date)? = nil
    /// 떠 있는 "이어 적기" 토스트
    @ObservationIgnored private var leftoverToastID: UUID? = nil

    // MARK: - Init

    /// 디스크에서 불러오고, 필수 데이터를 채우고, 날짜가 지난 반복 내역을 기록하고, 바뀌었으면 저장한다.
    /// - Parameters:
    ///   - fileStore: 저장소 (테스트에서는 임시 폴더)
    ///   - now: 기준 시각 (테스트용)
    ///   - sideEffectsEnabled: false 면 위젯 새로고침·알림 예약을 하지 않는다 (테스트용)
    init(fileStore: DataFileStore = .shared, now: Date = Date(), sideEffectsEnabled: Bool = true) {
        let loaded = fileStore.loadWithStatus()
        self.fileStore = fileStore
        self.isPreview = false
        self.sideEffectsEnabled = sideEffectsEnabled
        self.calendar = .app
        self.data = loaded.data
        self.now = now
        self.isLocked = loaded.data.settings.appLockEnabled
        finishLaunch(status: loaded.status)
    }

    /// 미리보기 전용: 디스크에 쓰지 않고, 위젯·알림도 건드리지 않는다.
    private init(previewData: AppData, now: Date) {
        let previewFolder = FileManager.default.temporaryDirectory.appendingPathComponent("HandalPreview", isDirectory: true)
        self.fileStore = DataFileStore(directory: previewFolder, isReadOnly: true)
        self.isPreview = true
        self.sideEffectsEnabled = false
        self.calendar = .app
        self.data = previewData
        self.now = now
        self.isLocked = false
        var copy = previewData
        if materializeRecurring(into: &copy) {
            self.data = copy
        }
    }

    /// SwiftUI 미리보기용 (예시 데이터, 디스크에 쓰지 않음)
    static let preview: AppStore = {
        let now = Date()
        return AppStore(previewData: SampleData.make(now: now), now: now)
    }()

    #if DEBUG
    /// 화면 캡처용 (`ScreenshotMode`). 미리보기처럼 예시 데이터를 쓰고 디스크·위젯·알림을 건드리지 않는다.
    /// - Parameters:
    ///   - showsOnboarding: true 면 첫 실행 안내를 띄운다
    ///   - longTitles: true 면 제목 몇 개를 길게 바꾼다 (잘리지 않는지 확인용)
    static func screenshot(now: Date = Date(), showsOnboarding: Bool, longTitles: Bool = false) -> AppStore {
        var data = SampleData.make(now: now)
        if longTitles {
            ScreenshotMode.applyLongTitles(to: &data, now: now)
        }
        data.settings.hasCompletedOnboarding = !showsOnboarding
        data.settings.appLockEnabled = false
        // 시뮬레이터의 밝은·어두운 모드를 그대로 찍는다. 긴 제목 사진만 앱 설정을 "밝게"로 두고 어두운 모드에서
        // 찍어서, 앱에서 고른 화면 모드가 아이폰 설정보다 먼저인지도 함께 확인한다.
        data.settings.appearance = longTitles ? .light : .system
        return AppStore(previewData: data, now: now)
    }
    #endif

    private func finishLaunch(status: DataFileStore.LoadStatus) {
        var shouldPersist = false
        var launchMessage: String? = nil
        switch status {
        case .loaded:
            break
        case .missing:
            // 위젯이 같은 기본 데이터(카테고리 ID)를 보도록 바로 저장
            shouldPersist = true
        case .recoveredFromCorruption:
            shouldPersist = true
            launchMessage = AppStore.corruptionMessage
            // 단축어 때문에 화면 없이 켜졌으면 이 안내를 볼 수 없다. 화면이 보일 때 다시 알린다
            if sideEffectsEnabled { UserDefaults.standard.set(true, forKey: AppStore.corruptionNoticeKey) }
            // 이미 쓰던 앱이다. 첫 실행 안내(전체 화면)가 뜨면 이 안내 토스트가 그 뒤에 가려진다.
            data.settings.hasCompletedOnboarding = true
        case .unreadable:
            writesSuspended = true
            launchMessage = "데이터를 불러오지 못했어요. 앱을 다시 열어 주세요"
            // 파일은 있는데 지금 읽지 못한 것(기기 잠금 직후 등)이라 첫 실행 안내를 띄우지 않는다.
            // (저장은 멈춰 있고, 다시 활성화될 때 `reloadAfterUnreadableLaunch` 가 원래 데이터로 바꾼다)
            data.settings.hasCompletedOnboarding = true
        }

        var copy = data
        if materializeRecurring(into: &copy) {
            data = copy
            version &+= 1
            shouldPersist = true
        }
        // 제대로 읽은 파일만 고친다 (못 읽었을 때는 data 가 임시로 만든 빈 데이터다)
        var recoloredEvents: Set<UUID> = []
        if case .loaded = status, !data.settings.hasSpreadEventColors {
            recoloredEvents = EventColorRotation.spreadBlue(in: &data.events)
            data.settings.hasSpreadEventColors = true
            version &+= 1
            shouldPersist = true
        }
        // 카드의 기본이 단색으로 바뀌었다. 예전에 저절로 붙은 무늬를 한 번 걷어 낸다
        var formerArts: [UUID: CardArt] = [:]
        if case .loaded = status, !data.settings.hasPlainCards {
            formerArts = CardArt.makePlain(in: &data.paymentMethods)
            data.settings.hasPlainCards = true
            version &+= 1
            shouldPersist = true
        }
        if shouldPersist {
            persist()
        }
        if let launchMessage {
            showToast(launchMessage, systemImage: "exclamationmark.triangle.fill")
        } else if !recoloredEvents.isEmpty {
            showToast("파란 일정에 색을 나눠 드렸어요", systemImage: "paintpalette.fill", undo: { [weak self, recoloredEvents] in
                self?.restoreBlue(recoloredEvents)
            })
        } else if !formerArts.isEmpty {
            showToast("카드 무늬를 빼고 단색으로 바꿨어요", systemImage: "creditcard.fill", undo: { [weak self, formerArts] in
                self?.restoreArts(formerArts)
            })
        }
        if sideEffectsEnabled {
            // 지난번에 앱이 갑자기 꺼져서 못 내보낸 영수증은 버린다. 두면 며칠 뒤에 옛 모습으로 돌아가 먹는다
            let meals = DuckMealStore(directory: fileStore.directoryURL)
            if let left = meals.load(), left.served == nil { meals.save(nil) }
            WidgetRefresher.shared.reload()
            scheduleNotificationRefresh()
        }
    }

    private static let corruptionMessage = "데이터 파일이 손상되어 새로 시작했어요"
    private static let corruptionNoticeKey = "HandalCorruptionNotice"

    /// 데이터 파일이 손상되어 새로 시작했는데 아직 화면에서 알리지 못했는지
    var hasUnseenCorruptionNotice: Bool { UserDefaults.standard.bool(forKey: AppStore.corruptionNoticeKey) }

    /// 화면이 보이기 시작할 때 부른다. 화면 없이 있던 일(단축어로 적은 것, 적다 만 것, 손상된 파일)을 알린다.
    func showWhatHappenedOffScreen() {
        guard !isLocked else { return }
        if hasUnseenCorruptionNotice {
            UserDefaults.standard.removeObject(forKey: AppStore.corruptionNoticeKey)
            showToast(AppStore.corruptionMessage, systemImage: "exclamationmark.triangle.fill")
            return
        }
        let leftovers = sideEffectsEnabled ? QuickAddLeftover.takeToShow(asking: QuickAddDesk.shared.asking) : []
        if !leftovers.isEmpty {
            QuickAddDesk.shared.asking = nil
            let resume: () -> Void = { QuickAddDesk.shared.resume?(leftovers) }
            let notice = QuickAddLeftover.notice(for: leftovers)
            presentToast(Toast(message: notice, systemImage: "square.and.pencil", undo: resume, undoTitle: "이어 적기"), seconds: 8)
            leftoverToastID = toast?.id
            return
        }
        // 얼굴 인식 창이 닫히면서 한 번 더 불린다. 이어 적기가 떠 있으면 덮지 않는다
        if let id = leftoverToastID, toast?.id == id { return }
        guard let pending = shortcutToast else { return }
        shortcutToast = nil
        // 오래 지난 것을 다시 띄우면 무엇을 되돌리는지 알기 어렵다
        guard Date().timeIntervalSince(pending.savedAt) < 180 else { return }
        presentToast(pending.toast, seconds: 4.5)
    }

    // MARK: - Basic lookups

    /// 오늘 (now 기준)
    var today: DayKey { DayKey(date: now, calendar: calendar) }
    /// 이번 달
    var currentMonth: MonthKey { today.monthKey }
    var settings: AppSettings { data.settings }

    /// 캘린더 보기 방식. 화면을 그릴 때는 `settings.calendarStyle` 대신 이것을 읽는다.
    /// 보기 방식만 바꾸면 이 값을 읽은 화면에만 알린다 (`updateSettings`)
    var calendarStyle: CalendarStyle {
        _ = calendarStyleRevision
        return data.settings.calendarStyle
    }

    /// 캘린더의 "일정명 표시". 화면을 그릴 때는 `settings` 대신 이것을 읽는다 (`calendarStyle` 과 같은 까닭)
    var showsEventNamesInCalendar: Bool {
        _ = calendarStyleRevision
        return data.settings.showEventNamesInCalendar
    }

    /// 보관하지 않은 결제수단 (현금 먼저, 그다음 정렬 순서)
    var activePaymentMethods: [PaymentMethod] {
        AppStore.sortedMethods(data.paymentMethods.filter { !$0.isArchived })
    }

    /// 모든 결제수단 (현금 먼저, 그다음 정렬 순서, 보관함 포함)
    var allPaymentMethods: [PaymentMethod] {
        AppStore.sortedMethods(data.paymentMethods)
    }

    /// 보관함의 결제수단
    var archivedPaymentMethods: [PaymentMethod] {
        AppStore.sortedMethods(data.paymentMethods.filter { $0.isArchived })
    }

    /// 보관하지 않은 카드 (현금 제외). `movePaymentMethods(fromOffsets:toOffset:)` 의 기준 목록.
    var activeCards: [PaymentMethod] {
        AppStore.sortedMethods(data.paymentMethods.filter { !$0.isArchived && !$0.isCash })
    }

    /// 종류별 결제수단 (정렬 순서)
    func paymentMethods(kind: PaymentKind, includeArchived: Bool = false) -> [PaymentMethod] {
        AppStore.sortedMethods(data.paymentMethods.filter { $0.kind == kind && (includeArchived || !$0.isArchived) })
    }

    func paymentMethod(_ id: UUID?) -> PaymentMethod? {
        guard let id else { return nil }
        return data.paymentMethods.first { $0.id == id }
    }

    /// 종류별 카테고리 (정렬 순서). includeArchived 면 보관한 것도 뒤에 붙는다.
    func categories(for kind: TransactionKind, includeArchived: Bool = false) -> [LedgerCategory] {
        let list = data.categories.filter { $0.kind == kind && (includeArchived || !$0.isArchived) }
        return list.sorted { lhs, rhs in
            if lhs.isArchived != rhs.isArchived { return !lhs.isArchived }
            if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
            return lhs.name < rhs.name
        }
    }

    func category(_ id: UUID?) -> LedgerCategory? {
        guard let id else { return nil }
        return data.categories.first { $0.id == id }
    }

    func transaction(_ id: UUID) -> TransactionRecord? {
        data.transactions.first { $0.id == id }
    }

    func event(_ id: UUID) -> CalendarEvent? {
        data.events.first { $0.id == id }
    }

    func rule(_ id: UUID?) -> RecurringRule? {
        guard let id else { return nil }
        return data.recurringRules.first { $0.id == id }
    }

    /// 종류별 반복 규칙 (사용 중 먼저, 날짜 순)
    func rules(kind: TransactionKind) -> [RecurringRule] {
        data.recurringRules
            .filter { $0.kind == kind }
            .sorted { lhs, rhs in
                if lhs.isActive != rhs.isActive { return lhs.isActive }
                if lhs.dayOfMonth != rhs.dayOfMonth { return lhs.dayOfMonth < rhs.dayOfMonth }
                return lhs.title < rhs.title
            }
    }

    /// 그 달에 반영되는 고정 지출·수입 금액 합계 (설정 화면 "매달 고정 지출")
    func monthlyRecurringTotal(kind: TransactionKind, in month: MonthKey? = nil) -> Won {
        RecurringEngine.monthlyAmount(of: data.recurringRules, kind: kind, in: month ?? currentMonth)
    }

    /// 다음 예정일 (오늘 포함)
    func nextDueDay(for ruleID: UUID) -> DayKey? {
        guard let rule = rule(ruleID) else { return nil }
        return RecurringEngine.nextDueDay(for: rule, today: now, calendar: calendar)
    }

    /// 기록이 하나라도 있는지 (빈 화면 안내용)
    var hasAnyRecords: Bool {
        !data.transactions.isEmpty || !data.events.isEmpty || !data.recurringRules.isEmpty
    }

    // MARK: - Calendar helpers

    /// 설정(한 주 시작 요일)을 반영한 달력 격자
    func weeks(of month: MonthKey) -> [[DayKey?]] {
        CalendarMath.weeks(of: month, weekStartsOnMonday: data.settings.weekStartsOnMonday, calendar: calendar)
    }

    /// 설정을 반영한 요일 순서 (1 = 일요일 … 7 = 토요일)
    var weekdayOrder: [Int] {
        CalendarMath.weekdayOrder(weekStartsOnMonday: data.settings.weekStartsOnMonday)
    }

    // MARK: - Derived (cached)

    /// 한 달 가계부 (항목 최신순, 합계, 날짜별·카테고리별·결제수단별, 누적 차트)
    func ledger(for month: MonthKey) -> MonthLedger {
        validateCaches()
        if let cached = ledgerCache[month] { return cached }
        let result = LedgerCalculator.ledger(for: month, data: data, today: now, calendar: calendar)
        ledgerCache[month] = result
        return result
    }

    /// 한 달 예산 상태
    func budgetStatus(for month: MonthKey) -> BudgetStatus {
        validateCaches()
        if let cached = budgetCache[month] { return cached }
        let result = BudgetCalculator.status(settings: data.settings, ledger: ledger(for: month), calendar: calendar)
        budgetCache[month] = result
        return result
    }

    /// 카테고리별로 지난달 같은 기간과 견준 것 (분석 화면). 이번 달에 쓴 카테고리부터 큰 순
    func categoryComparisons(for month: MonthKey) -> [CategoryComparison] {
        CategoryComparisonCalculator.rows(current: ledger(for: month), previous: ledger(for: month.previous))
    }

    /// 한 달 인사이트 (지난달 비교 포함)
    func insights(for month: MonthKey) -> MonthInsights {
        validateCaches()
        if let cached = insightsCache[month] { return cached }
        let result = InsightsCalculator.insights(current: ledger(for: month), previous: ledger(for: month.previous), calendar: calendar)
        insightsCache[month] = result
        return result
    }

    /// month 를 마지막으로 하는 최근 count 개월 합계 (오래된 달 먼저)
    func monthlyTrend(endingAt month: MonthKey, count: Int = 6) -> [MonthTotals] {
        guard count > 0 else { return [] }
        let start = month.adding(months: -(count - 1))
        return MonthKey.range(from: start, through: month).map { key in
            InsightsCalculator.totals(of: ledger(for: key))
        }
    }

    /// 그 달의 날짜별 일정 회차 (여러 날 일정은 걸친 모든 날에, 날짜 안 정렬 완료)
    func occurrencesByDay(in month: MonthKey) -> [DayKey: [EventOccurrence]] {
        validateCaches()
        if let cached = occurrenceCache[month] { return cached }
        let result = EventExpander.occurrencesByDay(events: data.events, in: month, calendar: calendar)
        occurrenceCache[month] = result
        return result
    }

    /// 그 날의 일정 회차 (정렬 완료)
    func occurrences(on day: DayKey) -> [EventOccurrence] {
        occurrencesByDay(in: day.monthKey)[day] ?? []
    }

    /// 그 날의 가계부 항목 (최신순, 예정 포함)
    func entries(on day: DayKey) -> [LedgerEntry] {
        ledger(for: day.monthKey).dayEntries(day)
    }

    /// 특정 카테고리의 그 달 항목 (상세 화면)
    func entries(categoryID: UUID?, kind: TransactionKind, month: MonthKey) -> [LedgerEntry] {
        ledger(for: month).categoryEntries(categoryID, kind: kind)
    }

    /// 특정 결제수단의 그 달 지출 항목 (상세 화면)
    func entries(paymentMethodID: UUID?, month: MonthKey) -> [LedgerEntry] {
        ledger(for: month).paymentMethodEntries(paymentMethodID)
    }

    /// 그 날의 공휴일 (설정에서 끄면 빈 배열)
    func holidays(on day: DayKey) -> [Holiday] {
        guard data.settings.showHolidays else { return [] }
        return KoreanHolidays.holidays(on: day)
    }

    /// 그 달의 날짜별 공휴일 (설정에서 끄면 빈 딕셔너리)
    func holidaysByDay(in month: MonthKey) -> [DayKey: [Holiday]] {
        guard data.settings.showHolidays else { return [:] }
        return KoreanHolidays.holidaysByDay(in: month)
    }

    /// 그 달에 회차가 있는 할부들 (낸 금액·남은 금액·끝나는 달)
    func installmentSummaries(in month: MonthKey) -> [InstallmentSummary] {
        validateCaches()
        if let cached = installmentCache[month] { return cached }
        let result = InstallmentCalculator.summaries(transactions: data.transactions, in: month, calendar: calendar)
        installmentCache[month] = result
        return result
    }

    /// 할부 구매 한 건의 그 달 요약
    func installmentSummary(for transactionID: UUID, in month: MonthKey) -> InstallmentSummary? {
        guard let record = transaction(transactionID) else { return nil }
        return InstallmentCalculator.summary(for: record, in: month, calendar: calendar)
    }

    /// 할부 전체 일정 (편집 화면 미리보기에도 쓸 수 있다)
    func installmentSchedule(for record: TransactionRecord) -> [InstallmentPortion] {
        InstallmentCalculator.schedule(for: record, calendar: calendar)
    }

    /// 그 달의 반복 내역 상태 (기록됨 / 예정 / 건너뜀 / 일시 중지)
    func recurringEntries(in month: MonthKey) -> [RecurringMonthItem] {
        validateCaches()
        if let cached = recurringCache[month] { return cached }
        let result = RecurringEngine.monthItems(
            rules: data.recurringRules,
            transactions: data.transactions,
            month: month,
            today: now,
            calendar: calendar
        )
        recurringCache[month] = result
        return result
    }

    /// 카드 실적 (그 달 일반 지출 + 그 달 할부 구매 전체 금액)
    func cardPerformance(for method: PaymentMethod, in month: MonthKey) -> CardPerformance {
        CardPerformanceCalculator.performance(
            for: method,
            ledger: ledger(for: month),
            transactions: data.transactions,
            calendar: calendar
        )
    }

    func cardPerformance(for methodID: UUID, in month: MonthKey) -> CardPerformance? {
        guard let method = paymentMethod(methodID) else { return nil }
        return cardPerformance(for: method, in: month)
    }

    /// 편집 화면 추천: 최근 자주 쓴 내용(이름)과 그때 고른 카테고리·결제수단. 금액은 담지 않는다.
    /// 보관하거나 지운 카테고리·결제수단은 비워서 돌려준다.
    func suggestions(kind: TransactionKind, matching query: String = "", limit: Int = 8) -> [TransactionTemplate] {
        SuggestionEngine.suggestions(
            kind: kind,
            matching: query,
            transactions: data.transactions,
            limit: limit,
            now: now
        ).map { item in
            var template = item
            if let id = template.categoryID, category(id)?.isArchived ?? true {
                template.categoryID = nil
            }
            if let id = template.paymentMethodID, paymentMethod(id)?.isArchived ?? true {
                template.paymentMethodID = nil
            }
            return template
        }
    }

    /// 내역·일정 검색 (각각 최신순, 최대 200개)
    func search(_ query: String) -> SearchResults {
        SearchEngine.search(query, in: data, today: now, calendar: calendar)
    }

    /// 다가오는 일정 회차 (오늘 시작 이후, 아직 안 끝난 것, 시작 순)
    func upcomingOccurrences(limit: Int = 3, withinDays: Int = 30) -> [EventOccurrence] {
        EventExpander.upcoming(events: data.events, after: now, limit: limit, withinDays: withinDays, calendar: calendar)
    }

    /// 반복 일정에서 특정 시작 시각의 회차
    func occurrence(eventID: UUID, start: Date) -> EventOccurrence? {
        guard let target = event(eventID) else { return nil }
        return EventExpander.occurrence(of: target, startingAt: start, calendar: calendar)
    }

    // MARK: - 일정에 쓴 돈

    /// 이 회차에 연결한 지출 합계 (할부로 산 것은 산 값 전체)
    func spending(for occurrence: EventOccurrence) -> EventSpending {
        guard let records = linkedRecords()[occurrence.eventID] else { return .empty }
        return EventSpending(records: records.filter { EventLinks.matches($0.eventLink, occurrence, calendar: calendar) })
    }

    /// 지출에 연결한 일정 회차. 연결하지 않았거나 그 회차가 없어졌으면 nil
    func linkedOccurrence(for transactionID: UUID) -> EventOccurrence? {
        guard let link = transaction(transactionID)?.eventLink, let target = event(link.eventID) else { return nil }
        guard target.isRepeating else { return EventExpander.baseOccurrence(of: target, calendar: calendar) }
        guard let day = link.day else { return nil }
        return EventExpander.occurrences(events: [target], on: day, calendar: calendar)
            .first { EventExpander.firstDay(of: $0, calendar: calendar) == day }
    }

    /// 이 회차에 연결한 지출을 ids 로 바꾼다. 빠진 지출은 연결만 풀리고 내역은 그대로 남는다.
    func setLinkedTransactions(_ ids: Set<UUID>, for occurrence: EventOccurrence) {
        let link = EventLinks.link(to: occurrence, calendar: calendar)
        let linked = Set(spending(for: occurrence).records.map(\.id))
        let message = AppStore.linkMessage(added: ids.subtracting(linked).count, removed: linked.subtracting(ids).count)
        relink(message: message) { record in
            if ids.contains(record.id) { return link }
            return EventLinks.matches(record.eventLink, occurrence, calendar: calendar) ? nil : record.eventLink
        }
    }

    /// 이번에 새로 잇거나 뺀 것만 센다. 이어 둔 것까지 세면 한 건을 빼고도 "3건을 연결했어요"가 된다.
    private static func linkMessage(added: Int, removed: Int) -> String {
        if added == 0 { return "지출 " + WonFormat.number(removed) + "건의 연결을 풀었어요" }
        if removed == 0 { return "지출 " + WonFormat.number(added) + "건을 연결했어요" }
        return "연결한 지출을 바꿨어요"
    }

    /// 지출 한 건의 일정을 바꾼다 (nil 이면 연결을 푼다)
    func link(_ transactionID: UUID, to occurrence: EventOccurrence?) {
        let link = occurrence.map { EventLinks.link(to: $0, calendar: calendar) }
        relink(message: link == nil ? "일정 연결을 풀었어요" : "일정에 연결했어요") { record in
            record.id == transactionID ? link : record.eventLink
        }
    }

    /// 지출마다 새 연결을 정해 한 번에 저장한다. 금액이나 날짜는 바뀌지 않으므로 합계도 그대로다.
    private func relink(message: String, newLink: (TransactionRecord) -> EventLink?) {
        var copy = data
        var previous: [UUID: EventLink?] = [:]
        for index in copy.transactions.indices where copy.transactions[index].kind == .expense {
            let record = copy.transactions[index]
            let link = newLink(record)
            guard link != record.eventLink else { continue }
            previous.updateValue(record.eventLink, forKey: record.id)
            copy.transactions[index].eventLink = link
        }
        guard !previous.isEmpty else { return }
        commit(copy, materialize: false)
        let undo = previous
        showToast(message, systemImage: "link", undo: { [weak self] in
            self?.restoreLinks(undo)
        })
    }

    private func restoreLinks(_ links: [UUID: EventLink?]) {
        var copy = data
        for index in copy.transactions.indices {
            guard let link = links[copy.transactions[index].id] else { continue }
            copy.transactions[index].eventLink = link
        }
        commit(copy, materialize: false)
        showToast("되돌렸어요", systemImage: "arrow.uturn.backward")
    }

    private func linkedRecords() -> [UUID: [TransactionRecord]] {
        validateCaches()
        if let linkedRecordsCache { return linkedRecordsCache }
        var result: [UUID: [TransactionRecord]] = [:]
        for record in data.transactions where record.kind == .expense {
            guard let link = record.eventLink else { continue }
            result[link.eventID, default: []].append(record)
        }
        linkedRecordsCache = result
        return result
    }

    // MARK: - Transactions

    /// 내역 저장 (id 가 같으면 바꾸고, 없으면 추가). updatedAt 을 지금으로.
    /// 반복 규칙과 연결된 내역이면 같은 (규칙, 달) 의 자동 기록을 대신한다.
    /// 이번 달 지출이면 예산 알림(80% / 100%)을 확인한다.
    func save(_ transaction: TransactionRecord) {
        var record = sanitized(transaction)
        let isNew = !data.transactions.contains { $0.id == record.id }
        if isNew {
            // "복사해서 새로 기록"으로 만든 새 내역이 원래 내역의 반복 연결을 그대로 들고 오면,
            // upsert 가 같은 (규칙, 달)의 원래 기록을 지워 버린다. 이미 그 회차가 있으면 일반 내역으로 저장한다.
            if let ruleID = record.recurringRuleID, let month = record.recurringMonth,
               data.transactions.contains(where: { $0.recurringRuleID == ruleID && $0.recurringMonth == month }) {
                record.recurringRuleID = nil
                record.recurringMonth = nil
            }
            // 새 할부는 아직 중도 상환하지 않았다
            record.installment?.paidOffMonth = nil
        }
        var copy = data
        AppStore.upsert(record, into: &copy)
        commit(copy)
        if isNew { markJustAdded([record.id]) }
        if record.kind == .expense && affects(record, month: currentMonth) {
            checkBudgetAlert()
        }
    }

    /// 새로 적은 줄을 잠깐 표시해 둔다. 입력 창이 닫히고 목록이 보일 시간을 준 뒤 거둔다.
    private func markJustAdded(_ ids: Set<UUID>) {
        justAddedTask?.cancel()
        justAdded = ids
        justAddedTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled else { return }
            self?.justAdded = []
        }
    }

    /// 빠른 입력으로 적은 여러 건을 한 번에 저장한다. "되돌리기"를 누르면 모두 지운다.
    /// - Parameter message: 저장한 뒤의 안내 (nil 이면 "3건을 저장했어요")
    /// - Returns: 이번 저장으로 예산의 80%나 100%를 넘었으면 그 안내
    @discardableResult
    func save(
        newTransactions records: [TransactionRecord],
        rules newRules: [RecurringRule] = [],
        events newEvents: [CalendarEvent] = [],
        message: String? = nil
    ) -> String? {
        let added = records.map { sanitized($0) }.filter { $0.amount > 0 }
        let rules = newRules.map { sanitized($0) }.filter { $0.amount > 0 }
        let events = newEvents.map { normalizedEvent($0) }
        let count = added.count + rules.count + events.count
        guard count > 0 else { return nil }
        var copy = data
        copy.transactions.append(contentsOf: added)
        copy.recurringRules.append(contentsOf: rules)
        copy.events.append(contentsOf: events)
        commit(copy)
        markJustAdded(Set(added.map(\.id)))
        // 예산 알림이 있으면 되돌리기를 잃지 않게 한 토스트로 함께 알린다
        let markKey = currentMonth.description
        let previousMark = data.settings.budgetAlertMarks[markKey]
        let changesBudget = added.contains { $0.kind == .expense && affects($0, month: currentMonth) }
            || rules.contains { $0.kind == .expense }
        let alert = changesBudget ? takeBudgetAlert() : nil
        let saved = message ?? WonFormat.number(count) + "건을 저장했어요"
        let ids = Set(added.map(\.id) + rules.map(\.id) + events.map(\.id))
        showToast(
            alert.map { saved + ". " + $0.message } ?? saved,
            systemImage: alert?.symbol ?? "checkmark.circle.fill",
            undo: { [weak self] in
                self?.removeAdded(ids, budgetMark: alert != nil ? (key: markKey, value: previousMark) : nil)
            }
        )
        return alert?.message
    }

    /// 앱을 열지 않고(단축어) 적은 것을 저장한다. 곧바로 앱을 열면 되돌릴 수 있게 토스트를 남겨 둔다 (`showWhatHappenedOffScreen`).
    /// 파일에 적지 못했으면 화면에도 남기지 않고 throw 한다 (다시 적었을 때 두 번 들어가지 않게).
    /// - Returns: 이번 저장으로 예산의 80%나 100%를 넘었으면 그 안내
    func saveFromShortcut(
        transactions: [TransactionRecord],
        rules: [RecurringRule],
        events: [CalendarEvent],
        message: String
    ) throws -> String? {
        guard canSaveToDisk else { throw DataFileStore.StoreError.unreadableFile }
        let previous = data
        lastSaveError = nil
        let notice = save(newTransactions: transactions, rules: rules, events: events, message: message)
        guard let error = lastSaveError else {
            shortcutToast = toast.map { (toast: $0, savedAt: Date()) }
            return notice
        }
        data = previous
        version &+= 1
        clearCaches()
        dismissToast()
        throw error
    }

    /// "고정 지출로 등록"(수입이면 "고정 수입으로 등록")을 켜고 저장: 규칙을 만들고 내역을 그 규칙의 첫 달 기록으로 연결해 한 번에 저장한다.
    func save(_ transaction: TransactionRecord, creatingRule rule: RecurringRule) {
        var newRule = sanitized(rule)
        var record = sanitized(transaction)
        let month = MonthKey(date: record.date, calendar: calendar)
        record.recurringRuleID = newRule.id
        record.recurringMonth = month
        if newRule.startMonth > month {
            newRule.startMonth = month
        }
        var copy = data
        if let index = copy.recurringRules.firstIndex(where: { $0.id == newRule.id }) {
            copy.recurringRules[index] = newRule
        } else {
            copy.recurringRules.append(newRule)
        }
        AppStore.upsert(record, into: &copy)
        commit(copy)
        // 지난 달에 시작한 규칙이면 이번 달 회차도 함께 기록될 수 있어 내역의 달과 상관없이 확인한다
        if record.kind == .expense {
            checkBudgetAlert()
        }
    }

    /// 내역 삭제. 반복 내역에서 자동 기록된 것이면 그 달은 다시 만들지 않도록 규칙의 skippedMonths 에 넣는다.
    /// "되돌리기" 토스트로 내역과 건너뛴 달을 모두 되돌릴 수 있다.
    func deleteTransaction(_ id: UUID) {
        guard let index = data.transactions.firstIndex(where: { $0.id == id }) else { return }
        let removed = data.transactions[index]
        var copy = data
        copy.transactions.remove(at: index)

        var addedSkip: (ruleID: UUID, month: MonthKey)? = nil
        if let ruleID = removed.recurringRuleID,
           let month = removed.recurringMonth,
           let ruleIndex = copy.recurringRules.firstIndex(where: { $0.id == ruleID }),
           !copy.recurringRules[ruleIndex].skippedMonths.contains(month) {
            copy.recurringRules[ruleIndex].skippedMonths.insert(month)
            addedSkip = (ruleID, month)
        }
        commit(copy)

        let skip = addedSkip
        let message = removed.recurringRuleID != nil ? "이번 회차를 삭제했어요" : "삭제했어요"
        showToast(message, systemImage: "trash", undo: { [weak self] in
            self?.restoreTransaction(removed, removingSkip: skip)
        })
    }

    /// 할부를 month 에 모두 갚은 것으로 (그 달 회차가 남은 금액을 모두 가져가고 이후 회차는 없다)
    func payOffInstallment(_ id: UUID, in month: MonthKey) {
        guard let index = data.transactions.firstIndex(where: { $0.id == id }),
              data.transactions[index].isInstallment else { return }
        let original = data.transactions[index]
        var copy = data
        copy.transactions[index].installment?.paidOffMonth = month
        copy.transactions[index].updatedAt = Date()
        commit(copy)
        // 이번 달로 남은 금액이 몰리면 예산 단계를 넘을 수 있다. 되돌리기를 잃지 않게 한 토스트로 함께 알린다.
        let markKey = currentMonth.description
        let previousMark = data.settings.budgetAlertMarks[markKey]
        let alert = month == currentMonth ? takeBudgetAlert() : nil
        let message = alert.map { "남은 할부를 갚았어요. " + $0.message } ?? "남은 할부를 한 번에 갚았어요"
        showToast(message, systemImage: alert?.symbol ?? "checkmark.circle.fill", undo: { [weak self] in
            // 되돌리면 이번에 기록한 예산 알림 단계도 되돌려, 나중에 실제로 넘을 때 다시 알려 준다
            self?.restoreRecord(original, budgetMark: alert != nil ? (key: markKey, value: previousMark) : nil)
        })
    }

    /// 중도 상환 취소
    func cancelInstallmentPayoff(_ id: UUID) {
        setInstallmentPayoff(id, month: nil)
    }

    // MARK: - Events

    /// 일정 저장 (id 가 같으면 바꾸고, 없으면 추가)
    func save(_ event: CalendarEvent) {
        save(event, movedDays: nil)
    }

    /// - Parameter movedDays: 회차가 며칠 옮겨졌는지. nil 이면 일정의 첫날이 옮겨진 만큼
    private func save(_ event: CalendarEvent, movedDays: Int?) {
        let normalized = normalizedEvent(event)
        var copy = data
        if let index = copy.events.firstIndex(where: { $0.id == normalized.id }) {
            EventLinks.follow(from: copy.events[index], to: normalized, movedDays: movedDays, in: &copy.transactions, calendar: calendar)
            copy.events[index] = normalized
        } else {
            copy.events.append(normalized)
        }
        commit(copy, materialize: false)
    }

    /// 반복 일정의 한 회차를 고쳐 저장한다.
    /// - `.all`: 시리즈 전체. 회차에서 바꾼 시각 차이만큼 시리즈 시작을 옮긴다.
    /// - `.thisOccurrence`: 그 회차만 빼고 고친 내용을 반복 없는 새 일정으로.
    /// - `.thisAndFollowing`: 원래 시리즈는 전날까지, 고친 내용은 그 회차부터 새 시리즈로.
    /// 반복이 아니거나 occurrenceStart 가 nil 이면 `save(_:)` 와 같다.
    func save(_ edited: CalendarEvent, scope: EventEditScope, occurrenceStart: Date?) {
        guard let original = event(edited.id), original.isRepeating, let occurrenceStart else {
            save(edited)
            return
        }
        let occurrenceDay = DayKey(date: occurrenceStart, calendar: calendar)
        switch scope {
        case .all:
            var updated = edited
            let shift = edited.start.timeIntervalSince(occurrenceStart)
            updated.start = original.start.addingTimeInterval(shift)
            updated.end = updated.start.addingTimeInterval(edited.duration)
            // 시리즈가 며칠 옮겨지면 빠진 회차도 같이 옮긴다 (안 그러면 지운 회차가 다시 나타난다)
            let dayShift = occurrenceDay.days(to: DayKey(date: edited.start, calendar: calendar), calendar: calendar)
            if dayShift == 0 {
                updated.excludedDays = original.excludedDays
            } else {
                updated.excludedDays = Set(original.excludedDays.map { $0.adding(days: dayShift, calendar: calendar) })
            }
            updated.createdAt = original.createdAt
            save(updated)
        case .thisOccurrence:
            detachOccurrence(eventID: original.id, day: occurrenceDay, edited: edited)
        case .thisAndFollowing:
            let firstDay = DayKey(date: original.start, calendar: calendar)
            var head = original
            head.repeatEnd = occurrenceDay.adding(days: -1, calendar: calendar).date(calendar: calendar)
            head.excludedDays = original.excludedDays.filter { $0 < occurrenceDay }
            // 첫 회차이거나, 앞쪽 회차가 모두 빠져 원래 시리즈에 남는 회차가 없으면 시리즈 전체를 고친다
            if occurrenceDay <= firstDay || !hasAnyOccurrence(head) {
                var updated = edited
                updated.excludedDays = original.excludedDays
                updated.createdAt = original.createdAt
                // 앞쪽 회차가 빠져 있으면 시작일은 이 회차로 바뀌지만, 회차가 옮겨진 것은 아니다
                save(updated, movedDays: occurrenceDay.days(to: DayKey(date: edited.start, calendar: calendar), calendar: calendar))
                return
            }

            var tail = normalizedEvent(edited)
            tail.id = UUID()
            tail.createdAt = Date()
            let editedDay = DayKey(date: tail.start, calendar: calendar)
            if tail.isRepeating && editedDay == occurrenceDay {
                // 날짜를 옮기지 않았으면 이후 회차에서 뺀 날은 그대로 유지
                let laterExclusions: Set<DayKey> = original.excludedDays.filter { $0 > occurrenceDay }
                tail.excludedDays = laterExclusions
            } else {
                tail.excludedDays = []
            }

            var copy = data
            if let index = copy.events.firstIndex(where: { $0.id == head.id }) {
                copy.events[index] = head
            }
            copy.events.append(tail)
            EventLinks.move(
                from: original.id,
                days: { $0 >= occurrenceDay },
                to: tail,
                shift: occurrenceDay.days(to: editedDay, calendar: calendar),
                in: &copy.transactions,
                calendar: calendar
            )
            commit(copy, materialize: false)
        }
    }

    /// 일정 삭제.
    /// - `.thisOccurrence`: 그 회차만 (excludedDays 에 추가)
    /// - `.thisAndFollowing`: 그 회차부터 (repeatEnd 를 전날로. 첫 회차면 전체 삭제)
    /// - `.all` 또는 반복이 아닌 일정: 전체 삭제
    /// occurrenceDay 는 그 회차가 걸친 아무 날이어도 된다 (여러 날 일정은 회차의 시작일로 바꿔 처리).
    /// 지운 뒤 남는 회차가 하나도 없으면 일정 자체를 지운다. "되돌리기" 토스트를 보여준다.
    func deleteEvent(_ id: UUID, scope: EventEditScope = .all, occurrenceDay: DayKey? = nil) {
        guard let index = data.events.firstIndex(where: { $0.id == id }) else { return }
        let original = data.events[index]
        var copy = data
        // 연결한 지출은 남기고 연결만 푼다. 되돌리면 다시 잇는다
        var unlinked: [UUID: EventLink] = [:]
        if original.isRepeating, let tappedDay = occurrenceDay {
            // excludedDays 는 회차의 "시작일" 기준이다. 2일짜리 회차의 둘째 날을 넘겨도 그 회차가 지워지게 한다.
            let day = occurrenceStartDay(of: original, covering: tappedDay)
            switch scope {
            case .thisOccurrence:
                copy.events[index].excludedDays.insert(day)
                unlinked = EventLinks.clear(eventID: id, days: { $0 == day }, in: &copy.transactions)
            case .thisAndFollowing:
                let firstDay = DayKey(date: original.start, calendar: calendar)
                if day <= firstDay {
                    copy.events.remove(at: index)
                } else {
                    copy.events[index].repeatEnd = day.adding(days: -1, calendar: calendar).date(calendar: calendar)
                    unlinked = EventLinks.clear(eventID: id, days: { $0 >= day }, in: &copy.transactions)
                }
            case .all:
                copy.events.remove(at: index)
            }
            // 남은 회차가 없는 반복 일정은 화면에 안 보이는데 검색에는 나오므로 같이 지운다
            if let remainingIndex = copy.events.firstIndex(where: { $0.id == id }),
               !hasAnyOccurrence(copy.events[remainingIndex]) {
                copy.events.remove(at: remainingIndex)
            }
        } else {
            copy.events.remove(at: index)
        }
        if !copy.events.contains(where: { $0.id == id }) {
            unlinked.merge(EventLinks.clear(eventID: id, in: &copy.transactions)) { kept, _ in kept }
        }
        commit(copy, materialize: false)
        let links = unlinked
        showToast("일정을 삭제했어요", systemImage: "trash", undo: { [weak self] in
            self?.restoreEvent(original, links: links)
        })
    }

    /// 반복 일정의 한 회차를 떼어 낸다: 원래 일정에서 그 날을 빼고, edited 를 반복 없는 새 일정으로 저장.
    /// 반복이 아닌 일정이면 떼어 낼 회차가 없으므로 그 일정을 edited 로 고친다 (복제하지 않는다).
    func detachOccurrence(eventID: UUID, day: DayKey, edited: CalendarEvent) {
        if let original = event(eventID), !original.isRepeating {
            var replacement = edited
            replacement.id = original.id
            replacement.createdAt = original.createdAt
            save(replacement)
            return
        }
        var copy = data
        var startDay = day
        if let index = copy.events.firstIndex(where: { $0.id == eventID }) {
            startDay = occurrenceStartDay(of: copy.events[index], covering: day)
            copy.events[index].excludedDays.insert(startDay)
            if !hasAnyOccurrence(copy.events[index]) {
                copy.events.remove(at: index)
            }
        }
        var single = edited
        single.id = UUID()
        single.repeatRule = .none
        single.repeatEnd = nil
        single.excludedDays = []
        single.createdAt = Date()
        copy.events.append(normalizedEvent(single))
        EventLinks.move(from: eventID, days: { $0 == startDay }, to: single, shift: 0, in: &copy.transactions, calendar: calendar)
        commit(copy, materialize: false)
    }

    // MARK: - Payment methods

    /// 결제수단 저장. 새 카드는 맨 뒤 순서로. 현금은 종류·보관 상태를 바꿀 수 없다.
    func save(_ method: PaymentMethod) {
        var updated = method
        updated.name = updated.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if updated.name.isEmpty {
            updated.name = updated.kind.displayName
        }
        if let target = updated.monthlyTarget, target <= 0 {
            updated.monthlyTarget = nil
        }
        if updated.id == PaymentMethod.cashID {
            updated.kind = .cash
            updated.isArchived = false
            updated.sortOrder = 0
        }
        var copy = data
        if let index = copy.paymentMethods.firstIndex(where: { $0.id == updated.id }) {
            copy.paymentMethods[index] = updated
        } else {
            if !updated.isCash {
                let maxOrder = copy.paymentMethods.map { $0.sortOrder }.max() ?? 0
                updated.sortOrder = maxOrder + 1
            }
            copy.paymentMethods.append(updated)
        }
        commit(copy, materialize: false)
    }

    /// 보관함으로 옮기기 / 꺼내기 (현금은 제외)
    func setArchived(_ archived: Bool, paymentMethod id: UUID) {
        guard id != PaymentMethod.cashID,
              let index = data.paymentMethods.firstIndex(where: { $0.id == id }) else { return }
        var copy = data
        copy.paymentMethods[index].isArchived = archived
        commit(copy, materialize: false)
    }

    /// 내역이나 반복 규칙에서 쓰고 있는지
    func isPaymentMethodInUse(_ id: UUID) -> Bool {
        data.transactions.contains { $0.paymentMethodID == id } || data.recurringRules.contains { $0.paymentMethodID == id }
    }

    /// 쓰지 않는 결제수단만 지운다 (현금 불가). 지웠으면 true.
    @discardableResult
    func deletePaymentMethod(_ id: UUID) -> Bool {
        guard id != PaymentMethod.cashID,
              !isPaymentMethodInUse(id),
              let index = data.paymentMethods.firstIndex(where: { $0.id == id }) else { return false }
        let removed = data.paymentMethods[index]
        var copy = data
        copy.paymentMethods.remove(at: index)
        commit(copy, materialize: false)
        showToast("결제수단을 삭제했어요", systemImage: "trash", undo: { [weak self] in
            self?.restorePaymentMethod(removed)
        })
        return true
    }

    /// 카드 순서 바꾸기. offsets 는 `activeCards` 기준.
    func movePaymentMethods(fromOffsets source: IndexSet, toOffset destination: Int) {
        let reordered = AppStore.moved(activeCards, fromOffsets: source, toOffset: destination)
        applyCardOrder(reordered)
    }

    /// 종류(신용/체크)별 목록 안에서 순서 바꾸기. offsets 는 `paymentMethods(kind:)` 기준.
    func movePaymentMethods(kind: PaymentKind, fromOffsets source: IndexSet, toOffset destination: Int) {
        let all = activeCards
        let subset = all.filter { $0.kind == kind }
        let reorderedSubset = AppStore.moved(subset, fromOffsets: source, toOffset: destination)
        var iterator = reorderedSubset.makeIterator()
        var merged: [PaymentMethod] = []
        for method in all {
            if method.kind == kind {
                if let next = iterator.next() {
                    merged.append(next)
                }
            } else {
                merged.append(method)
            }
        }
        applyCardOrder(merged)
    }

    // MARK: - Categories

    /// 카테고리 저장. 새 카테고리는 같은 종류의 맨 뒤 순서로.
    func save(_ category: LedgerCategory) {
        var updated = category
        updated.name = updated.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if updated.name.isEmpty {
            updated.name = "기타"
        }
        var copy = data
        if let index = copy.categories.firstIndex(where: { $0.id == updated.id }) {
            copy.categories[index] = updated
        } else {
            let maxOrder = copy.categories.filter { $0.kind == updated.kind }.map { $0.sortOrder }.max() ?? -1
            updated.sortOrder = maxOrder + 1
            copy.categories.append(updated)
        }
        commit(copy, materialize: false)
    }

    /// 내역이나 반복 규칙에서 쓰고 있는지
    func isCategoryInUse(_ id: UUID) -> Bool {
        data.transactions.contains { $0.categoryID == id } || data.recurringRules.contains { $0.categoryID == id }
    }

    /// 카테고리 삭제. 쓰고 있으면 지우지 않고 보관한다. 실제로 지웠으면 true, 보관했으면 false.
    @discardableResult
    func deleteCategory(_ id: UUID) -> Bool {
        guard let index = data.categories.firstIndex(where: { $0.id == id }) else { return false }
        let removed = data.categories[index]
        var copy = data
        if isCategoryInUse(id) {
            copy.categories[index].isArchived = true
            commit(copy, materialize: false)
            showToast("쓰고 있는 카테고리라 보관했어요", systemImage: "archivebox", undo: { [weak self] in
                self?.setArchived(false, category: id)
            })
            return false
        }
        copy.categories.remove(at: index)
        commit(copy, materialize: false)
        showToast("카테고리를 삭제했어요", systemImage: "trash", undo: { [weak self] in
            self?.restoreCategory(removed)
        })
        return true
    }

    /// 카테고리 보관 / 꺼내기
    func setArchived(_ archived: Bool, category id: UUID) {
        guard let index = data.categories.firstIndex(where: { $0.id == id }) else { return }
        var copy = data
        copy.categories[index].isArchived = archived
        commit(copy, materialize: false)
    }

    /// 카테고리 순서 바꾸기. offsets 는 `categories(for: kind)` (보관 제외) 기준.
    func moveCategories(kind: TransactionKind, fromOffsets source: IndexSet, toOffset destination: Int) {
        let active = categories(for: kind)
        let reordered = AppStore.moved(active, fromOffsets: source, toOffset: destination)
        let archived = data.categories.filter { $0.kind == kind && $0.isArchived }.sorted { $0.sortOrder < $1.sortOrder }
        var orderByID: [UUID: Int] = [:]
        var order = 0
        for item in reordered + archived {
            orderByID[item.id] = order
            order += 1
        }
        var copy = data
        for index in copy.categories.indices {
            if let newOrder = orderByID[copy.categories[index].id] {
                copy.categories[index].sortOrder = newOrder
            }
        }
        commit(copy, materialize: false)
    }

    // MARK: - Recurring rules

    /// 반복 규칙 저장 후 날짜가 지난 달을 기록한다. 이미 기록된 내역의 금액·내용은 바뀌지 않는다.
    /// 날짜(매달 N일)를 바꾸면 이번 달 이후 기록 중 날짜를 손으로 옮기지 않은 것은 새 날짜로 함께 옮긴다
    /// (`RecurringEngine.alignRecords`). 새 날짜가 오늘 뒤면 그날까지 '예정'으로 보인다.
    /// 편집 화면에서 멈춘 규칙을 다시 켠 경우(시작 월은 그대로)는 `setRuleActive` 와 같이
    /// 시작 월을 이번 달로 옮겨, 멈춘 동안의 달을 소급 기록하지 않는다.
    func save(_ rule: RecurringRule) {
        var updated = sanitized(rule)
        var copy = data
        if let index = copy.recurringRules.firstIndex(where: { $0.id == updated.id }) {
            let existing = copy.recurringRules[index]
            let month = currentMonth
            if !existing.isActive && updated.isActive
                && updated.startMonth == existing.startMonth && updated.startMonth < month {
                updated.startMonth = month
                if let end = updated.endMonth, end < month {
                    updated.endMonth = nil
                }
            }
            copy.recurringRules[index] = updated
            RecurringEngine.alignRecords(
                &copy.transactions,
                with: [updated],
                previous: [existing.id: existing],
                today: now,
                calendar: calendar
            )
        } else {
            copy.recurringRules.append(updated)
        }
        commit(copy)
        // 저장하면서 이번 달 회차가 기록될 수 있으니 예산 알림도 확인한다 (이미 알린 단계면 조용히 지나간다)
        if updated.kind == .expense {
            checkBudgetAlert()
        }
    }

    /// 반복 규칙 삭제. removeRecordedTransactions 면 기록된 내역도 지우고, 아니면 일반 내역으로 남긴다.
    /// "되돌리기" 토스트로 규칙과 내역을 모두 되돌릴 수 있다.
    func deleteRule(_ id: UUID, removeRecordedTransactions: Bool) {
        guard let index = data.recurringRules.firstIndex(where: { $0.id == id }) else { return }
        let removedRule = data.recurringRules[index]
        let linked = data.transactions.filter { $0.recurringRuleID == id }
        var copy = data
        copy.recurringRules.remove(at: index)
        if removeRecordedTransactions {
            copy.transactions.removeAll { $0.recurringRuleID == id }
        } else {
            for txIndex in copy.transactions.indices where copy.transactions[txIndex].recurringRuleID == id {
                copy.transactions[txIndex].recurringRuleID = nil
                copy.transactions[txIndex].recurringMonth = nil
            }
        }
        commit(copy, materialize: false)
        showToast(removedRule.kind.fixedName + "을 삭제했어요", systemImage: "trash", undo: { [weak self] in
            self?.restoreRule(removedRule, linkedTransactions: linked)
        })
    }

    /// 사용 / 일시 중지. 다시 켜면 시작 월을 이번 달로 옮겨 멈춘 동안의 달은 소급 기록하지 않는다.
    func setRuleActive(_ id: UUID, _ active: Bool) {
        guard let index = data.recurringRules.firstIndex(where: { $0.id == id }) else { return }
        var copy = data
        let wasActive = copy.recurringRules[index].isActive
        copy.recurringRules[index].isActive = active
        if active && !wasActive {
            let month = currentMonth
            if copy.recurringRules[index].startMonth < month {
                copy.recurringRules[index].startMonth = month
            }
            if let end = copy.recurringRules[index].endMonth, end < copy.recurringRules[index].startMonth {
                copy.recurringRules[index].endMonth = nil
            }
        }
        let isExpense = copy.recurringRules[index].kind == .expense
        commit(copy)
        // 다시 켜면서 이번 달 회차가 바로 기록될 수 있다
        if active && !wasActive && isExpense {
            checkBudgetAlert()
        }
    }

    /// 그 달만 건너뛰기. 이미 기록된 내역이 있으면 지운다. "되돌리기" 가능.
    func skipRecurring(_ id: UUID, month: MonthKey) {
        guard let index = data.recurringRules.firstIndex(where: { $0.id == id }) else { return }
        var copy = data
        let alreadySkipped = copy.recurringRules[index].skippedMonths.contains(month)
        copy.recurringRules[index].skippedMonths.insert(month)
        let removed = copy.transactions.filter { $0.recurringRuleID == id && $0.recurringMonth == month }
        copy.transactions.removeAll { $0.recurringRuleID == id && $0.recurringMonth == month }
        commit(copy, materialize: false)
        showToast("\(month.month)월은 건너뛸게요", systemImage: "forward.end", undo: { [weak self] in
            self?.restoreSkip(ruleID: id, month: month, removeSkip: !alreadySkipped, transactions: removed)
        })
    }

    /// 건너뛴 달을 다시 반영한다 (날짜가 지났으면 바로 기록).
    func unskipRecurring(_ id: UUID, month: MonthKey) {
        guard let index = data.recurringRules.firstIndex(where: { $0.id == id }) else { return }
        var copy = data
        copy.recurringRules[index].skippedMonths.remove(month)
        let isExpense = copy.recurringRules[index].kind == .expense
        commit(copy)
        if isExpense && month == currentMonth {
            checkBudgetAlert()
        }
    }

    // MARK: - Budget & settings

    /// 매달 기본 예산 (0 = 예산 없음)
    func setDefaultBudget(_ amount: Won) {
        var copy = data
        copy.settings.defaultMonthlyBudget = max(0, amount)
        normalizeBudgetMarks(in: &copy)
        commit(copy, materialize: false)
    }

    /// 그 달만 다른 예산 (nil 이면 기본 예산으로 되돌림)
    func setBudget(_ amount: Won?, for month: MonthKey) {
        var copy = data
        copy.settings.setBudget(amount.map { max(0, $0) }, for: month)
        normalizeBudgetMarks(in: &copy)
        commit(copy, materialize: false)
    }

    /// 설정 바꾸기: `store.updateSettings { $0.showHolidays = false }`
    func updateSettings(_ change: (inout AppSettings) -> Void) {
        var copy = data
        change(&copy.settings)
        if !copy.settings.appLockEnabled {
            isLocked = false
        }
        if AppStore.differOnlyInCalendarLook(data.settings, copy.settings) {
            // 보는 방식만 바뀌면 돈과 일정은 그대로다. 계산해 둔 것을 지우거나 위젯과 알림까지
            // 새로 고치면 화면이 바뀌는 도중에 잠깐 멈춘다. `data` 를 읽는 모든 화면(미리 그려 둔 옆 달까지)이
            // 다시 그려지지 않게, 알리지 않고 바꾼 뒤 `calendarStyle` 과 `showsEventNamesInCalendar` 를 읽는 화면에만 알린다
            _data = copy
            calendarStyleRevision &+= 1
            persist()
            return
        }
        commit(copy, materialize: false)
    }

    private static func differOnlyInCalendarLook(_ old: AppSettings, _ new: AppSettings) -> Bool {
        guard old != new else { return false }
        var same = new
        same.calendarStyle = old.calendarStyle
        same.showEventNamesInCalendar = old.showEventNamesInCalendar
        return same == old
    }

    // MARK: - App lock

    /// 백그라운드로 갈 때 부른다 (잠금이 켜져 있으면 잠근다). 인증 중에는 무시한다.
    func lockIfNeeded() {
        guard data.settings.appLockEnabled, !isAuthenticating else { return }
        isLocked = true
    }

    /// 잠금 해제 (Face ID / Touch ID / 암호). 성공하면 true.
    /// 기기에 암호가 아예 없으면 잠가 둘 수 없으므로 바로 해제한다.
    @discardableResult
    func unlock() async -> Bool {
        guard isLocked else { return true }
        guard !isAuthenticating else { return false }
        let service = AppLockService.shared
        guard service.canAuthenticate else {
            isLocked = false
            showWhatHappenedOffScreen()
            return true
        }
        isAuthenticating = true
        let success = await service.authenticate()
        isAuthenticating = false
        if success {
            isLocked = false
            showWhatHappenedOffScreen()
        }
        return success
    }

    /// 앱 잠금 켜기/끄기. 켤 때는 먼저 인증한다. 바뀐 뒤의 상태를 돌려준다.
    @discardableResult
    func setAppLockEnabled(_ enabled: Bool) async -> Bool {
        if enabled {
            let service = AppLockService.shared
            guard service.canAuthenticate else {
                showToast("기기 암호를 먼저 설정해 주세요", systemImage: "lock.slash")
                return data.settings.appLockEnabled
            }
            isAuthenticating = true
            let success = await service.authenticate(reason: "한달 잠금을 켜요")
            isAuthenticating = false
            guard success else { return data.settings.appLockEnabled }
        }
        updateSettings { $0.appLockEnabled = enabled }
        return data.settings.appLockEnabled
    }

    // MARK: - Time

    /// 지금 시각으로 갱신한다 (앱이 다시 활성화될 때, 날짜가 바뀔 때).
    /// 날짜가 지난 반복 내역을 기록하고, 날짜가 바뀌었으면 위젯을 새로고침하고, 알림 예약을 다시 맞춘다.
    func refreshNow() {
        refreshNow(to: Date())
    }

    /// 기준 시각을 date 로 (테스트용)
    func refreshNow(to date: Date) {
        if writesSuspended {
            reloadAfterUnreadableLaunch()
        }
        let previousDay = today
        let newDay = DayKey(date: date, calendar: calendar)
        let dayChanged = newDay != previousDay
        if dayChanged || abs(date.timeIntervalSince(now)) >= 60 {
            now = date
        }
        var copy = data
        if materializeRecurring(into: &copy) {
            commit(copy, materialize: false)
        } else {
            if dayChanged {
                clearCaches()
                if sideEffectsEnabled {
                    WidgetRefresher.shared.reload()
                }
            }
            // 앱이 활성화될 때마다 알림 예약을 다시 맞춘다 (디바운스, 데이터가 그대로면 같은 예약).
            // 설정 앱에서 알림을 켜고 돌아온 경우에도 다음 변경을 기다리지 않고 바로 예약된다.
            scheduleNotificationRefresh()
        }
    }

    // MARK: - Backup & data

    /// 백업 파일(`한달-백업-yyyy-MM-dd.json`)을 임시 폴더에 만들어 URL 을 돌려준다 (ShareLink/fileExporter 용).
    func exportBackupFile() throws -> URL {
        try fileStore.exportBackup(data, now: now, calendar: calendar)
    }

    /// 백업 파일로 모든 데이터를 바꾼다. 형식이 맞지 않으면 throw (지금 데이터는 그대로).
    /// "되돌리기" 토스트로 불러오기 전 데이터로 돌아갈 수 있다.
    func importBackup(from url: URL) throws {
        var imported = try fileStore.importBackup(from: url)
        imported.settings.hasCompletedOnboarding = true
        if !imported.settings.hasPlainCards {
            _ = CardArt.makePlain(in: &imported.paymentMethods)
            imported.settings.hasPlainCards = true
        }
        let previous = data
        isLocked = false
        replaceEverything(with: imported)
        showToast("백업을 불러왔어요", systemImage: "checkmark.circle.fill", undo: { [weak self] in
            self?.replaceAll(with: previous, message: "불러오기 전으로 되돌렸어요")
        })
    }

    /// 예시 데이터로 바꾼다 (화면·보안 설정은 유지).
    func loadSampleData() {
        let previous = data
        var sample = SampleData.make(now: now, calendar: calendar)
        let current = data.settings
        sample.settings.appearance = current.appearance
        sample.settings.weekStartsOnMonday = current.weekStartsOnMonday
        sample.settings.showAmountsInCalendar = current.showAmountsInCalendar
        sample.settings.showHolidays = current.showHolidays
        sample.settings.showEventNamesInCalendar = current.showEventNamesInCalendar
        sample.settings.calendarStyle = current.calendarStyle
        sample.settings.appLockEnabled = current.appLockEnabled
        sample.settings.hideAmountsInWidgets = current.hideAmountsInWidgets
        sample.settings.notificationsEnabled = current.notificationsEnabled
        sample.settings.eventAlertsEnabled = current.eventAlertsEnabled
        sample.settings.budgetAlertsEnabled = current.budgetAlertsEnabled
        sample.settings.recurringRemindersEnabled = current.recurringRemindersEnabled
        sample.settings.defaultEventAlert = current.defaultEventAlert
        sample.settings.hasCompletedOnboarding = true
        replaceEverything(with: sample)
        showToast("예시 데이터를 넣었어요", systemImage: "sparkles", undo: { [weak self] in
            self?.replaceAll(with: previous, message: "예시 데이터를 넣기 전으로 되돌렸어요")
        })
    }

    /// 모든 데이터를 지우고 처음 상태로 (온보딩은 다시 보여주지 않는다).
    func eraseAllData() {
        let previous = data
        var fresh = DefaultData.makeInitial()
        fresh.settings.hasCompletedOnboarding = true
        isLocked = false
        commit(fresh)
        showToast("모든 데이터를 지웠어요", systemImage: "trash", undo: { [weak self] in
            self?.replaceAll(with: previous, message: "지우기 전으로 되돌렸어요")
        })
    }

    // MARK: - Toast

    /// 토스트를 띄운다. 약 3.5초(되돌리기가 있으면 4.5초) 뒤 사라진다. 이전 토스트는 바로 바뀐다.
    func showToast(_ message: String, systemImage: String? = nil, undo: (() -> Void)? = nil, receipt: ToastReceipt? = nil) {
        // 방금 띄운 예산 경고는 "저장했어요" 같은 일반 토스트로 덮지 않는다
        if undo == nil, let until = priorityToastUntil, Date() < until {
            return
        }
        priorityToastUntil = nil
        presentToast(Toast(message: message, systemImage: systemImage, undo: undo, receipt: receipt), seconds: undo == nil ? 3.5 : 4.5)
    }

    /// 토스트 닫기 (id 를 주면 그 토스트일 때만)
    func dismissToast(id: UUID? = nil) {
        guard let current = toast else { return }
        if let id, current.id != id { return }
        toast = nil
        if id == nil {
            toastTask?.cancel()
            toastTask = nil
        }
    }

    /// 토스트의 되돌리기 실행 (되돌리기를 누르면 토스트는 닫힌다)
    func performUndo(of toast: Toast) {
        guard let undo = toast.undo else { return }
        if shortcutToast?.toast.id == toast.id { shortcutToast = nil }
        dismissToast(id: toast.id)
        isPuttingBack = true
        undo()
        isPuttingBack = false
    }

    // MARK: - Private: commit

    private func commit(_ newData: AppData, materialize: Bool = true) {
        var next = newData
        DefaultData.ensureEssentials(&next)
        if materialize {
            materializeRecurring(into: &next)
        }
        let month = today.monthKey
        let spentBefore = budgetStatus(for: month).spent
        data = next
        version &+= 1
        clearCaches()
        persist()
        if sideEffectsEnabled {
            leaveReceiptForDuck(month: month, before: spentBefore)
            WidgetRefresher.shared.reload()
            scheduleNotificationRefresh()
        }
    }

    // MARK: - Duck widget

    /// 이번 달 지출이 늘었으면 위젯의 오리가 먹을 영수증을 남긴다 (`DuckMeal`)
    private func leaveReceiptForDuck(month: MonthKey, before: Won) {
        let store = DuckMealStore(directory: fileStore.directoryURL)
        // 내보냈지만 아직 받아 가지 않은 영수증에 이어 붙인다 (단축어로 잇달아 적을 때)
        store.takeBack()
        let meal = store.load()
        var next = DuckMeal.following(meal, month: month, before: before, after: budgetStatus(for: month).spent)
        if isPuttingBack, next?.id != meal?.id { next = nil }
        if next != meal { store.save(next) }
        widgetsAreStale = true
    }

    /// 앱을 닫아 위젯이 보이게 될 때 부른다. 바뀐 것이 있으면 위젯을 한 번 더 새로 고치고, 오리에게 영수증을 먹인다.
    /// - Parameter behindCard: 앱을 열지 않고 적었다. 답장 카드를 닫을 만큼 기다렸다가 먹인다.
    func showWidgets(behindCard: Bool = false) {
        refreshWidgets(onlyLock: false, behindCard: behindCard)
        widgetsAreStale = false
    }

    /// 앱 화면이 가려질 때 부른다. 잠갔다가 바로 켜면 아이폰은 앱이 아직 앞에 있다고 보는데 잠금 화면 위젯은 보인다.
    /// 그때 위젯이 스스로 새로 고쳐지기도 해서 영수증은 먼저 내보내고, 그대로 가려져 있으면 한 번 더 부탁한다.
    /// 앱이 앞에 있을 때 한 부탁은 아이폰이 미루기도 하므로, 앱이 뒤로 가면 `showWidgets` 가 다시 부탁한다.
    func coverScreen(behindCard: Bool = false) {
        guard sideEffectsEnabled else { return }
        let hasReceipt = DuckMealStore(directory: fileStore.directoryURL).serve(onlyLock: true, behindCard: behindCard)
        guard hasReceipt || widgetsAreStale else { return }
        WidgetRefresher.shared.ifStillCovered { [weak self] in
            self?.refreshWidgets(onlyLock: true, behindCard: behindCard)
        }
    }

    private func refreshWidgets(onlyLock: Bool, behindCard: Bool) {
        guard sideEffectsEnabled else { return }
        let store = DuckMealStore(directory: fileStore.directoryURL)
        let hasReceipt = store.serve(onlyLock: onlyLock, behindCard: behindCard)
        guard hasReceipt || widgetsAreStale else { return }
        WidgetRefresher.shared.reloadNow()
        if hasReceipt, let meal = store.load() {
            WidgetRefresher.shared.remindDuck { store.hasStarted(meal) }
        }
    }

    /// 앱이 다시 앞에 왔다. 위젯이 아직 받아 가지 않은 영수증은 거두었다가 앱을 닫을 때 다시 내보낸다.
    func hideWidgets() {
        guard sideEffectsEnabled else { return }
        WidgetRefresher.shared.stopReminding()
        DuckMealStore(directory: fileStore.directoryURL).takeBack()
    }

    /// 시작할 때 파일을 읽지 못했으면(기기 잠금 직후 등) 다시 읽어 본다. 읽히면 그 데이터로 바꾸고 저장을 다시 허용한다.
    /// (그 사이 화면에서 바꾼 내용은 저장되지 않았으므로 파일 내용이 기준이다.)
    private func reloadAfterUnreadableLaunch() {
        let retried = fileStore.loadWithStatus()
        guard retried.status == .loaded else { return }
        writesSuspended = false
        data = retried.data
        version &+= 1
        clearCaches()
        if retried.data.settings.appLockEnabled {
            isLocked = true
        }
        dismissToast()
        if sideEffectsEnabled {
            WidgetRefresher.shared.reload()
            scheduleNotificationRefresh()
        }
    }

    private func persist() {
        guard !isPreview, !writesSuspended else { return }
        do {
            try fileStore.save(data)
            lastSaveError = nil
        } catch {
            lastSaveError = error
            showToast("저장하지 못했어요. 저장 공간을 확인해 주세요", systemImage: "exclamationmark.triangle.fill")
        }
    }

    /// 고정 지출·수입: 손대지 않은 이번 달 이후 기록을 규칙 날짜에 맞추고, 날짜가 된 회차를 기록한다.
    /// (예전 버전에서 규칙 날짜만 바뀌고 기록은 옛 날짜에 남은 경우도 여기서 바로잡힌다.)
    @discardableResult
    private func materializeRecurring(into target: inout AppData) -> Bool {
        let aligned = RecurringEngine.alignRecords(
            &target.transactions,
            with: target.recurringRules,
            today: now,
            calendar: calendar
        )
        let missing = RecurringEngine.missingTransactions(
            rules: target.recurringRules,
            existing: target.transactions,
            today: now,
            calendar: calendar
        )
        guard !missing.isEmpty else { return aligned }
        target.transactions.append(contentsOf: missing)
        return true
    }

    private func scheduleNotificationRefresh() {
        guard sideEffectsEnabled, !isPreview else { return }
        notificationTask?.cancel()
        notificationTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled, let self else { return }
            let snapshot = self.data
            await NotificationService.shared.reschedule(using: snapshot, now: Date())
        }
    }

    /// 미뤄 둔 알림 예약을 그만둔다. 되묻기만 했을 때 쓴다 (저장하거나 앱을 열면 다시 맞춘다).
    func cancelNotificationRefresh() {
        notificationTask?.cancel()
        notificationTask = nil
    }

    /// 미뤄 둔 알림 예약을 지금 끝낸다. 답하고 나면 앱이 곧 멈추는 단축어가 쓴다.
    /// (멈춘 채로 미뤄 두면 지우기만 하고 다시 예약하지 못할 수 있다.) 권한이 없으면 묻지 않는다.
    func rescheduleNotificationsNow() async {
        cancelNotificationRefresh()
        guard sideEffectsEnabled, canSaveToDisk else { return }
        guard await NotificationService.shared.isAuthorized() else { return }
        await NotificationService.shared.reschedule(using: data)
    }

    // MARK: - Private: caches

    /// version, now 를 읽어서 화면이 데이터·날짜 변경을 관찰하게 하고, 바뀌었으면 캐시를 비운다.
    private func validateCaches() {
        let currentVersion = version
        let currentDay = today
        if cacheVersion != currentVersion || cacheDay != currentDay {
            clearCaches()
            cacheVersion = currentVersion
            cacheDay = currentDay
        }
    }

    private func clearCaches() {
        ledgerCache.removeAll()
        budgetCache.removeAll()
        insightsCache.removeAll()
        occurrenceCache.removeAll()
        recurringCache.removeAll()
        installmentCache.removeAll()
        linkedRecordsCache = nil
        cacheVersion = -1
        cacheDay = nil
    }

    // MARK: - Private: restore (undo)

    private func restoreTransaction(_ record: TransactionRecord, removingSkip skip: (ruleID: UUID, month: MonthKey)?) {
        var copy = data
        if let skip, let ruleIndex = copy.recurringRules.firstIndex(where: { $0.id == skip.ruleID }) {
            copy.recurringRules[ruleIndex].skippedMonths.remove(skip.month)
        }
        AppStore.upsert(record, into: &copy)
        commit(copy)
        showToast("되돌렸어요", systemImage: "arrow.uturn.backward")
    }

    /// 바꾸기 전 내역 그대로 되돌린다 (updatedAt 포함).
    /// - Parameter budgetMark: 함께 되돌릴 예산 알림 단계 (달 키, 이전 값). nil 이면 그대로 둔다.
    private func restoreRecord(_ record: TransactionRecord, budgetMark: (key: String, value: Int?)? = nil) {
        var copy = data
        if let index = copy.transactions.firstIndex(where: { $0.id == record.id }) {
            copy.transactions[index] = record
        } else {
            copy.transactions.append(record)
        }
        if let budgetMark {
            copy.settings.budgetAlertMarks[budgetMark.key] = budgetMark.value
        }
        commit(copy)
        showToast("되돌렸어요", systemImage: "arrow.uturn.backward")
    }

    /// 방금 한꺼번에 저장한 내역을 도로 지운다
    private func removeAdded(_ ids: Set<UUID>, budgetMark: (key: String, value: Int?)?) {
        var copy = data
        // 새 고정 지출이 저절로 적은 내역도 함께 지운다
        copy.transactions.removeAll { record in
            ids.contains(record.id) || (record.recurringRuleID.map { ids.contains($0) } ?? false)
        }
        copy.recurringRules.removeAll { ids.contains($0.id) }
        copy.events.removeAll { ids.contains($0.id) }
        if let budgetMark {
            copy.settings.budgetAlertMarks[budgetMark.key] = budgetMark.value
        }
        commit(copy)
        showToast("되돌렸어요", systemImage: "arrow.uturn.backward")
    }

    private func setInstallmentPayoff(_ id: UUID, month: MonthKey?) {
        guard let index = data.transactions.firstIndex(where: { $0.id == id }),
              data.transactions[index].isInstallment else { return }
        var copy = data
        copy.transactions[index].installment?.paidOffMonth = month
        copy.transactions[index].updatedAt = Date()
        commit(copy)
    }

    /// 처음 켤 때 나눠 준 일정 색을 다시 파란색으로 되돌린다.
    private func restoreBlue(_ ids: Set<UUID>) {
        var copy = data
        for index in copy.events.indices where ids.contains(copy.events[index].id) {
            copy.events[index].color = .blue
        }
        commit(copy)
        showToast("일정 색을 되돌렸어요", systemImage: "arrow.uturn.backward")
    }

    private func restoreArts(_ arts: [UUID: CardArt]) {
        var copy = data
        for index in copy.paymentMethods.indices {
            guard let art = arts[copy.paymentMethods[index].id] else { continue }
            copy.paymentMethods[index].art = art
        }
        commit(copy)
        showToast("카드 무늬를 되돌렸어요", systemImage: "arrow.uturn.backward")
    }

    private func restoreEvent(_ original: CalendarEvent, links: [UUID: EventLink]) {
        var copy = data
        if let index = copy.events.firstIndex(where: { $0.id == original.id }) {
            copy.events[index] = original
        } else {
            copy.events.append(original)
        }
        for index in copy.transactions.indices where copy.transactions[index].eventLink == nil {
            copy.transactions[index].eventLink = links[copy.transactions[index].id]
        }
        commit(copy, materialize: false)
        showToast("되돌렸어요", systemImage: "arrow.uturn.backward")
    }

    private func restorePaymentMethod(_ method: PaymentMethod) {
        var copy = data
        if !copy.paymentMethods.contains(where: { $0.id == method.id }) {
            copy.paymentMethods.append(method)
        }
        commit(copy, materialize: false)
        showToast("되돌렸어요", systemImage: "arrow.uturn.backward")
    }

    private func restoreCategory(_ category: LedgerCategory) {
        var copy = data
        if !copy.categories.contains(where: { $0.id == category.id }) {
            copy.categories.append(category)
        }
        commit(copy, materialize: false)
        showToast("되돌렸어요", systemImage: "arrow.uturn.backward")
    }

    private func restoreRule(_ rule: RecurringRule, linkedTransactions: [TransactionRecord]) {
        var copy = data
        if !copy.recurringRules.contains(where: { $0.id == rule.id }) {
            copy.recurringRules.append(rule)
        }
        for original in linkedTransactions {
            if let index = copy.transactions.firstIndex(where: { $0.id == original.id }) {
                copy.transactions[index] = original
            } else {
                copy.transactions.append(original)
            }
        }
        commit(copy)
        showToast("되돌렸어요", systemImage: "arrow.uturn.backward")
    }

    private func restoreSkip(ruleID: UUID, month: MonthKey, removeSkip: Bool, transactions: [TransactionRecord]) {
        var copy = data
        if removeSkip, let index = copy.recurringRules.firstIndex(where: { $0.id == ruleID }) {
            copy.recurringRules[index].skippedMonths.remove(month)
        }
        for original in transactions where !copy.transactions.contains(where: { $0.id == original.id }) {
            copy.transactions.append(original)
        }
        commit(copy)
        showToast("되돌렸어요", systemImage: "arrow.uturn.backward")
    }

    /// 다른 데이터로 통째로 바꾼다. 앞의 데이터에서 남긴 영수증은 버리고 새로 주지도 않는다
    private func replaceEverything(with other: AppData) {
        if sideEffectsEnabled { DuckMealStore(directory: fileStore.directoryURL).save(nil) }
        isPuttingBack = true
        commit(other)
        isPuttingBack = false
    }

    private func replaceAll(with previous: AppData, message: String) {
        commit(previous)
        showToast(message, systemImage: "arrow.uturn.backward")
    }

    // MARK: - Private: budget alert

    /// 이번 달 지출이 처음으로 80% / 100% 를 넘으면 토스트를 띄우고 그 단계를 기억한다.
    private func checkBudgetAlert() {
        guard let alert = takeBudgetAlert() else { return }
        priorityToastUntil = nil
        presentToast(Toast(message: alert.message, systemImage: alert.symbol), seconds: 4.5)
        priorityToastUntil = Date().addingTimeInterval(1.5)
    }

    /// 예산 알림 단계가 올라갔으면 그 단계를 기억하고 보여 줄 문구를 돌려준다 (토스트는 띄우지 않는다).
    /// 되돌리기 토스트와 함께 알려야 할 때 쓴다.
    private func takeBudgetAlert() -> (message: String, symbol: String)? {
        guard data.settings.showsBudgetAlerts else { return nil }
        let month = currentMonth
        let status = budgetStatus(for: month)
        guard status.hasBudget else { return nil }
        let level = AppStore.budgetAlertLevel(spent: status.spent, budget: status.budget)
        let key = month.description
        let previousLevel = data.settings.budgetAlertMarks[key] ?? 0
        guard level > previousLevel else { return nil }

        var copy = data
        copy.settings.budgetAlertMarks[key] = level
        commit(copy, materialize: false)

        if level >= 100 {
            let message = status.spent > status.budget ? "이번 달 예산을 넘었어요" : "이번 달 예산을 다 썼어요"
            return (message, "exclamationmark.triangle.fill")
        }
        return ("이번 달 예산의 80%를 썼어요", "exclamationmark.circle.fill")
    }

    /// 예산 알림 단계: 100 (다 씀), 80, 0
    static func budgetAlertLevel(spent: Won, budget: Won) -> Int {
        guard budget > 0 else { return 0 }
        if spent >= budget { return 100 }
        let spentTimesTen = spent * 10
        let budgetTimesEight = budget * 8
        if spentTimesTen >= budgetTimesEight { return 80 }
        return 0
    }

    /// 예산을 바꾼 뒤 이번 달 알림 단계를 지금 사용률에 맞게 낮춘다 (다시 넘으면 다시 알려 준다).
    private func normalizeBudgetMarks(in target: inout AppData) {
        let month = currentMonth
        let key = month.description
        guard let mark = target.settings.budgetAlertMarks[key] else { return }
        let ledger = LedgerCalculator.ledger(for: month, data: target, today: now, calendar: calendar)
        let level = AppStore.budgetAlertLevel(spent: ledger.expenseTotal, budget: target.settings.budget(for: month))
        if level < mark {
            target.settings.budgetAlertMarks[key] = level > 0 ? level : nil
        }
    }

    // MARK: - Private: helpers

    private func presentToast(_ newToast: Toast, seconds: Double) {
        toast = newToast
        toastTask?.cancel()
        let id = newToast.id
        let nanoseconds = UInt64(seconds * 1_000_000_000)
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled else { return }
            self?.dismissToast(id: id)
        }
    }

    private func affects(_ record: TransactionRecord, month: MonthKey) -> Bool {
        if record.isInstallment {
            return InstallmentCalculator.portion(for: record, in: month, calendar: calendar) != nil
        }
        return MonthKey(date: record.date, calendar: calendar) == month
    }

    private func sanitized(_ transaction: TransactionRecord) -> TransactionRecord {
        var record = transaction
        record.amount = max(0, record.amount)
        record.title = record.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if record.kind == .income {
            record.installment = nil
            record.eventLink = nil
        }
        if var installment = record.installment {
            if installment.months < Installment.monthsRange.lowerBound {
                record.installment = nil
            } else {
                installment.months = min(installment.months, Installment.monthsRange.upperBound)
                installment.totalFee = max(0, installment.totalFee)
                record.installment = installment
            }
        }
        record.updatedAt = Date()
        return record
    }

    private func sanitized(_ rule: RecurringRule) -> RecurringRule {
        var updated = rule
        updated.title = updated.title.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.amount = max(0, updated.amount)
        updated.dayOfMonth = min(max(updated.dayOfMonth, 1), 31)
        if let end = updated.endMonth, end < updated.startMonth {
            updated.endMonth = updated.startMonth
        }
        return updated
    }

    /// 하루 종일이면 0시로 맞추고, 끝이 시작보다 앞서지 않게, 반복이 아니면 반복 정보를 비운다.
    private func normalizedEvent(_ event: CalendarEvent) -> CalendarEvent {
        var updated = event
        if updated.isAllDay {
            updated.start = calendar.startOfDay(for: updated.start)
            updated.end = calendar.startOfDay(for: updated.end)
        }
        if updated.end < updated.start {
            updated.end = updated.start
        }
        if updated.isRepeating {
            if let repeatEnd = updated.repeatEnd {
                let startDay = DayKey(date: updated.start, calendar: calendar)
                if DayKey(date: repeatEnd, calendar: calendar) < startDay {
                    updated.repeatEnd = startDay.date(calendar: calendar)
                }
            }
        } else {
            updated.repeatEnd = nil
            updated.excludedDays = []
        }
        return updated
    }

    /// day 를 덮는 회차의 시작일. 여러 날 일정의 둘째 날 이후를 넘겨도 그 회차의 시작일을 돌려준다.
    /// 그 날을 덮는 회차가 없으면 day 그대로.
    private func occurrenceStartDay(of event: CalendarEvent, covering day: DayKey) -> DayKey {
        guard event.isRepeating else { return day }
        let from = day.date(calendar: calendar)
        let to = day.adding(days: 1, calendar: calendar).date(calendar: calendar)
        let startDays = EventExpander.occurrences(of: event, from: from, to: to, calendar: calendar)
            .map { EventExpander.firstDay(of: $0, calendar: calendar) }
        if startDays.contains(day) { return day }
        return startDays.last ?? day
    }

    /// 반복 일정에 보이는 회차가 하나라도 남아 있는지 (반복 종료일이 없으면 항상 true)
    private func hasAnyOccurrence(_ event: CalendarEvent) -> Bool {
        guard event.isRepeating, let repeatEnd = event.repeatEnd else { return true }
        let from = DayKey(date: event.start, calendar: calendar).date(calendar: calendar)
        let to = DayKey(date: repeatEnd, calendar: calendar).adding(days: 1, calendar: calendar).date(calendar: calendar)
        guard from < to else { return false }
        return !EventExpander.occurrences(of: event, from: from, to: to, calendar: calendar).isEmpty
    }

    /// 카드 순서를 ordered 순서대로 (보관한 카드는 그 뒤, 현금은 항상 0)
    private func applyCardOrder(_ ordered: [PaymentMethod]) {
        var orderByID: [UUID: Int] = [:]
        var order = 1
        for method in ordered {
            orderByID[method.id] = order
            order += 1
        }
        for method in archivedPaymentMethods where !method.isCash && orderByID[method.id] == nil {
            orderByID[method.id] = order
            order += 1
        }
        var copy = data
        for index in copy.paymentMethods.indices {
            if copy.paymentMethods[index].isCash {
                copy.paymentMethods[index].sortOrder = 0
            } else if let newOrder = orderByID[copy.paymentMethods[index].id] {
                copy.paymentMethods[index].sortOrder = newOrder
            }
        }
        commit(copy, materialize: false)
    }

    /// 내역 넣기/바꾸기. 반복 규칙과 연결된 내역이면 같은 (규칙, 달) 의 다른 내역(자동 기록)을 지운다.
    private static func upsert(_ record: TransactionRecord, into target: inout AppData) {
        if let ruleID = record.recurringRuleID, let month = record.recurringMonth {
            let recordID = record.id
            target.transactions.removeAll { $0.id != recordID && $0.recurringRuleID == ruleID && $0.recurringMonth == month }
        }
        if let index = target.transactions.firstIndex(where: { $0.id == record.id }) {
            target.transactions[index] = record
        } else {
            target.transactions.append(record)
        }
    }

    /// 현금 먼저, 그다음 sortOrder, 만든 순서, 이름
    private static func sortedMethods(_ methods: [PaymentMethod]) -> [PaymentMethod] {
        methods.sorted { lhs, rhs in
            if lhs.isCash != rhs.isCash { return lhs.isCash }
            if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
            if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
            return lhs.name < rhs.name
        }
    }

    /// List.onMove 와 같은 규칙으로 순서를 바꾼 배열 (SwiftUI 없이)
    static func moved<Element>(_ items: [Element], fromOffsets source: IndexSet, toOffset destination: Int) -> [Element] {
        var moving: [Element] = []
        var remaining: [Element] = []
        for (index, item) in items.enumerated() {
            if source.contains(index) {
                moving.append(item)
            } else {
                remaining.append(item)
            }
        }
        var removedBefore = 0
        for index in source where index < destination {
            removedBefore += 1
        }
        let insertIndex = min(max(destination - removedBefore, 0), remaining.count)
        remaining.insert(contentsOf: moving, at: insertIndex)
        return remaining
    }
}
