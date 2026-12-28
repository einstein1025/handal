import SwiftUI
import WidgetKit

/// 쓴 만큼 차오르는 고리와 그 안의 오리. 지출을 적으면 영수증이 날아와 오리 입으로 들어간다.
///
/// 장면(`DuckMealStep`)이 바뀔 때 아이폰이 앞뒤 그림을 견주어 사이를 이어 그린다. 그래서 움직이는 것은
/// 늘 같은 자리에 두고 (없앴다 만들지 않고) 값만 바꾼다. 한 덩어리로 굳히는 compositingGroup 도 쓰지 않는다.
struct DuckRingView: View {
    let scene: DuckScene
    /// 원 전체의 지름
    let diameter: CGFloat
    /// 한 가지 색으로 칠해지는 화면(잠금 화면)인지
    let isLock: Bool
    /// 영수증이 나오는 자리 (원 가운데에서 떨어진 거리)
    let receiptStart: CGSize

    /// 가장 큰 잠금 화면 원(76pt)에서 47pt
    private var duckHeight: CGFloat { diameter * 0.615 }
    private var lineWidth: CGFloat { diameter * 0.058 }

    var body: some View {
        ZStack {
            ring
            ZStack {
                ForEach(DuckLook.allCases, id: \.self) { look in
                    duck(look)
                        .opacity(scene.look == look ? 1 : 0)
                }
            }
            .scaleEffect(x: bodyScale.width, y: bodyScale.height, anchor: UnitPoint(x: 0.5, y: 0.8))
            .animation(.easeInOut(duration: 0.45), value: scene.step)
            receipt
        }
        .frame(width: diameter, height: diameter)
    }

    // MARK: Ring

    private var ring: some View {
        let inset = diameter * 0.068 + lineWidth / 2
        return ZStack {
            Circle()
                .inset(by: inset)
                .stroke(Color.white.opacity(0.28), lineWidth: lineWidth)
            Circle()
                .inset(by: inset)
                .trim(from: 0, to: min(max(scene.ratio, 0), 1))
                .stroke(Color.white, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 1), value: scene.ratio)
        }
        .opacity(scene.hasBudget ? 1 : 0)
        .widgetAccentable()
    }

    // MARK: Duck

    /// 입을 벌리고 몸을 늘였다가, 삼키면서 배가 옆으로 불룩해진다
    private var bodyScale: CGSize {
        switch scene.step {
        case .waiting, .done: return CGSize(width: 1, height: 1)
        case .showing: return CGSize(width: 0.98, height: 1.04)
        case .eating: return CGSize(width: 0.97, height: 1.06)
        case .swallowing: return CGSize(width: 1.12, height: 0.95)
        }
    }

    private var isMouthOpen: Bool { scene.step == .showing || scene.step == .eating }

    @ViewBuilder
    private func duck(_ look: DuckLook) -> some View {
        if isLock {
            lockDuck(look)
        } else {
            StandingDuck(pose: pose(look), height: duckHeight)
                .offset(centering(look))
        }
    }

    private func pose(_ look: DuckLook) -> DuckPose {
        var pose = DuckMotion.still(look)
        pose.isMouthOpen = isMouthOpen
        if isMouthOpen {
            pose.headTilt = look == .calm ? 4 : 0
            pose.leftArm = look == .calm ? 14 : 0
            pose.rightArm = look == .calm ? 14 : 0
        }
        return pose
    }

    /// 누운 오리는 그림이 왼쪽 아래로 삐져나오게 그려지므로 원 가운데로 옮긴다
    private func centering(_ look: DuckLook) -> CGSize {
        guard look == .fainted else { return .zero }
        let extra = StandingDuck.lyingWidth(forHeight: duckHeight) - StandingDuck.width(forHeight: duckHeight)
        return CGSize(width: extra / 2, height: -duckHeight * 0.22)
    }

    /// 아이폰이 한 가지 색으로 칠하므로 명암을 또렷하게 살린 그림을 따로 쓴다 (`docs/make_duck.py`)
    private func lockDuck(_ look: DuckLook) -> some View {
        ZStack {
            switch look {
            case .calm:
                // 벌린 그림을 그대로 덮는다. 둘을 엇갈려 바꾸면 그 사이에 몸이 비쳐 깜빡인다
                lockPicture("DuckLockCalm")
                lockPicture("DuckLockCalmOpen").opacity(isMouthOpen ? 1 : 0)
            case .full:
                lockPicture("DuckLockFull")
                lockPicture("DuckLockFullOpen").opacity(isMouthOpen ? 1 : 0)
            case .tired:
                lockPicture("DuckLockTired")
            case .fainted:
                Image("DuckLockFaint")
                    .resizable()
                    .frame(width: duckHeight * 582 / 562, height: duckHeight * 266 / 562)
                    .offset(y: duckHeight * 0.05)
            }
        }
    }

    private func lockPicture(_ name: String) -> some View {
        Image(name)
            .resizable()
            .frame(width: duckHeight * 360 / 562, height: duckHeight * 570 / 562)
    }

    // MARK: Receipt

    /// 오리마다 부리가 있는 자리 (원 가운데에서, 오리 키의 몇 배)
    private var mouth: CGSize {
        let place: (x: Double, y: Double)
        switch scene.look {
        case .calm: place = (-0.01, -0.09)
        case .full: place = (0.01, -0.13)
        case .tired: place = (0, -0.11)
        case .fainted: place = (-0.19, 0)
        }
        return CGSize(width: duckHeight * place.x, height: duckHeight * place.y)
    }

    private var receipt: some View {
        let hasArrived = scene.step.rawValue >= DuckMealStep.eating.rawValue
        let isShown = scene.step == .showing || scene.step == .eating
        let spot = hasArrived ? mouth : receiptStart
        return ReceiptPaper(isLock: isLock)
            .frame(width: diameter * 0.24, height: diameter * 0.31)
            .rotationEffect(.degrees(hasArrived ? -20 : 10))
            .scaleEffect(scene.step == .showing ? 1 : 0.2)
            .animation(scene.step == .eating ? .easeIn(duration: 1) : .easeOut(duration: 0.4), value: scene.step)
            // 위로 살짝 떠올랐다가 입으로 떨어지게 가로와 세로의 빠르기를 달리한다
            .offset(x: spot.width)
            .animation(.easeOut(duration: 1), value: scene.step)
            .offset(y: spot.height)
            .animation(.easeIn(duration: 1), value: scene.step)
            .opacity(isShown ? 1 : 0)
            .animation(.easeOut(duration: 0.25), value: scene.step)
            .accessibilityHidden(true)
    }
}

/// 작은 영수증 종이. 아래쪽이 톱니처럼 뜯겨 있다.
private struct ReceiptPaper: View {
    let isLock: Bool

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        if renderingMode == .accented {
            // 홈 화면을 색조나 투명으로 쓰면 모두 한 색이 되므로 글줄을 뚫어서 보인다
            PunchedReceipt()
                .fill(Color.white, style: FillStyle(eoFill: true))
        } else {
            paper
        }
    }

    private var paper: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            ZStack {
                ReceiptShape()
                    .fill(Color.white)
                ReceiptShape()
                    .stroke(edge, lineWidth: isLock ? 1.2 : 0.7)
                VStack(alignment: .leading, spacing: height * 0.1) {
                    bar(width * 0.62, height)
                    bar(width * 0.44, height)
                    bar(width * 0.62, height)
                }
                .offset(y: -height * 0.05)
            }
        }
    }

    /// 잠금 화면에서는 검정이 어둡게 비쳐서 하얀 오리와 종이가 나뉘어 보인다
    private var edge: Color { isLock ? .black : Color(white: 0.55) }

    private func bar(_ width: CGFloat, _ height: CGFloat) -> some View {
        Capsule()
            .fill(isLock ? Color.black : Color(white: 0.62))
            .frame(width: width, height: max(height * 0.075, 0.8))
    }
}

private struct ReceiptShape: Shape {
    func path(in rect: CGRect) -> Path {
        let teeth = 4
        let depth = rect.height * 0.1
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - depth))
        for index in 0..<teeth {
            let right = rect.maxX - rect.width * CGFloat(index) / CGFloat(teeth)
            let step = rect.width / CGFloat(teeth)
            path.addLine(to: CGPoint(x: right - step / 2, y: rect.maxY))
            path.addLine(to: CGPoint(x: right - step, y: rect.maxY - depth))
        }
        path.closeSubpath()
        return path
    }
}

/// 글줄 자리가 뚫린 영수증
private struct PunchedReceipt: Shape {
    func path(in rect: CGRect) -> Path {
        var path = ReceiptShape().path(in: rect)
        let lines: [(top: CGFloat, width: CGFloat)] = [(0.22, 0.62), (0.4, 0.44), (0.58, 0.62)]
        for line in lines {
            path.addRect(CGRect(
                x: rect.minX + rect.width * 0.19,
                y: rect.minY + rect.height * line.top,
                width: rect.width * line.width,
                height: max(rect.height * 0.075, 0.8)
            ))
        }
        return path
    }
}
