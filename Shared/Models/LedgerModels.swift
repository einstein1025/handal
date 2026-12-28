import Foundation

// MARK: - PaymentMethod

/// 결제수단 (현금 / 신용카드 / 체크카드). 카드는 사용자가 이름을 붙여 여러 개 만들 수 있다.
struct PaymentMethod: Identifiable, Hashable, Sendable {
    /// 기본으로 들어 있는 "현금"의 고정 ID
    static let cashID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

    var id: UUID = UUID()
    var name: String
    var kind: PaymentKind
    var color: PaletteColor = .blue
    /// 카드 앞면 그림. 화면에는 `shownArt` 를 쓴다 (nil 이면 단색).
    var art: CardArt? = nil
    /// 카드 끝 4자리 (선택). 없으면 빈 문자열.
    var lastDigits: String = ""
    /// 전월 실적 목표 금액 (카드만, 선택)
    var monthlyTarget: Won? = nil
    var memo: String = ""
    /// 보관함으로 옮긴 카드: 새 기록에서는 숨기지만 지난 내역에는 그대로 보인다.
    var isArchived: Bool = false
    var sortOrder: Int = 0
    var createdAt: Date = Date()

    var isCash: Bool { kind == .cash }
}

extension PaymentMethod: Codable {
    enum CodingKeys: String, CodingKey {
        case id, name, kind, color, art, lastDigits, monthlyTarget, memo, isArchived, sortOrder, createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = c.value(.name, default: "")
        kind = c.value(.kind, default: PaymentKind.credit)
        color = c.value(.color, default: PaletteColor.blue)
        art = c.value(.art, default: nil)
        lastDigits = c.value(.lastDigits, default: "")
        monthlyTarget = c.value(.monthlyTarget, default: nil)
        memo = c.value(.memo, default: "")
        isArchived = c.value(.isArchived, default: false)
        sortOrder = c.value(.sortOrder, default: 0)
        createdAt = c.value(.createdAt, default: Date())
    }
}

// MARK: - LedgerCategory

/// 지출/수입 카테고리
struct LedgerCategory: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var kind: TransactionKind
    var name: String
    /// SF Symbol 이름
    var symbol: String
    var color: PaletteColor
    var sortOrder: Int = 0
    var isArchived: Bool = false
}

extension LedgerCategory: Codable {
    enum CodingKeys: String, CodingKey {
        case id, kind, name, symbol, color, sortOrder, isArchived
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        kind = c.value(.kind, default: TransactionKind.expense)
        name = c.value(.name, default: "")
        symbol = c.value(.symbol, default: "ellipsis.circle.fill")
        color = c.value(.color, default: PaletteColor.gray)
        sortOrder = c.value(.sortOrder, default: 0)
        isArchived = c.value(.isArchived, default: false)
    }
}

// MARK: - Installment

/// 할부 정보. TransactionRecord.amount 는 할부 전체(원금) 금액이다.
struct Installment: Hashable, Sendable {
    /// 할부 개월 수 (2...36)
    var months: Int
    var isInterestFree: Bool = true
    /// 유이자 할부일 때 수수료 총액. 무이자면 0.
    var totalFee: Won = 0
    /// 중도 상환한 달. 이 달 회차에 남은 금액을 모두 더하고, 이후 회차는 없다.
    var paidOffMonth: MonthKey? = nil

    static let presetMonths: [Int] = [2, 3, 4, 5, 6, 10, 12]
    static let monthsRange: ClosedRange<Int> = 2...36
}

extension Installment: Codable {
    enum CodingKeys: String, CodingKey {
        case months, isInterestFree, totalFee, paidOffMonth
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        months = c.value(.months, default: 2)
        isInterestFree = c.value(.isInterestFree, default: true)
        totalFee = c.value(.totalFee, default: 0)
        paidOffMonth = c.value(.paidOffMonth, default: nil)
    }
}

// MARK: - Transaction

/// 저장되는 지출/수입 한 건.
/// - 할부: `installment != nil && installment.months >= 2` 이면 amount 는 전체 금액이고,
///   월별 금액은 InstallmentCalculator 로 계산한다.
/// - 반복 내역에서 자동 기록된 건: `recurringRuleID`, `recurringMonth` 가 채워져 있다.
struct TransactionRecord: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var kind: TransactionKind
    /// 양수. 할부면 전체 금액(원금).
    var amount: Won
    /// 내용 (비어 있으면 화면에서 카테고리 이름을 보여준다)
    var title: String = ""
    var date: Date
    var categoryID: UUID? = nil
    /// 지출일 때만 사용
    var paymentMethodID: UUID? = nil
    var installment: Installment? = nil
    var recurringRuleID: UUID? = nil
    var recurringMonth: MonthKey? = nil
    var note: String = ""
    /// 이 지출을 쓴 일정 (없으면 nil)
    var eventLink: EventLink? = nil
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    var isInstallment: Bool {
        guard kind == .expense, let installment else { return false }
        return installment.months >= 2
    }
}

extension TransactionRecord: Codable {
    enum CodingKeys: String, CodingKey {
        case id, kind, amount, title, date, categoryID, paymentMethodID, installment
        case recurringRuleID, recurringMonth, note, eventLink, createdAt, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        kind = c.value(.kind, default: TransactionKind.expense)
        amount = c.value(.amount, default: 0)
        title = c.value(.title, default: "")
        date = c.value(.date, default: Date())
        categoryID = c.value(.categoryID, default: nil)
        paymentMethodID = c.value(.paymentMethodID, default: nil)
        installment = c.value(.installment, default: nil)
        recurringRuleID = c.value(.recurringRuleID, default: nil)
        recurringMonth = c.value(.recurringMonth, default: nil)
        note = c.value(.note, default: "")
        eventLink = c.value(.eventLink, default: nil)
        createdAt = c.value(.createdAt, default: Date())
        updatedAt = c.value(.updatedAt, default: Date())
    }
}

// MARK: - RecurringRule

/// 매달 반복되는 지출/수입 (고정 지출: 구독료·통신비, 고정 수입: 월급·용돈).
/// 화면에서는 둘을 함께 "고정 지출·수입"(`groupName`), 하나만 말할 때는 `kind.fixedName` 으로 부른다.
struct RecurringRule: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var kind: TransactionKind
    var title: String
    var amount: Won
    var categoryID: UUID? = nil
    var paymentMethodID: UUID? = nil
    /// 매달 며칠 (1...31). 그 달에 없는 날이면 말일로 맞춘다.
    var dayOfMonth: Int
    /// 이 달부터 반영
    var startMonth: MonthKey
    /// 이 달까지 반영 (없으면 계속)
    var endMonth: MonthKey? = nil
    /// false 면 일시 중지
    var isActive: Bool = true
    /// 사용자가 지운 달 (다시 만들지 않는다)
    var skippedMonths: Set<MonthKey> = []
    /// 결제·입금 하루 전 알림
    var remindDayBefore: Bool = true
    var note: String = ""
    var createdAt: Date = Date()

    /// 화면에서 지출·수입을 함께 부르는 이름 (하나만 말할 때는 `kind.fixedName`)
    static let groupName = "고정 지출·수입"
}

extension RecurringRule: Codable {
    enum CodingKeys: String, CodingKey {
        case id, kind, title, amount, categoryID, paymentMethodID, dayOfMonth, startMonth, endMonth
        case isActive, skippedMonths, remindDayBefore, note, createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        kind = c.value(.kind, default: TransactionKind.expense)
        title = c.value(.title, default: "")
        amount = c.value(.amount, default: 0)
        categoryID = c.value(.categoryID, default: nil)
        paymentMethodID = c.value(.paymentMethodID, default: nil)
        dayOfMonth = c.value(.dayOfMonth, default: 1)
        startMonth = c.value(.startMonth, default: MonthKey.current())
        endMonth = c.value(.endMonth, default: nil)
        isActive = c.value(.isActive, default: true)
        skippedMonths = c.value(.skippedMonths, default: [])
        remindDayBefore = c.value(.remindDayBefore, default: true)
        note = c.value(.note, default: "")
        createdAt = c.value(.createdAt, default: Date())
    }
}

// MARK: - LedgerEntry (계산 결과)

/// 가계부 화면의 한 줄. 저장되는 값이 아니라 LedgerCalculator 가 만든다.
/// - 일반 지출/수입, 할부의 이번 달 회차, 반복 내역(기록된 것 또는 아직 계산만 된 것)을 한 형태로 다룬다.
struct LedgerEntry: Identifiable, Hashable, Sendable {
    enum Origin: String, Hashable, Sendable {
        /// 사용자가 직접 기록한 지출/수입
        case manual
        /// 할부 구매의 한 회차
        case installment
        /// 반복 내역 (자동 기록됨 또는 예정)
        case recurring
    }

    /// 안정적인 ID: "t-<uuid>", "i-<uuid>-<회차>", "r-<규칙uuid>-<yyyy-MM>"
    var id: String
    var origin: Origin
    var kind: TransactionKind
    /// 이 달에 반영되는 금액 (할부면 해당 회차 금액)
    var amount: Won
    var title: String
    var date: Date
    var day: DayKey
    var categoryID: UUID?
    var paymentMethodID: UUID?
    var note: String
    /// 원본 TransactionRecord (할부면 구매 건). 계산만 된 반복 항목이면 nil.
    var transactionID: UUID?
    /// 반복 내역에서 왔으면 규칙 ID
    var recurringRuleID: UUID?
    /// 할부 회차 (1부터)
    var installmentRound: Int?
    var installmentTotal: Int?
    /// 오늘 이후 날짜 → 예정 (지출 합계에 넣지 않는다)
    var isPending: Bool
    /// 저장된 TransactionRecord 없이 계산된 항목 (반복 내역 중 아직 기록되지 않은 것)
    var isVirtual: Bool
}

// MARK: - Holiday

/// 공휴일 (계산 결과)
struct Holiday: Identifiable, Hashable, Sendable {
    var day: DayKey
    var name: String
    /// 대체공휴일 여부
    var isSubstitute: Bool

    var id: String { "\(day.description)-\(name)" }
}
