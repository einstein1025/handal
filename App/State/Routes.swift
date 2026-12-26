import Foundation

/// 하단 탭
enum AppTab: String, Hashable, CaseIterable, Identifiable {
    case calendar
    case ledger
    case manage

    var id: String { rawValue }

    var title: String {
        switch self {
        case .calendar: return "캘린더"
        case .ledger: return "가계부"
        case .manage: return "설정"
        }
    }

    var systemImage: String {
        switch self {
        case .calendar: return "calendar"
        case .ledger: return "wonsign.circle"
        case .manage: return "gearshape"
        }
    }
}

/// + 버튼으로 추가할 수 있는 것
enum QuickAddKind: String, Hashable, CaseIterable, Identifiable {
    /// 한 줄로 적으면 알아서 나눠 적는 빠른 입력
    case quick
    case expense
    case income
    case event

    var id: String { rawValue }

    var title: String {
        switch self {
        case .quick: return "빠른 입력"
        case .expense: return "지출"
        case .income: return "수입"
        case .event: return "일정"
        }
    }

    var systemImage: String {
        switch self {
        case .quick: return "square.and.pencil"
        case .expense: return "creditcard"
        case .income: return "banknote"
        case .event: return "calendar.badge.plus"
        }
    }
}

/// 지출/수입 편집 화면을 여는 방식
enum TransactionEditorMode: Hashable {
    /// 새로 기록 (기본 날짜 지정)
    case create(kind: TransactionKind, date: Date)
    /// 저장된 기록 수정
    case edit(id: UUID)
    /// 저장된 기록을 복사해서 새로 기록 (날짜는 오늘)
    case duplicate(id: UUID)
}

/// 일정 편집 화면을 여는 방식
enum EventEditorMode: Hashable {
    case create(date: Date)
    /// 반복 일정이면 occurrenceStart 에 선택한 회차의 시작 시각을 넣는다.
    case edit(id: UUID, occurrenceStart: Date?)
}

/// 반복 내역(고정지출/고정수입) 편집 화면을 여는 방식
enum RecurringEditorMode: Hashable {
    case create(kind: TransactionKind)
    case edit(id: UUID)
}

/// 반복 일정을 수정·삭제할 때 적용 범위
enum EventEditScope: String, Hashable, CaseIterable {
    /// 이 일정만
    case thisOccurrence
    /// 이후 모든 일정
    case thisAndFollowing
    /// 모든 일정
    case all

    var title: String {
        switch self {
        case .thisOccurrence: return "이 일정만"
        case .thisAndFollowing: return "이후 모든 일정"
        case .all: return "모든 일정"
        }
    }
}

/// RootView 에서 띄우는 시트
enum AppSheet: Identifiable, Hashable {
    case transaction(TransactionEditorMode)
    /// 빠른 입력. date 는 날짜를 안 적은 줄에 쓸 날
    case quickEntry(date: Date)
    case event(EventEditorMode)
    case recurring(RecurringEditorMode)
    case day(DayKey)
    /// 가계부에서 카드를 눌렀을 때의 카드 창
    case paymentMethod(id: UUID, month: MonthKey)
    /// 구독과 고정 지출이 언제 나가는지 보는 달력
    case subscriptions(month: MonthKey)
    case search

    var id: String {
        switch self {
        case .transaction(let mode): return "transaction-\(mode)"
        case .quickEntry(let date): return "quick-\(date.timeIntervalSince1970)"
        case .event(let mode): return "event-\(mode)"
        case .recurring(let mode): return "recurring-\(mode)"
        case .day(let day): return "day-\(day.description)"
        case .paymentMethod(let id, let month): return "payment-\(id.uuidString)-\(month.description)"
        case .subscriptions(let month): return "subscriptions-\(month.description)"
        case .search: return "search"
        }
    }
}
