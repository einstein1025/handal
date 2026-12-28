import SwiftUI

/// 새 지출·수입을 저장했을 때 잠깐 올라오는 영수증.
/// `Toast.receipt` 가 있으면 `ToastView` 대신 이것을 보여 준다 (띄우고 닫는 방법은 토스트와 같다).
///
///     store.showToast("지출을 저장했어요", receipt: ToastReceipt(title: "편의점", amount: 4_500, kind: .expense))
struct ReceiptToastView: View {
    private let message: String
    private let receipt: ToastReceipt

    init(message: String, receipt: ToastReceipt) {
        self.message = message
        self.receipt = receipt
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isCheckShown = false

    // 종이는 어두운 모드에서도 종이색이라 글자색을 따로 정한다 (밝은 화면의 `Theme` 글자색과 같은 값)
    private let paper = Color.dynamic(light: "#FFFFFF", dark: "#F5F5F7")
    private let ink = Color(hex: "#2C3440")
    private let faint = Color(hex: "#66717F")
    private let income = Color(hex: "#C9423D")

    var body: some View {
        paperView
            .frame(maxWidth: 320)
            .padding(.horizontal, 28)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenText)
            .onAppear {
                AccessibilityNotification.Announcement(spokenText).post()
                // 영수증이 자리를 잡을 즈음 체크가 톡 커진다. 저장한 창은 기다리지 않고 바로 닫는다
                withAnimation(Motion.bounce.delay(0.12)) {
                    isCheckShown = true
                }
            }
    }

    private var paperView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color(hex: "#2E9E6B"))
                    .scaleEffect(isCheckShown || reduceMotion ? 1 : 0.3)
                Text(message)
                    .foregroundStyle(faint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(.footnote.weight(.semibold))
            ReceiptDivider()
                .stroke(faint.opacity(0.45), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [4, 4]))
                .frame(height: 1.2)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(receipt.title)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                AmountText(
                    receipt.amount,
                    kind: receipt.kind,
                    showsSign: receipt.kind == .income,
                    size: 18,
                    weight: .bold,
                    color: receipt.kind == .income ? income : ink,
                    keepsSize: true
                )
                .layoutPriority(1)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ReceiptPaperShape()
                .fill(paper)
                .shadow(color: Color.black.opacity(0.14), radius: 10, x: 0, y: 4)
        }
    }

    private var spokenText: String {
        message + ", " + receipt.title + ", " + WonFormat.full(receipt.amount)
    }
}

/// 위는 둥글고 아래는 톱니처럼 뜯긴 영수증 종이
struct ReceiptPaperShape: Shape {
    var cornerRadius: CGFloat = 14
    var toothWidth: CGFloat = 11
    var toothHeight: CGFloat = 6

    func path(in rect: CGRect) -> Path {
        guard rect.width > 0, rect.height > toothHeight else { return Path(rect) }
        let radius = min(cornerRadius, rect.width / 2, rect.height / 2)
        let count = max(1, Int((rect.width / toothWidth).rounded()))
        let step = rect.width / CGFloat(count)
        let valley = rect.maxY - toothHeight

        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: valley))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + radius, y: rect.minY),
            control: CGPoint(x: rect.minX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + radius),
            control: CGPoint(x: rect.maxX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: valley))
        for index in 0..<count {
            let right = rect.maxX - CGFloat(index) * step
            path.addLine(to: CGPoint(x: right - step / 2, y: rect.maxY))
            path.addLine(to: CGPoint(x: right - step, y: valley))
        }
        path.closeSubpath()
        return path
    }
}

private struct ReceiptDivider: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}
