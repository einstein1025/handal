import SwiftUI

/// 현금 그림: 겹친 지폐 두 장. 앞 지폐 가운데에 원 표시가 있다.
/// 카드를 닮은 세로 지폐가 볼품없다고 해서 바꿨다 (사용자 요청 2026-12-27).
///
///     CashMark()
///         .frame(width: 25)
struct CashMark: View {
    /// 그림을 그린 자리. 화면에서는 폭에 맞춰 늘린다
    private static let size = CGSize(width: 25.2, height: 17.8)

    private static let front = CGRect(x: 0, y: 4.2, width: 22, height: 13.6)

    /// 뒤 지폐. 앞 지폐 둘레를 조금 비워서 두 장이 나뉘어 보인다
    private static let backBill: Path = {
        let bill = Path(roundedRect: CGRect(x: 3.2, y: 0, width: 22, height: 13.6), cornerRadius: 2.4)
        return bill.subtracting(Path(roundedRect: front.insetBy(dx: -0.9, dy: -0.9), cornerRadius: 3.2))
    }()

    private static let frontBill = Path(roundedRect: front, cornerRadius: 2.4)

    private static let coin = Path(ellipseIn: CGRect(x: 6.7, y: 6.7, width: 8.6, height: 8.6))

    private static let corners: Path = {
        var path = Path()
        for x in [CGFloat(3.4), 18.6] {
            path.addEllipse(in: CGRect(x: x - 0.95, y: 11 - 0.95, width: 1.9, height: 1.9))
        }
        return path
    }()

    private static let won: Path = {
        var path = Path()
        path.move(to: CGPoint(x: 9.02, y: 9.3))
        path.addLine(to: CGPoint(x: 9.96, y: 12.7))
        path.addLine(to: CGPoint(x: 11, y: 9.5))
        path.addLine(to: CGPoint(x: 12.04, y: 12.7))
        path.addLine(to: CGPoint(x: 12.98, y: 9.3))
        path.move(to: CGPoint(x: 8.6, y: 10.8))
        path.addLine(to: CGPoint(x: 13.4, y: 10.8))
        return path.strokedPath(StrokeStyle(lineWidth: 0.95, lineCap: .round, lineJoin: .round))
    }()

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / CashMark.size.width, size.height / CashMark.size.height)
            context.scaleBy(x: scale, y: scale)
            context.fill(CashMark.backBill, with: .color(.dynamic(light: "#8FD3B1", dark: "#1F7D54")))
            context.fill(CashMark.frontBill, with: .color(Color(hex: CardInks.cash.base)))
            context.fill(CashMark.corners, with: .color(.white.opacity(0.75)))
            context.fill(CashMark.coin, with: .color(.white))
            context.fill(CashMark.won, with: .color(Color(hex: CardInks.cash.second)))
        }
        .aspectRatio(CashMark.size, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
