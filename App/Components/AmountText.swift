import SwiftUI

/// 금액 텍스트. 한 줄, 숫자 폭 고정(`monospacedDigit`), 공간이 모자라면 글자를 줄여서
/// (`minimumScaleFactor`) 절대 잘리지 않는다. 글자 크기는 Dynamic Type 에 맞춰 함께 커진다.
///
/// - 색: `color`를 주면 그 색 → 예정(`isPending`)이면 secondary → 수입이면 빨강(`Theme.income`) → 나머지 primary.
/// - `showsSign`: 목록용 "-12,000원" / "+500,000원" (kind 가 있어야 붙는다). 히어로 금액은 부호 없이.
/// - `allowsCompact`: 전체 금액이 들어가지 않으면 "1,250만원"처럼 짧은 표기로 바꾼다.
/// - 금액이 바뀌면 숫자가 굴러가듯 바뀐다 (`numericText`).
///
///     AmountText(652_300, size: Theme.heroAmountSize, weight: .bold)
///     AmountText(entry.amount, kind: entry.kind, showsSign: true, isPending: entry.isPending)
///         .layoutPriority(1)
struct AmountText: View {
    private let amount: Won
    private let kind: TransactionKind?
    private let showsSign: Bool
    private let size: CGFloat
    private let weight: Font.Weight
    private let isPending: Bool
    private let color: Color?
    private let allowsCompact: Bool
    private let showsUnit: Bool
    private let minimumScale: CGFloat
    private let keepsSize: Bool

    /// 본문 글자 크기 변화 비율 (기본 크기에서 1.0). 목록·본문 금액용.
    @ScaledMetric(relativeTo: .body) private var bodyScale: CGFloat = 1
    /// 큰 제목 크기 변화 비율. 히어로 금액(24pt 이상)은 이걸 따라 덜 과하게 커진다.
    @ScaledMetric(relativeTo: .largeTitle) private var titleScale: CGFloat = 1
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var dynamicScale: CGFloat {
        size >= 24 ? titleScale : bodyScale
    }

    /// - Parameters:
    ///   - amount: 금액 (원)
    ///   - kind: 지출/수입. 색과 부호에 쓴다. nil 이면 기본 글자색, 부호 없음.
    ///   - showsSign: 부호("-" / "+")를 붙일지
    ///   - size: 기본 Dynamic Type 에서의 글자 크기 (큰 금액 18, 합계 16, 목록 15. `Theme` 에 이름이 있다)
    ///   - weight: 굵기
    ///   - isPending: 예정 금액이면 옅은 색
    ///   - color: 색을 직접 정할 때
    ///   - allowsCompact: 좁으면 "1,250만원"처럼 짧게
    ///   - showsUnit: "원"을 붙일지
    ///   - minimumScale: 최대로 줄어드는 비율 (기본 0.6)
    ///   - keepsSize: 목록 줄처럼 옆에 이름이 있는 금액. 보통 글자 크기에서는 줄어들지 않고 제 크기로 보인다
    ///     (자리가 넉넉해도 SwiftUI 가 숫자를 60%까지 작게 그리던 문제를 막는다. 옆 이름이 대신 줄어든다).
    ///     손쉬운 사용의 아주 큰 글자에서는 minimumScale 까지 줄어들 수 있다.
    init(
        _ amount: Won,
        kind: TransactionKind? = nil,
        showsSign: Bool = false,
        size: CGFloat = 17,
        weight: Font.Weight = .semibold,
        isPending: Bool = false,
        color: Color? = nil,
        allowsCompact: Bool = false,
        showsUnit: Bool = true,
        minimumScale: CGFloat = 0.6,
        keepsSize: Bool = false
    ) {
        self.amount = amount
        self.kind = kind
        self.showsSign = showsSign
        self.size = size
        self.weight = weight
        self.isPending = isPending
        self.color = color
        self.allowsCompact = allowsCompact
        self.showsUnit = showsUnit
        self.minimumScale = minimumScale
        self.keepsSize = keepsSize
    }

    /// 지금 글자 크기에서 제 크기를 지킬지
    private var holdsSize: Bool {
        keepsSize && !dynamicTypeSize.isAccessibilitySize
    }

    var body: some View {
        Group {
            if allowsCompact {
                ViewThatFits(in: .horizontal) {
                    styled(fullText)
                    styled(compactText)
                }
            } else {
                styled(fullText)
            }
        }
        .fixedSize(horizontal: holdsSize, vertical: holdsSize)
        .foregroundStyle(resolvedColor)
        .animation(Theme.snappy, value: amount)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private func styled(_ text: String) -> some View {
        Text(text)
            .font(.system(size: size * dynamicScale, weight: weight))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(holdsSize ? 1 : minimumScale)
            .contentTransition(.numericText(value: Double(amount)))
    }

    // MARK: Text

    private var unit: String { showsUnit ? "원" : "" }

    private var signPrefix: String {
        guard showsSign, let kind, amount != 0 else { return "" }
        return kind.sign
    }

    /// 부호는 kind 로 붙이므로 숫자는 절댓값
    private var magnitudeValue: Won {
        showsSign && kind != nil ? Int(clamping: amount.magnitude) : amount
    }

    private var fullText: String {
        signPrefix + WonFormat.number(magnitudeValue) + unit
    }

    private var compactText: String {
        signPrefix + WonFormat.compact(magnitudeValue) + unit
    }

    private var resolvedColor: Color {
        if let color { return color }
        if isPending { return Theme.textSecondary }
        if kind == .income { return Theme.income }
        return Theme.textPrimary
    }

    /// "4,500원 지출", "500,000원 수입, 예정", 종류가 없으면 "652,300원"
    private var accessibilityText: String {
        var text = WonFormat.full(amount)
        if let kind {
            text = WonFormat.full(Int(clamping: amount.magnitude)) + " " + kind.displayName
        }
        if isPending {
            text += ", 예정"
        }
        return text
    }
}

// MARK: - One record

/// 내역 한 건의 금액: 얇은 글씨에 부호를 붙이고 조금 옅게 적는다. 굵은 "총 126,000원"(`TotalAmountLabel`)과 짝이라
/// 합계가 한 건 더 있는 것처럼 보이지 않는다 (사용자가 만든 수정안, 2026-12-31). 한 건을 적는 줄은 모두 이것을 쓴다.
///
///     RecordAmountLabel(entry.amount, kind: entry.kind, isPending: entry.isPending)
struct RecordAmountLabel: View {
    private let amount: Won
    private let kind: TransactionKind
    private let isPending: Bool
    private let isDimmed: Bool
    private let keepsSize: Bool

    /// - Parameters:
    ///   - isPending: 아직 오가지 않은 돈
    ///   - isDimmed: 건너뛰었거나 멈춘 것
    ///   - keepsSize: 자리가 모자라도 금액은 줄이지 않고 이름이 줄어들게 할지
    init(
        _ amount: Won,
        kind: TransactionKind,
        isPending: Bool = false,
        isDimmed: Bool = false,
        keepsSize: Bool = true
    ) {
        self.amount = amount
        self.kind = kind
        self.isPending = isPending
        self.isDimmed = isDimmed
        self.keepsSize = keepsSize
    }

    var body: some View {
        AmountText(
            amount,
            kind: kind,
            showsSign: true,
            size: Theme.rowAmountSize,
            weight: .regular,
            isPending: isPending,
            color: color,
            keepsSize: keepsSize
        )
        .layoutPriority(1)
    }

    private var color: Color? {
        if isDimmed { return Theme.textTertiary }
        return kind == .expense && !isPending ? Theme.recordAmount : nil
    }
}
