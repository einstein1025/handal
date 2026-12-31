import Foundation

/// 사용자 설정. 앱과 위젯이 함께 읽는다.
struct AppSettings: Hashable, Sendable {
    /// 매달 기본 예산 (0 = 예산 없음)
    var defaultMonthlyBudget: Won = 0
    /// 특정 달만 다른 예산. 키는 MonthKey.description ("2026-12")
    var budgetOverrides: [String: Won] = [:]
    /// 화면 모드. 기본은 밝게 (사용자 요청 2026-12-23)
    var appearance: AppAppearance = .light
    var weekStartsOnMonday: Bool = false
    var showAmountsInCalendar: Bool = true
    var showHolidays: Bool = true
    /// 캘린더 탭의 "일정명 표시". 끄면 일정이 날짜 아래 색 점으로만 보인다 (사용자가 만든 그림, 2026-12-31)
    var showEventNamesInCalendar: Bool = false
    /// 캘린더 탭의 보기 방식
    var calendarStyle: CalendarStyle = .detail
    var appLockEnabled: Bool = false
    var hideAmountsInWidgets: Bool = false
    /// 알림 받기 (전체 스위치). 끄면 아래 알림이 모두 멈추고, 다시 켜면 각 설정대로 돌아온다.
    var notificationsEnabled: Bool = true
    /// 일정 알림 (각 일정에 정해 둔 알림을 보낼지)
    var eventAlertsEnabled: Bool = true
    var budgetAlertsEnabled: Bool = true
    var recurringRemindersEnabled: Bool = true
    /// 새 일정을 만들 때 기본 알림
    var defaultEventAlert: EventAlert = .none
    var hasCompletedOnboarding: Bool = false
    /// 예전 버전의 파란 일정에 색을 나눠 줬는지 (`EventColorRotation.spreadBlue`, 한 번만). 새로 시작하면 나눌 것이 없다.
    var hasSpreadEventColors: Bool = true
    /// 예전 버전이 카드에 나눠 준 무늬를 단색으로 바꿨는지 (`CardArt.makePlain`, 한 번만). 새로 시작하면 바꿀 것이 없다.
    var hasPlainCards: Bool = true
    /// 예산 알림을 이미 보낸 단계 (키: "2026-12", 값: 80 또는 100)
    var budgetAlertMarks: [String: Int] = [:]

    /// 일정 알림을 실제로 보내는지 (전체 알림과 일정 알림이 모두 켜져 있을 때)
    var sendsEventAlerts: Bool {
        notificationsEnabled && eventAlertsEnabled
    }

    /// 반복 결제 전날 알림을 실제로 보내는지
    var sendsRecurringReminders: Bool {
        notificationsEnabled && recurringRemindersEnabled
    }

    /// 예산 80%·100% 알림을 실제로 보여 주는지
    var showsBudgetAlerts: Bool {
        notificationsEnabled && budgetAlertsEnabled
    }

    /// 그 달의 예산 (따로 정한 값이 있으면 그 값, 없으면 기본 예산)
    func budget(for month: MonthKey) -> Won {
        budgetOverrides[month.description] ?? defaultMonthlyBudget
    }

    func hasOverride(for month: MonthKey) -> Bool {
        budgetOverrides[month.description] != nil
    }

    /// nil 이면 그 달만 따로 정한 예산을 지운다.
    mutating func setBudget(_ amount: Won?, for month: MonthKey) {
        budgetOverrides[month.description] = amount
    }
}

extension AppSettings: Codable {
    enum CodingKeys: String, CodingKey {
        case defaultMonthlyBudget, budgetOverrides, weekStartsOnMonday, showAmountsInCalendar
        case showHolidays, appLockEnabled, hideAmountsInWidgets, budgetAlertsEnabled
        case recurringRemindersEnabled, defaultEventAlert, hasCompletedOnboarding, budgetAlertMarks
        case notificationsEnabled, eventAlertsEnabled, appearance, calendarStyle, hasSpreadEventColors, hasPlainCards
        case showEventNamesInCalendar
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppSettings()
        defaultMonthlyBudget = c.value(.defaultMonthlyBudget, default: defaults.defaultMonthlyBudget)
        budgetOverrides = c.value(.budgetOverrides, default: defaults.budgetOverrides)
        appearance = c.value(.appearance, default: defaults.appearance)
        weekStartsOnMonday = c.value(.weekStartsOnMonday, default: defaults.weekStartsOnMonday)
        showAmountsInCalendar = c.value(.showAmountsInCalendar, default: defaults.showAmountsInCalendar)
        showHolidays = c.value(.showHolidays, default: defaults.showHolidays)
        showEventNamesInCalendar = c.value(.showEventNamesInCalendar, default: defaults.showEventNamesInCalendar)
        calendarStyle = c.value(.calendarStyle, default: defaults.calendarStyle)
        appLockEnabled = c.value(.appLockEnabled, default: defaults.appLockEnabled)
        hideAmountsInWidgets = c.value(.hideAmountsInWidgets, default: defaults.hideAmountsInWidgets)
        // 예전 파일에는 없는 값이라 켜진 상태로 시작한다
        notificationsEnabled = c.value(.notificationsEnabled, default: defaults.notificationsEnabled)
        eventAlertsEnabled = c.value(.eventAlertsEnabled, default: defaults.eventAlertsEnabled)
        budgetAlertsEnabled = c.value(.budgetAlertsEnabled, default: defaults.budgetAlertsEnabled)
        recurringRemindersEnabled = c.value(.recurringRemindersEnabled, default: defaults.recurringRemindersEnabled)
        defaultEventAlert = c.value(.defaultEventAlert, default: defaults.defaultEventAlert)
        hasCompletedOnboarding = c.value(.hasCompletedOnboarding, default: defaults.hasCompletedOnboarding)
        // 이 값이 없는 파일은 예전 버전에서 만든 것이다
        hasSpreadEventColors = c.value(.hasSpreadEventColors, default: false)
        hasPlainCards = c.value(.hasPlainCards, default: false)
        budgetAlertMarks = c.value(.budgetAlertMarks, default: defaults.budgetAlertMarks)
    }
}

/// 앱의 모든 데이터. JSON 파일 하나로 저장되고 위젯과 공유한다.
struct AppData: Hashable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int = AppData.currentSchemaVersion
    var transactions: [TransactionRecord] = []
    var events: [CalendarEvent] = []
    var paymentMethods: [PaymentMethod] = []
    var categories: [LedgerCategory] = []
    var recurringRules: [RecurringRule] = []
    var settings: AppSettings = AppSettings()
}

extension AppData: Codable {
    enum CodingKeys: String, CodingKey {
        case schemaVersion, transactions, events, paymentMethods, categories, recurringRules, settings
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = c.value(.schemaVersion, default: AppData.currentSchemaVersion)
        // 항목 하나가 깨져도 나머지는 살린다.
        transactions = c.lossyArray(.transactions, of: TransactionRecord.self)
        events = c.lossyArray(.events, of: CalendarEvent.self)
        paymentMethods = c.lossyArray(.paymentMethods, of: PaymentMethod.self)
        categories = c.lossyArray(.categories, of: LedgerCategory.self)
        recurringRules = c.lossyArray(.recurringRules, of: RecurringRule.self)
        settings = c.value(.settings, default: AppSettings())
    }
}
