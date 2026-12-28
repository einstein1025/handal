import Foundation

/// 일정·카드·카테고리에 쓰는 색 이름. 실제 SwiftUI 색은 Shared/Design/PaletteColor+Style.swift 에 있다.
enum PaletteColor: String, Codable, CaseIterable, Identifiable, Sendable {
    case blue, indigo, purple, pink, red, orange, yellow, green, mint, teal, cyan, brown, gray

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .blue: return "파랑"
        case .indigo: return "남색"
        case .purple: return "보라"
        case .pink: return "분홍"
        case .red: return "빨강"
        case .orange: return "주황"
        case .yellow: return "노랑"
        case .green: return "초록"
        case .mint: return "민트"
        case .teal: return "청록"
        case .cyan: return "하늘"
        case .brown: return "갈색"
        case .gray: return "회색"
        }
    }
}

/// 앱 화면 모드 (설정 > 화면). 위젯은 늘 아이폰 설정을 따른다.
enum AppAppearance: String, Codable, CaseIterable, Identifiable, Sendable {
    case light, dark, system

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .light: return "밝게"
        case .dark: return "어둡게"
        // 아이폰 설정 앱의 이름과 같다. 길면 설정 줄에서 값이 아랫줄로 밀린다
        case .system: return "자동"
        }
    }
}

/// 달력 보기 방식 (아이폰 캘린더의 세부사항 · 겹쳐보기 · 목록과 같은 셋)
enum CalendarStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    /// 칸마다 일정 이름과 금액
    case detail
    /// 칸마다 일정 색 막대만. 아래 하루 내용이 넓어진다
    case stack
    /// 날짜별로 늘어놓기
    case list

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .detail: return "상세형"
        case .stack: return "스택형"
        case .list: return "목록"
        }
    }

    var systemImage: String {
        switch self {
        case .detail: return "rectangle.grid.1x2"
        case .stack: return "square.stack.3d.up"
        case .list: return "list.bullet"
        }
    }
}

/// 지출 / 수입
enum TransactionKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case expense
    case income

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .expense: return "지출"
        case .income: return "수입"
        }
    }

    /// 매달 같은 날 자동으로 기록되는 항목(RecurringRule)의 이름: "고정 지출" / "고정 수입"
    var fixedName: String {
        "고정 " + displayName
    }

    /// "고정 지출로" / "고정 수입으로" ('지출'은 받침이 ㄹ이라 '로', '수입'은 '으로')
    var fixedNameWithRo: String {
        switch self {
        case .expense: return fixedName + "로"
        case .income: return fixedName + "으로"
        }
    }

    /// 목록에서 금액 앞에 붙는 부호
    var sign: String {
        switch self {
        case .expense: return "-"
        case .income: return "+"
        }
    }
}

/// 결제수단 종류
enum PaymentKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case cash
    case credit
    case debit

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .cash: return "현금"
        case .credit: return "신용카드"
        case .debit: return "체크카드"
        }
    }

    /// 태그 등 좁은 곳에 쓰는 짧은 이름
    var shortName: String {
        switch self {
        case .cash: return "현금"
        case .credit: return "신용"
        case .debit: return "체크"
        }
    }

    var systemImage: String {
        switch self {
        case .cash: return "banknote.fill"
        case .credit: return "creditcard.fill"
        case .debit: return "creditcard"
        }
    }

    var isCard: Bool { self != .cash }
}

/// 일정 반복 규칙
enum EventRepeat: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case daily
    case weekly
    case biweekly
    case monthly
    case yearly

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .none: return "반복 안 함"
        case .daily: return "매일"
        case .weekly: return "매주"
        case .biweekly: return "2주마다"
        case .monthly: return "매월"
        case .yearly: return "매년"
        }
    }
}

/// 일정 알림 시점
enum EventAlert: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case atTime
    case minutes10
    case minutes30
    case hour1
    case day1

    var id: String { rawValue }

    /// 하루 종일 일정은 "당일 오전 9시 / 전날 오전 9시"만 고를 수 있다.
    static func options(isAllDay: Bool) -> [EventAlert] {
        isAllDay ? [.none, .atTime, .day1] : allCases
    }

    func displayName(isAllDay: Bool) -> String {
        switch self {
        case .none: return "없음"
        case .atTime: return isAllDay ? "당일 오전 9시" : "일정 시작 시간"
        case .minutes10: return "10분 전"
        case .minutes30: return "30분 전"
        case .hour1: return "1시간 전"
        case .day1: return isAllDay ? "전날 오전 9시" : "하루 전"
        }
    }

    /// 실제 알림 시각. 알림이 없거나 계산할 수 없으면 nil.
    func fireDate(forOccurrenceStart start: Date, isAllDay: Bool, calendar: Calendar = .app) -> Date? {
        if isAllDay {
            switch self {
            case .none:
                return nil
            case .atTime, .minutes10, .minutes30, .hour1:
                return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: start)
            case .day1:
                guard let previousDay = calendar.date(byAdding: .day, value: -1, to: start) else { return nil }
                return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: previousDay)
            }
        }
        switch self {
        case .none: return nil
        case .atTime: return start
        case .minutes10: return start.addingTimeInterval(-10 * 60)
        case .minutes30: return start.addingTimeInterval(-30 * 60)
        case .hour1: return start.addingTimeInterval(-60 * 60)
        case .day1: return start.addingTimeInterval(-24 * 60 * 60)
        }
    }
}
