import SwiftUI

/// 가계부 한 줄: 아이콘(`LedgerIcon`), 제목, 설명("카페 · 국민카드 · 할부 1/3 · 고정"), 오른쪽 금액.
/// 색은 아이콘에만 쓰고 설명은 회색 글자로만 적는다. 줄 높이 51, 금액 15 (사용자가 만든 그림에서 쟀다, 2026-12-31).
///
/// - 제목: 입력한 내용 → 없으면 카테고리 이름 → 없으면 "지출"/"수입".
/// - 금액: 얇은 글씨로 지출 "-12,000원"(기본 글자색), 수입 "+500,000원"(빨간색). 굵은 글씨는 합계(`DayTotalLabel`)에만 써서
///   한 건씩과 합계가 한눈에 갈린다 (사용자가 만든 그림, 2026-12-31). 예정이면 옅은 색 + "예정" 태그 + 점선 동그라미 아이콘.
/// - 제목은 두 줄까지 보인다. 더 길면 끝이 "…"로 줄어들고, 금액("-12,345,678원")은 늘 끝까지 보인다.
/// - 설명은 " · " 자리에서 줄을 바꿔 두 줄까지 보인다. 넘치면 가운데가 줄어들고 끝의 "할부 1/3 · 고정"은 남는다.
/// - VoiceOver: "카페, 스타벅스, 4,500원 지출, 국민카드, 할부 1/3회차" 처럼 한 번에 읽는다.
/// - 누르기·밀기 동작은 감싸는 쪽(Button + `RowPressButtonStyle`, List swipeActions)에서 붙인다.
///
///     TransactionRow(entry: entry,
///                    category: store.category(entry.categoryID),
///                    paymentMethod: store.paymentMethod(entry.paymentMethodID))
///
///     // 카테고리 상세 화면처럼 카테고리 이름이 뻔한 곳
///     TransactionRow(entry: entry, category: category, paymentMethod: method, showsCategoryName: false)
struct TransactionRow: View {
    private let entry: LedgerEntry
    private let category: LedgerCategory?
    private let paymentMethod: PaymentMethod?
    private let showsDate: Bool
    private let showsCategoryName: Bool
    private let showsPaymentName: Bool
    private let showsPendingBadge: Bool
    /// 할부 구매 건 전체를 보여 줄 때의 개월 수 ("3개월 할부"). 회차 줄이면 nil.
    private let purchaseInstallmentMonths: Int?

    /// - Parameters:
    ///   - entry: 보여 줄 내역
    ///   - category: 카테고리 (아이콘·이름). nil 이면 회색 기본 아이콘
    ///   - paymentMethod: 결제수단 (이름을 설명에 넣는다). nil 이면 빼고 보여 준다
    ///   - showsDate: 설명 앞에 날짜("12.8")를 붙일지 (검색 결과처럼 여러 날이 섞인 목록)
    ///   - showsCategoryName: 설명에 카테고리 이름을 넣을지 (아이콘은 항상 보인다)
    ///   - showsPaymentName: 설명에 결제수단 이름을 넣을지 (카드 창처럼 뻔한 곳에서는 false)
    ///   - showsPendingBadge: 예정이면 "예정" 태그를 붙일지 ("예정" 묶음 안에서는 false)
    ///   - purchaseInstallmentMonths: 검색 결과처럼 할부 구매 금액 전체를 보여 줄 때 개월 수.
    ///     금액이 가계부의 한 달 몫보다 커 보여도 헷갈리지 않게 "3개월 할부"를 붙인다
    init(
        entry: LedgerEntry,
        category: LedgerCategory?,
        paymentMethod: PaymentMethod?,
        showsDate: Bool = false,
        showsCategoryName: Bool = true,
        showsPaymentName: Bool = true,
        showsPendingBadge: Bool = true,
        purchaseInstallmentMonths: Int? = nil
    ) {
        self.entry = entry
        self.category = category
        self.paymentMethod = paymentMethod
        self.showsDate = showsDate
        self.showsCategoryName = showsCategoryName
        self.showsPaymentName = showsPaymentName
        self.showsPendingBadge = showsPendingBadge
        self.purchaseInstallmentMonths = purchaseInstallmentMonths
    }

    var body: some View {
        HStack(spacing: 12) {
            LedgerIcon(title: entry.title, category: category, kind: entry.kind, isUpcoming: entry.isPending)

            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(entry.isPending ? Theme.textSecondary : Theme.textPrimary)
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .fixedSize(horizontal: false, vertical: true)
                    if entry.isPending && showsPendingBadge {
                        PendingBadge()
                    }
                }
                if !detailText.isEmpty || !badgeText.isEmpty {
                    subtitleLine
                }
            }

            Spacer(minLength: 8)

            AmountText(
                entry.amount,
                kind: entry.kind,
                showsSign: true,
                size: Theme.rowAmountSize,
                weight: .regular,
                isPending: entry.isPending
            )
            .layoutPriority(1)
        }
        .padding(.vertical, 7)
        .frame(minHeight: 51)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// "12.20 · 쇼핑 · 국민카드 · 할부 4/6 · 고정"을 한 문단으로 보여 준다. 한 줄에 안 들어가면
    /// " · " 자리에서 줄을 바꿔 두 줄까지 (긴 카드 이름이 "K…"처럼 한 글자만 남지 않게).
    /// 카드 이름은 12자까지라 보통 두 줄 안에 다 들어간다. 그래도 넘치면 가운데가 줄어들어
    /// 끝의 "할부 4/6 · 고정"을 남긴다.
    private var subtitleLine: some View {
        Text(TransactionRow.subtitle(detail: detailText, badge: badgeText))
            .font(.footnote)
            .foregroundStyle(entry.isPending ? Theme.textTertiary : Theme.textSecondary)
            .lineLimit(2)
            .truncationMode(badgeText.isEmpty ? .tail : .middle)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// 설명 한 줄 글자. "국민카드", "할부 4/6" 같은 조각 안에서는 줄을 바꾸지 않도록
    /// 조각 안의 띄어쓰기를 줄바꿈 없는 공백으로 바꾸고, "·"는 앞 조각에 붙인다.
    static func subtitle(detail: String, badge: String) -> String {
        [detail, badge]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
            .components(separatedBy: " · ")
            .map { $0.replacingOccurrences(of: " ", with: "\u{00A0}") }
            .joined(separator: "\u{00A0}· ")
    }

    // MARK: Text

    private var title: String {
        let trimmed = entry.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if let name = categoryName { return name }
        return entry.kind.displayName
    }

    private var categoryName: String? {
        guard let name = category?.name.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
            return nil
        }
        return name
    }

    private var paymentName: String? {
        guard showsPaymentName, let name = paymentMethod?.name.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
            return nil
        }
        return name
    }

    /// 설명 앞부분: 날짜 · 카테고리 · 결제수단
    private var detailText: String {
        var pieces: [String] = []
        if showsDate {
            pieces.append(DateText.monthDay(entry.day))
        }
        if showsCategoryName, let name = categoryName, name != title {
            pieces.append(name)
        }
        if let paymentName {
            pieces.append(paymentName)
        }
        return pieces.joined(separator: " · ")
    }

    private var installmentText: String? {
        if let round = entry.installmentRound, let total = entry.installmentTotal, total > 1 {
            return "할부 \(round)/\(total)"
        }
        if let months = purchaseInstallmentMonths, months > 1 {
            return "\(months)개월 할부"
        }
        return nil
    }

    /// 설명 뒷부분 (항상 보이는 부분): 할부 회차 · 고정 (고정 지출·수입으로 자동 기록된 건)
    private var badgeText: String {
        var pieces: [String] = []
        if let installmentText {
            pieces.append(installmentText)
        }
        if entry.origin == .recurring {
            pieces.append("고정")
        }
        return pieces.joined(separator: " · ")
    }

    /// "카페, 스타벅스, 4,500원 지출, 국민카드, 할부 1/3회차, 고정 지출, 예정"
    private var accessibilityText: String {
        var parts: [String] = []
        if let name = categoryName, name != title {
            parts.append(name)
        }
        parts.append(title)
        parts.append(WonFormat.full(Int(clamping: entry.amount.magnitude)) + " " + entry.kind.displayName)
        if showsDate {
            parts.append(DateText.monthDayLong(entry.day))
        }
        if let name = paymentName {
            parts.append(name)
        }
        if let installmentText {
            parts.append(entry.installmentRound != nil ? installmentText + "회차" : installmentText)
        }
        if entry.origin == .recurring {
            parts.append(entry.kind.fixedName)
        }
        if entry.isPending {
            parts.append("예정")
        }
        return parts.joined(separator: ", ")
    }
}
