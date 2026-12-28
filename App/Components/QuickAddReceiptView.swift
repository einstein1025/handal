import SwiftUI

/// "바로 적기"로 적은 뒤 아이폰의 답하는 창에 뜨는 영수증 (사용자 요청 2026-12-28: 글자만 뜨면 밋밋하다).
/// 앱에서 저장했을 때 올라오는 `ReceiptToastView` 와 같은 종이다. 무엇을 했는지는 아이폰이 바로 위에 글로 적어 준다.
///
/// 아이폰이 그림처럼 굳혀서 보여 주므로 움직임이나 버튼은 넣지 않는다.
struct QuickAddReceiptView: View {
    let receipt: QuickAddReceipt

    // 종이는 어두운 모드에서도 종이색이라 글자색을 따로 정한다
    private let paper = Color(hex: "#FFFFFF")
    private let ink = Color(hex: "#1B1C1F")
    private let faint = Color(hex: "#62666D")

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(receipt.lines) { line in
                row(line)
            }
            if receipt.more > 0 {
                Text("외 " + String(receipt.more) + "건")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(faint)
            }
            if !receipt.notes.isEmpty {
                ReceiptDivider()
                    .stroke(faint.opacity(0.45), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [4, 4]))
                    .frame(height: 1.2)
                ForEach(receipt.notes, id: \.self) { note in
                    Text(note)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(faint)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ReceiptPaperShape().fill(paper))
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .environment(\.colorScheme, .light)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func row(_ line: QuickAddReceipt.Line) -> some View {
        HStack(spacing: 12) {
            icon(line)
            VStack(alignment: .leading, spacing: 3) {
                Text(line.title)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(ink)
                    .lineLimit(line.amount == nil ? 2 : 1)
                Text(line.detail)
                    .font(.footnote)
                    .foregroundStyle(faint)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            if let amount = line.amount {
                AmountText(
                    amount,
                    kind: line.kind,
                    showsSign: line.kind == .income,
                    size: 17,
                    weight: .bold,
                    color: line.kind == .income ? Color(hex: "#D03A34") : ink,
                    keepsSize: true
                )
                .layoutPriority(1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func icon(_ line: QuickAddReceipt.Line) -> some View {
        switch line.icon {
        case .ledger(let category):
            LedgerIcon(title: line.title, category: category, kind: line.kind, size: 38)
        case .event(let color):
            CategoryIcon(symbol: "calendar", color: color, size: 38)
        }
    }
}
