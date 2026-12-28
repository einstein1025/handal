import SwiftUI
import WidgetKit

/// 쓴 만큼 차오르는 고리와 그 안의 오리. 지출을 적으면 영수증이 날아와 오리 입으로 들어간다.
/// 사용자가 준 움직이는 그림(2026-12-28)을 장면별로 재서 옮겼다. 길이는 모두 원 지름의 몇 배다.
///
/// 장면(`DuckMealStep`)이 바뀔 때 아이폰이 앞뒤 그림을 견주어 사이를 이어 그린다. 그래서 움직이는 것은
/// 늘 같은 자리에 두고 (없앴다 만들지 않고) 값만 바꾼다. 한 덩어리로 굳히는 compositingGroup 도 쓰지 않는다.
///
/// 위젯에서는 그림 하나에 가장 안쪽의 `.animation` 하나만 듣는다 (가상 아이폰 시험판으로 확인, 2026-12-28).
/// 바깥에 다른 빠르기를 겹쳐도 무시되므로, 빠르기가 달라야 하는 것은 `shown` 처럼 다른 조각에 맡긴다.
/// 언제 움직일지는 숫자나 참/거짓으로만 알린다 (`step.rawValue`). 장면 이름을 그대로 넘기면
/// 위젯이 정해 둔 빠르기를 못 읽고 기본 빠르기(0.5초쯤)로 움직인다.
/// 조금 있다가 사라져야 하는 것은 `.opacity` 대신 가림판으로 감춘다. 그림에 `.opacity(0)` 을 바로 걸면
/// `.delay` 를 기다리지 않고 장면이 바뀌자마자 지워진다 (가상 아이폰 영상으로 확인, 2026-12-29).
struct DuckRingView: View {
    let scene: DuckScene
    /// 원 전체의 지름
    let diameter: CGFloat
    /// 한 가지 색으로 칠해지는 화면(잠금 화면)인지
    let isLock: Bool
    let flight: ReceiptFlight

    /// 가장 큰 잠금 화면 원(76pt)에서 47pt
    private var duckHeight: CGFloat { diameter * 0.615 }
    private var lineWidth: CGFloat { diameter * 0.054 }

    var body: some View {
        ZStack {
            ring
            ZStack {
                // 되풀이(ForEach)로 그리면 위젯이 앞뒤 장면의 같은 오리를 못 알아봐서 이어 그리지 못한다
                layer(.calm)
                layer(.full)
                layer(.tired)
                layer(.fainted)
            }
            .offset(y: isCheering ? -diameter * 0.024 : 0)
            // 영수증을 무는 순간에는 부리를 한 번에 벌리고, 폴짝할 때는 조금 부드럽게
            .animation(
                scene.step == .eating ? Animation.linear(duration: 0.01).delay(DuckMealBeat.bite - 0.05) : .easeOut(duration: 0.25),
                value: scene.step.rawValue
            )
            cheer
            bittenReceipt
            flyingReceipt
        }
        .frame(width: diameter, height: diameter)
    }

    /// 기절한 오리는 폴짝하지 않는다
    private var isCheering: Bool { scene.step == .cheering && scene.look != .fainted }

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
                .animation(.easeInOut(duration: 0.8).delay(scene.step == .eating ? DuckMealBeat.bite : 0), value: scene.ratio)
        }
        .opacity(scene.hasBudget ? 1 : 0)
        .widgetAccentable()
    }

    // MARK: Duck

    private func layer(_ look: DuckLook) -> some View {
        duck(look)
            // 배가 볼록한 오리는 앱에서 걸어가는 쪽을 보지만, 위젯에서는 사용자가 그린 대로 왼쪽을 본다
            .scaleEffect(x: look == .full ? -1 : 1)
            .mask { window(look) }
    }

    /// 지금 오리만 보이게 하는 가림판. 다른 오리로는 한 번에 바뀐다 (엇갈려 바꾸면 몸이 비친다).
    /// 새 오리가 먼저 덮고 나서 먹던 오리가 사라지므로 그 사이에 빈 고리가 보이지 않는다.
    private func window(_ look: DuckLook) -> some View {
        let isShown = scene.look == look
        let wait = scene.step == .eating ? DuckMealBeat.bite - 0.06 : 0
        return Rectangle()
            .frame(width: diameter * 2, height: diameter * 2)
            .opacity(isShown ? 1 : 0)
            .animation(.linear(duration: 0.01).delay(isShown ? wait : wait + 0.03), value: isShown)
    }

    /// 영수증을 무는 동안에만 벌린다
    private var isMouthOpen: Bool { scene.step == .eating }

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

    /// 다 먹고 나서 머리 옆에 반짝이는 줄 네 개
    private var cheer: some View {
        ZStack {
            spark(x: -0.258, y: -0.068, angle: 30)
            spark(x: -0.256, y: 0.043, angle: -6)
            spark(x: 0.262, y: -0.068, angle: -30)
            spark(x: 0.268, y: 0.043, angle: 10)
        }
        .offset(y: mouth.height)
        .scaleEffect(isCheering ? 1 : 0.85)
        .opacity(isCheering ? 1 : 0)
        .animation(.easeOut(duration: 0.25), value: scene.step.rawValue)
        .accessibilityHidden(true)
    }

    private func spark(x: Double, y: Double, angle: Double) -> some View {
        Capsule()
            .fill(isLock ? Color.white : Color(red: 0.98, green: 0.92, blue: 0.75))
            .frame(width: diameter * 0.058, height: diameter * 0.017)
            .rotationEffect(.degrees(angle))
            .offset(x: diameter * x, y: diameter * y)
    }

    // MARK: Receipt

    /// 먹는 오리의 부리가 있는 자리 (원 가운데에서, 오리 키의 몇 배)
    private var mouth: CGSize {
        let place: (x: Double, y: Double)
        switch scene.eater {
        case .calm: place = (-0.01, -0.09)
        case .full: place = (-0.01, -0.13)
        case .tired: place = (0, -0.11)
        case .fainted: place = (-0.19, 0.04)
        }
        return CGSize(width: duckHeight * place.x, height: duckHeight * place.y)
    }

    /// 누운 오리는 부리가 위를 보므로 영수증이 위에서 내려온다
    private var isLying: Bool { scene.eater == .fainted }

    private var receiptHeight: CGFloat { diameter * 0.312 }
    /// 부리에 물렸을 때 영수증이 기운 정도
    private static let hang: Double = -8

    private var receiptPicture: some View {
        Image(isLock ? "DuckReceiptLock" : "DuckReceipt")
            .resizable()
            .interpolation(.high)
            .keepsColor()
            .frame(width: receiptHeight * 2 / 3, height: receiptHeight)
    }

    /// 기록 버튼에서 나와 부리까지 둥글게 날아오는 영수증
    private var flyingReceipt: some View {
        let hasLanded = scene.step != .waiting
        let lean = CGFloat(DuckRingView.hang * .pi / 180)
        let side: CGFloat = isLying ? -1 : 1
        let arc = flight.arc(to: CGSize(
            width: mouth.width - side * receiptHeight / 2 * sin(lean),
            height: mouth.height + side * receiptHeight / 2 * cos(lean)
        ))
        let angle = hasLanded ? arc.end : arc.start
        return receiptPicture
            // 셋을 곱하면 조금 작게 나와 금세 커지고, 가운데쯤 조금 더 컸다가 제 크기로 닿는다
            .scaleEffect(hasLanded ? 1 : 0.24)
            .scaleEffect(hasLanded ? 1 : 1.72)
            .scaleEffect(hasLanded ? 1 : 1.72)
            // 원을 따라 도는 만큼 되돌려서 종이는 정해 둔 만큼만 기운다
            .rotationEffect(.degrees((hasLanded ? DuckRingView.hang : -40) - angle))
            .offset(y: -arc.radius)
            .rotationEffect(.degrees(angle))
            .offset(arc.pivot)
            .animation(
                scene.step == .eating ? Animation.timingCurve(0.44, 0.15, 0.7, 0.92, duration: 0.68).delay(DuckMealBeat.pop) : nil,
                value: scene.step.rawValue
            )
            // 나올 때 나타나고, 부리에 닿으면 `bittenReceipt` 에 자리를 넘긴다
            .mask { shown(scene.step != .waiting, at: DuckMealBeat.pop, fade: 0.08) }
            .mask { shown(scene.step == .waiting, at: DuckMealBeat.bite) }
            .accessibilityHidden(true)
    }

    /// 움직이는 영수증을 보이거나 감추는 가림판. 영수증의 빠르기와 따로, 먹는 장면의 정한 때에 바뀐다.
    /// 처음 모습으로 돌아갈 때는 보이지 않게 바로 바뀐다.
    private func shown(_ isShown: Bool, at beat: TimeInterval, fade: Double = 0.01) -> some View {
        Rectangle()
            .frame(width: diameter * 6, height: diameter * 6)
            .opacity(isShown ? 1 : 0)
            .animation(scene.step == .eating ? Animation.linear(duration: fade).delay(beat) : nil, value: scene.step.rawValue)
    }

    /// 부리에 물려 빨려 들어가는 영수증. 부리 쪽을 둥글게 가려서 입속으로 오므라들며 사라진다
    private var bittenReceipt: some View {
        let isGone = scene.step != .waiting
        let side: CGFloat = isLying ? -1 : 1
        let room = CGSize(width: receiptHeight * 0.92, height: receiptHeight * 1.06)
        let round = room.width / 2
        return receiptPicture
            .offset(y: isGone ? -side * room.height * 1.02 : 0)
            // 기운 채로 부리 쪽으로 끌려 들어간다
            .rotationEffect(.degrees(DuckRingView.hang), anchor: isLying ? .bottom : .top)
            .animation(slurp, value: scene.step.rawValue)
            .frame(width: room.width, height: room.height, alignment: isLying ? .bottom : .top)
            .clipShape(UnevenRoundedRectangle(
                topLeadingRadius: isLying ? 0 : round,
                bottomLeadingRadius: isLying ? round : 0,
                bottomTrailingRadius: isLying ? round : 0,
                topTrailingRadius: isLying ? 0 : round
            ))
            .offset(x: mouth.width, y: mouth.height + side * room.height / 2)
            // 날아온 영수증이 사라지는 바로 그때 같은 자리에 나타난다. 다 먹고 나면 늘 감춘다:
            // 선 오리에서 누운 오리로 바뀔 때 삼킨 그림이 자리를 옮기며 비칠 수 있다
            .mask { shown(scene.step == .eating || scene.step == .cheering, at: DuckMealBeat.bite) }
            .accessibilityHidden(true)
    }

    /// 영수증이 빨려 들어가는 빠르기. 위젯이 늦게 떠서 먹는 도중에 다음 장면이 오면 남은 만큼을 얼른 삼킨다.
    private var slurp: Animation? {
        switch scene.step {
        case .eating: return .timingCurve(0.31, 0.15, 1, 1, duration: 0.6).delay(DuckMealBeat.bite)
        case .cheering: return .easeIn(duration: 0.3)
        case .waiting, .done: return nil
        }
    }
}

// MARK: - Flight

/// 영수증이 날아오는 길. 원을 따라 돌리면 되므로 위젯에서도 끊기지 않고 둥글게 이어 그려진다.
struct ReceiptFlight {
    /// 영수증이 나오는 자리 (원 가운데에서 떨어진 거리)
    let start: CGSize
    /// 두 자리를 이은 줄에서 가장 높이 뜨는 만큼
    let rise: CGFloat

    /// 따라 도는 원
    struct Arc {
        let pivot: CGSize
        let radius: CGFloat
        /// 맨 위에서 오른쪽으로 잰 각도
        let start: Double
        let end: Double
    }

    func arc(to landing: CGSize) -> Arc {
        let across = CGSize(width: start.width - landing.width, height: start.height - landing.height)
        let length = max(hypot(across.width, across.height), 1)
        let radius = (length * length / 4 + rise * rise) / (2 * rise)
        // 가운데에서 줄에 곧게 아래로 내려간 자리가 원의 중심이다
        let depth = radius - rise
        let pivot = CGSize(
            width: (start.width + landing.width) / 2 - across.height / length * depth,
            height: (start.height + landing.height) / 2 + across.width / length * depth
        )
        func angle(_ spot: CGSize) -> Double {
            atan2(Double(spot.width - pivot.width), Double(pivot.height - spot.height)) * 180 / .pi
        }
        return Arc(pivot: pivot, radius: radius, start: angle(start), end: angle(landing))
    }
}
