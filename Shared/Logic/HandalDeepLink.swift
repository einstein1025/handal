import Foundation

/// 앱 딥링크 (scheme "handal"). 위젯과 알림이 만들고, 앱의 AppRouter.handle(url:) 이 처리한다.
///
/// - `handal://add/expense`, `handal://add/income`, `handal://add/event`
/// - `handal://add/quick` (빠른 입력)
/// - `handal://day/2026-12-04`
/// - `handal://calendar`
/// - `handal://ledger`, `handal://ledger/2026-12`
/// - `handal://search`
enum HandalDeepLink: Hashable, Sendable {
    case addExpense
    case addIncome
    case addEvent
    case quickEntry
    case day(DayKey)
    case calendar
    /// nil = 이번 달
    case ledger(MonthKey?)
    case search

    static let scheme = "handal"

    /// 링크 주소
    var url: URL {
        URL(string: urlString) ?? HandalDeepLink.fallbackURL
    }

    var urlString: String {
        let prefix = "\(HandalDeepLink.scheme)://"
        switch self {
        case .addExpense: return prefix + "add/expense"
        case .addIncome: return prefix + "add/income"
        case .addEvent: return prefix + "add/event"
        case .quickEntry: return prefix + "add/quick"
        case .day(let day): return prefix + "day/" + day.description
        case .calendar: return prefix + "calendar"
        case .ledger(let month):
            if let month {
                return prefix + "ledger/" + month.description
            }
            return prefix + "ledger"
        case .search: return prefix + "search"
        }
    }

    /// 주소를 해석한다. 모르는 주소면 nil.
    init?(url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == HandalDeepLink.scheme,
              let host = components.host?.lowercased() else { return nil }
        let parts = components.path.split(separator: "/").map { String($0) }
        let firstPart = parts.first?.lowercased() ?? ""

        switch host {
        case "add":
            switch firstPart {
            case "expense": self = .addExpense
            case "income": self = .addIncome
            case "event": self = .addEvent
            case "quick": self = .quickEntry
            default: return nil
            }
        case "day":
            // "2026-02-31" 처럼 그 달에 없는 날은 거절한다 (DayKey(string:) 은 1...31 만 본다)
            guard let value = parts.first, let day = DayKey(string: value),
                  day.day <= day.monthKey.numberOfDays() else { return nil }
            self = .day(day)
        case "calendar":
            self = .calendar
        case "ledger":
            if let value = parts.first {
                guard let month = MonthKey(string: value) else { return nil }
                self = .ledger(month)
            } else {
                self = .ledger(nil)
            }
        case "search":
            self = .search
        default:
            return nil
        }
    }

    private static let fallbackURL: URL = URL(string: "handal://calendar") ?? URL(fileURLWithPath: "/")
}
