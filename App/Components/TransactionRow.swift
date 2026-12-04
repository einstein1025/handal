import SwiftUI

/// 가계부 한 줄: 카테고리 아이콘, 제목, 설명("카페 · 국민카드 · 할부 1/3 · 고정"), 오른쪽 금액.
///
/// - 제목: 입력한 내용 → 없으면 카테고리 이름 → 없으면 "지출"/"수입".
/// - 금액: 지출 "-12,000원"(기본 글자색), 수입 "+500,000원"(강조색). 예정이면 옅은 색 + "예정" 태그.
/// - 제목은 두 줄까지 보인다. 더 길면 끝이 "…"로 줄어들고, 금액("-12,345,678원")은 늘 끝까지 보인다.
/// - 설명의 "카페 · 국민카드" 부분은 두 줄까지 보이고 넘치면 끝이 "…"로 줄어든다. "할부 1/3 · 고정"은 항상 보인다.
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
    /// 할부 구매 건 전체를 보여 줄 때의 개월 수 ("3개월 할부"). 회차 줄이면 nil.
    private let purchaseInstallmentMonths: Int?

    /// - Parameters:
    ///   - entry: 보여 줄 내역
    ///   - category: 카테고리 (아이콘·이름). nil 이면 회색 기본 아이콘
    ///   - paymentMethod: 결제수단 (이름을 설명에 넣는다). nil 이면 빼고 보여 준다
    ///   - showsDate: 설명 앞에 날짜("12.8")를 붙일지 (검색 결과처럼 여러 날이 섞인 목록)
    ///   - showsCategoryName: 설명에 카테고리 이름을 넣을지 (아이콘은 항상 보인다)
    ///   - purchaseInstallmentMonths: 검색 결과처럼 할부 구매 금액 전체를 보여 줄 때 개월 수.
    ///     금액이 가계부의 한 달 몫보다 커 보여도 헷갈리지 않게 "3개월 할부"를 붙인다
    init(
        entry: LedgerEntry,
        category: LedgerCategory?,
        paymentMethod: PaymentMethod?,
        showsDate: Bool = false,
        showsCategoryName: Bool = true,
        purchaseInstallmentMonths: Int? = nil
    ) {
        self.entry = entry
        self.category = category
        self.paymentMethod = paymentMethod
        self.showsDate = showsDate
        self.showsCategoryName = showsCategoryName
        self.purchaseInstallmentMonths = purchaseInstallmentMonths
    }

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: category, kind: entry.kind, size: 40)
                .opacity(entry.isPending ? 0.55 : 1)

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(title)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(entry.isPending ? Theme.textSecondary : Theme.textPrimary)
                        .lineLimit(2)
                        .truncationMode(.tail)
                        .fixedSize(horizontal: false, vertical: true)
                    if entry.isPending {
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
                size: 16,
                weight: .semibold,
                isPending: entry.isPending
            )
            .layoutPriority(1)
        }
        .padding(.vertical, 10)
        .frame(minHeight: Theme.rowHeight)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// "카페 · 국민카드"(두 줄까지, 넘치면 끝이 "…") + " · 할부 1/3 · 고정"(항상 보임, 마지막 줄 옆).
    /// 긴 카드 이름이 "K…"처럼 한 글자만 남지 않게 앞부분은 두 줄까지 내려간다.
    private var subtitleLine: some View {
        Group {
            if detailText.isEmpty || badgeText.isEmpty {
                wrappingSubtitle(detailText.isEmpty ? badgeText : detailText)
            } else {
                HStack(alignment: .lastTextBaseline, spacing: 0) {
                    wrappingSubtitle(detailText)
                    Text(" · " + badgeText)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
        }
        .font(.footnote)
        .foregroundStyle(entry.isPending ? Theme.textTertiary : Theme.textSecondary)
    }

    private func wrappingSubtitle(_ text: String) -> some View {
        Text(text)
            .lineLimit(2)
            .truncationMode(.tail)
            .fixedSize(horizontal: false, vertical: true)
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
        guard let name = paymentMethod?.name.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
            return nil
        }
        return name
    }

    /// 설명 앞부분 (줄어들 수 있는 부분): 날짜 · 카테고리 · 결제수단
    private var detailText: String {
        var pieces: [String] = []
        if showsDate {
            pieces.append(DateText.monthDay(entry.day))
        }
        if showsCategoryName, let name = categoryName, name != title {
            pieces.append(name)
        }
        if let name = paymentName {
            pieces.append(name)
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
