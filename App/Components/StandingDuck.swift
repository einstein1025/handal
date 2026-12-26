import SwiftUI

/// 우리 앱의 마스코트 오리. 머리·몸·다리·눈을 따로 그려서 `DuckPose` 대로 움직인다.
/// 마스코트일 뿐이라 가계부의 예산 막대 한 곳에만 둔다. 다른 화면에 더 넣지 않는다 (사용자 요청 2026-12-26).
/// 그림은 모두 같은 크기(560 × 1129)의 투명한 그림이라 그대로 겹치면 한 마리가 된다 (`docs/make_duck.py`).
///
///     StandingDuck(pose: DuckMotion.resting(2), height: 64)
struct StandingDuck: View {
    private let pose: DuckPose
    private let height: CGFloat

    /// - Parameters:
    ///   - pose: 지금 모습
    ///   - height: 오리의 키
    init(pose: DuckPose, height: CGFloat) {
        self.pose = pose
        self.height = height
    }

    /// 그림의 비율대로 구한 폭
    static func width(forHeight height: CGFloat) -> CGFloat {
        height * 560 / 1129
    }

    private var width: CGFloat { StandingDuck.width(forHeight: height) }

    var body: some View {
        ZStack {
            leg("DuckLegLeft", lift: pose.leftFoot, side: -1)
            leg("DuckLegRight", lift: pose.rightFoot, side: 1)
            ZStack {
                torso
                head
            }
            .rotationEffect(.degrees(pose.roll), anchor: UnitPoint(x: 0.5, y: 0.84))
            .offset(y: -length(pose.bob))
        }
        .frame(width: width, height: height)
        .scaleEffect(x: 2 - pose.squash, y: pose.squash, anchor: .bottom)
        .offset(y: -length(pose.hop))
        .accessibilityHidden(true)
    }

    private func length(_ ratio: Double) -> CGFloat { height * CGFloat(ratio) }

    private func picture(_ name: String) -> some View {
        Image(name)
            .resizable()
            .interpolation(.high)
            .frame(width: width, height: height)
    }

    /// 배가 부르면 다리를 조금 벌리고 선다
    private func leg(_ name: String, lift: Double, side: Double) -> some View {
        picture(name)
            .rotationEffect(.degrees(lift * 10 * side), anchor: UnitPoint(x: 0.5 + 0.16 * side, y: 0.82))
            .offset(x: length(side * pose.fullness * 0.028), y: -length(lift * 0.05))
    }

    @ViewBuilder
    private var torso: some View {
        if pose.fullness > 0.01 {
            // 홀쭉한 몸과 같은 크기에서 부풀기 시작해 머리보다 넓어진다 (작은 화면에서도 배가 부른 게 보이게)
            picture("DuckBodyFull")
                .scaleEffect(
                    x: pose.bodyScaleX * (0.72 + 0.48 * pose.fullness),
                    y: pose.bodyScaleY * (0.93 + 0.11 * pose.fullness),
                    anchor: UnitPoint(x: 0.5, y: 0.6)
                )
        } else {
            picture("DuckBody")
                .scaleEffect(x: pose.bodyScaleX, y: pose.bodyScaleY, anchor: UnitPoint(x: 0.5, y: 0.84))
        }
    }

    private var head: some View {
        ZStack {
            picture("DuckHead")
            switch pose.eyes {
            case .open: EmptyView()
            case .closed: picture("DuckEyesSmile")
            case .tired: picture("DuckEyesTired")
            }
            if let drop = pose.sweatRight {
                sweat(drop, x: 0.82, y: 0.13)
            }
            if let drop = pose.sweatLeft {
                sweat(drop, x: 0.08, y: 0.17)
            }
        }
        .rotationEffect(.degrees(pose.headTilt), anchor: UnitPoint(x: 0.5, y: 0.52))
        .offset(x: length(pose.headShift), y: -length(pose.headLift))
    }

    /// 흘러내리는 땀방울
    private func sweat(_ progress: Double, x: Double, y: Double) -> some View {
        Image(systemName: "drop.fill")
            .font(.system(size: height * 0.075))
            .foregroundStyle(Color(hex: "#6FBDF0"))
            .position(x: width * CGFloat(x), y: height * CGFloat(y + 0.1 * progress * progress))
            .opacity(DuckMotion.bump(progress, 0.02, 0.95, edge: 0.18))
    }
}
