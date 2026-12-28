import SwiftUI

/// "바로 적기"로 적은 뒤 아이폰의 답하는 창에 뜨는 것 (사용자 요청 2026-12-28).
/// 창이 작도록 가계부 내역처럼 한 줄로 둔다: 왼쪽에 아이콘, 가운데에 이름, 오른쪽에 금액.
/// "지출을 적었어요" 같은 말은 없다. 아이콘 귀퉁이의 노란 체크가 적혔다는 뜻이다.
/// 아이폰의 창이 이미 카드라서 그 안에 바탕이나 테두리를 또 두지 않는다.
///
/// 아이폰이 그림처럼 굳혀서 보여 주므로 움직임이나 버튼은 넣지 않는다.
/// 창의 바탕은 아이폰이 정하므로 글자는 그 바탕에 맞춰지는 기본 글자색을 쓴다.
struct QuickAddReceiptView: View {
    let receipt: QuickAddReceipt

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let iconSize: CGFloat = 40

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if receipt.lines.isEmpty {
                refusal
            } else {
                ForEach(receipt.lines) { line in
                    row(line)
                }
                if receipt.more > 0 {
                    small("외 " + String(receipt.more) + "건")
                }
                ForEach(receipt.notes, id: \.self) { note in
                    small(note)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    // MARK: Rows

    private func row(_ line: QuickAddReceipt.Line) -> some View {
        HStack(spacing: 12) {
            icon(line)
            VStack(alignment: .leading, spacing: 3) {
                // 글자를 아주 크게 쓰면 금액을 이름 아래에 둔다
                if dynamicTypeSize.isAccessibilitySize {
                    title(line.title)
                    amount(line)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        title(line.title)
                        Spacer(minLength: 0)
                        amount(line)
                    }
                }
                // 긴 카드 이름과 할부가 잘리지 않게 금액 아래까지 넓게 쓴다
                small(TransactionRow.subtitle(detail: line.detail, badge: ""))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    /// 적지 않았을 때: 체크 대신 느낌표와 까닭
    private var refusal: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: QuickAddReceiptView.iconSize, height: QuickAddReceiptView.iconSize)
                .background(Color.primary.opacity(0.08), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                title("이번에는 적지 않았어요")
                ForEach(receipt.notes, id: \.self) { note in
                    small(note)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Pieces

    private func title(_ text: String) -> some View {
        Text(text)
            .font(.callout.weight(.semibold))
            .foregroundStyle(.primary)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func amount(_ line: QuickAddReceipt.Line) -> some View {
        if let amount = line.amount {
            AmountText(
                amount,
                kind: line.kind,
                showsSign: line.kind == .income,
                size: 17,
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
                .font(.system(size: 8, weight: .heavy))
                .foregroundStyle(Theme.textOnAccent)
                .frame(width: 16, height: 16)
                .background(Theme.accent, in: Circle())
                // 선 아이콘은 둘레가 비어 있어 너무 떨어져 보이지 않게 붙인다
                .offset(x: 1, y: 1)
        }
    }
}
