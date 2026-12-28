import SwiftUI

/// "바로 적기"로 적은 뒤 아이폰의 답하는 창에 뜨는 것 (사용자 요청 2026-12-28: 글자만 뜨면 밋밋하다).
/// 무엇을 했는지("지출을 적었어요")는 아이폰이 바로 위에 글로 적어 주고, 여기에는 적은 것을 아이콘과 함께 보여 준다.
/// 하나만 적었으면 가운데에 모으고, 여러 줄이면 한 줄씩 늘어놓는다.
/// 아이폰의 창이 이미 카드라서 그 안에 바탕이나 테두리를 또 두지 않는다.
///
/// 아이폰이 그림처럼 굳혀서 보여 주므로 움직임이나 버튼은 넣지 않는다.
/// 창의 바탕은 아이폰이 정하므로 글자는 그 바탕에 맞춰지는 기본 글자색을 쓴다.
struct QuickAddReceiptView: View {
    let receipt: QuickAddReceipt

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 하나만 적었을 때 그 줄
    private var only: QuickAddReceipt.Line? {
        receipt.lines.count == 1 && receipt.more == 0 ? receipt.lines.first : nil
    }

    var body: some View {
        VStack(alignment: only == nil ? .leading : .center, spacing: 14) {
            if let only {
                center(only)
            } else {
                ForEach(receipt.lines) { line in
                    row(line)
                }
                if receipt.more > 0 {
                    small("외 " + String(receipt.more) + "건")
                }
            }
            ForEach(receipt.notes, id: \.self) { note in
                if receipt.lines.isEmpty {
                    // 적지 않은 까닭은 이것이 본문이라 또렷하게 쓴다
                    Text(note)
                        .font(.callout)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    small(note)
                }
            }
        }
        .multilineTextAlignment(only == nil ? .leading : .center)
        .frame(maxWidth: .infinity, alignment: only == nil ? .leading : .center)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    // MARK: Layouts

    private func center(_ line: QuickAddReceipt.Line) -> some View {
        VStack(spacing: 4) {
            icon(line)
                .padding(.bottom, 8)
            title(line, weight: .medium)
            amount(line, size: 22)
            small(TransactionRow.subtitle(detail: line.detail, badge: ""))
        }
        .accessibilityElement(children: .combine)
    }

    private func row(_ line: QuickAddReceipt.Line) -> some View {
        HStack(spacing: 12) {
            icon(line)
            VStack(alignment: .leading, spacing: 3) {
                // 글자를 아주 크게 쓰면 금액을 이름 아래에 둔다
                if dynamicTypeSize.isAccessibilitySize {
                    title(line, weight: .semibold)
                    amount(line, size: 17)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        title(line, weight: .semibold)
                        Spacer(minLength: 0)
                        amount(line, size: 17)
                    }
                }
                // 긴 카드 이름과 할부가 잘리지 않게 금액 아래까지 넓게 쓴다
                small(TransactionRow.subtitle(detail: line.detail, badge: ""))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Pieces

    private func title(_ line: QuickAddReceipt.Line, weight: Font.Weight) -> some View {
        Text(line.title)
            .font(.callout.weight(weight))
            .foregroundStyle(.primary)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func amount(_ line: QuickAddReceipt.Line, size: CGFloat) -> some View {
        if let amount = line.amount {
            AmountText(
                amount,
                kind: line.kind,
                showsSign: line.kind == .income,
                size: size,
                weight: .bold,
                color: line.kind == .income ? Theme.income : Color.primary,
                keepsSize: true
            )
            .layoutPriority(1)
        }
    }

    private func small(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// 아이콘 귀퉁이에 노란 체크를 붙여서 적혔다는 것이 바로 보이게 한다
    private func icon(_ line: QuickAddReceipt.Line) -> some View {
        Group {
            switch line.icon {
            case .ledger(let category):
                LedgerIcon(title: line.title, category: category, kind: line.kind, size: QuickAddReceiptView.iconSize)
            case .event(let color):
                CategoryIcon(symbol: "calendar", color: color, size: QuickAddReceiptView.iconSize)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "checkmark")
                .font(.system(size: 9, weight: .heavy))
                .foregroundStyle(Color(hex: "#1B1C1F"))
                .frame(width: 18, height: 18)
                .background(Theme.accent, in: Circle())
                .offset(x: 4, y: 3)
        }
    }

    private static let iconSize: CGFloat = 44
}
