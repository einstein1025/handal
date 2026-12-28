import SwiftUI
import WidgetKit

/// 우리 앱의 마스코트 오리. 머리·몸·팔·다리를 따로 그려서 `DuckPose` 대로 움직인다.
/// 마스코트일 뿐이라 앱에서는 가계부의 예산 막대 한 곳에만 둔다 (사용자 요청 2026-12-26).
/// 앱 밖에서는 사용자가 따로 부탁한 오리 위젯에만 나온다 (2026-12-28).
/// 한 모습의 조각은 모두 같은 크기의 투명한 그림이라 그대로 겹치면 한 마리가 된다 (`docs/make_duck.py`).
///
///     StandingDuck(pose: DuckMotion.resting(2, look: .calm), height: 58)
struct StandingDuck: View {
    private let pose: DuckPose
    private let height: CGFloat

    /// - Parameters:
    ///   - pose: 지금 모습
    ///   - height: 서 있는 오리의 키
    init(pose: DuckPose, height: CGFloat) {
        self.pose = pose
        self.height = height
    }

    /// 서 있는 오리의 폭 (가장 넓은 모습에 맞춘다). 누우면 왼쪽으로 삐져나온다.
    static func width(forHeight height: CGFloat) -> CGFloat {
        height * 344 / 562
    }

    /// 누운 오리의 폭
    static func lyingWidth(forHeight height: CGFloat) -> CGFloat {
        height * 571 / 562
    }

    var body: some View {
        Group {
            if pose.look == .fainted {
                lying
            } else {
                standing
            }
        }
        .frame(width: StandingDuck.width(forHeight: height), height: height, alignment: pose.look == .fainted ? .bottomTrailing : .bottom)
        .accessibilityHidden(true)
    }

    private func length(_ ratio: Double) -> CGFloat { height * CGFloat(ratio) }

    /// 그림의 한 픽셀이 화면에서 차지하는 길이 (원래 그림에서 오리 키가 562)
    private func pixels(_ count: Double) -> CGFloat { length(count / 562) }

    // MARK: Standing

    private var standing: some View {
        let joints = DuckJoints(look: pose.look)
        let angle = pose.fall * 90
        return ZStack {
            leg(joints.name + "LegLeft", lift: pose.leftFoot, side: -1, hip: joints.leftHip)
            leg(joints.name + "LegRight", lift: pose.rightFoot, side: 1, hip: joints.rightHip)
            ZStack {
                picture(joints.name + "Body")
                    .scaleEffect(x: pose.bodyScaleX, y: pose.bodyScaleY, anchor: joints.waist)
                arms(joints)
                head(joints)
            }
            .rotationEffect(.degrees(pose.roll), anchor: joints.waist)
            .offset(y: -length(pose.bob))
        }
        .scaleEffect(x: 2 - pose.squash, y: pose.squash, anchor: .bottom)
        // 뒤로 넘어갈 때는 엉덩이를 축으로 돌면서 발이 앞으로 미끄러진다
        .rotationEffect(.degrees(-angle), anchor: UnitPoint(x: 0.5, y: 0.8))
        .offset(x: pixels(55 * sin(angle * .pi / 180)), y: -length(pose.hop) - pixels(DuckJoints.rise(angle)))
    }

    private func picture(_ name: String) -> some View {
        Image(name)
            .resizable()
            .interpolation(.high)
            .keepsColor()
            .frame(width: pixels(360), height: pixels(570))
    }

    private func leg(_ name: String, lift: Double, side: Double, hip: UnitPoint) -> some View {
        picture(name)
            .rotationEffect(.degrees(lift * 10 * side), anchor: hip)
            .offset(y: -length(lift * 0.05))
    }

    /// 힘든 오리는 팔을 허리에 짚고 있어서 몸과 한 그림이다
    @ViewBuilder
    private func arms(_ joints: DuckJoints) -> some View {
        switch pose.look {
        case .calm:
            picture("DuckCalmArmLeft")
                .rotationEffect(.degrees(pose.leftArm), anchor: joints.leftShoulder)
            picture("DuckCalmArmRight")
                .rotationEffect(.degrees(-pose.rightArm), anchor: joints.rightShoulder)
        case .full:
            picture("DuckFullArm")
                .rotationEffect(.degrees(-pose.leftArm), anchor: joints.leftShoulder)
        case .tired, .fainted:
            EmptyView()
        }
    }

    private func head(_ joints: DuckJoints) -> some View {
        ZStack {
            picture(joints.name + "Head")
            if pose.isBlinking, pose.look == .calm {
                picture("DuckCalmBlink")
            }
            // 위젯에서도 이어 그리게 없앴다 만들지 않고 비치는 정도만 바꾼다
            if pose.look == .calm || pose.look == .full {
                picture(joints.name + "Mouth")
                    .opacity(pose.isMouthOpen ? 1 : 0)
            }
        }
        .overlay(alignment: .topLeading) {
            if let drop = pose.bigSweat {
                sweat("DuckSweatBig", drop, size: CGSize(width: 36, height: 54), x: 80, y: 115)
            }
        }
        .overlay(alignment: .topLeading) {
            if let drop = pose.smallSweat {
                sweat("DuckSweatSmall", drop, size: CGSize(width: 28, height: 44), x: 292, y: 164)
            }
        }
        .rotationEffect(.degrees(pose.headTilt), anchor: joints.neck)
        .offset(x: length(pose.headShift), y: -length(pose.headLift))
    }

    /// 흘러내리는 땀방울. x, y 는 맺히는 자리의 가운데
    private func sweat(_ name: String, _ progress: Double, size: CGSize, x: Double, y: Double) -> some View {
        Image(name)
            .resizable()
            .interpolation(.high)
            .keepsColor()
            .frame(width: pixels(size.width), height: pixels(size.height))
            .scaleEffect(0.5 + 0.5 * DuckMotion.smooth(progress, 0, 0.25), anchor: .top)
            .position(x: pixels(x), y: pixels(y + 62 * progress * progress))
            .opacity(DuckMotion.bump(progress, 0, 1, edge: 0.18))
    }

    // MARK: Lying

    private var lying: some View {
        ZStack {
            lyingPicture("DuckFaintLeg")
                .rotationEffect(.degrees(pose.farKick), anchor: UnitPoint(x: 0.814, y: 0.73))
            lyingPicture("DuckFaintBody")
                .scaleEffect(x: pose.bodyScaleX, y: pose.bodyScaleY, anchor: UnitPoint(x: 0.6, y: 0.94))
            lyingPicture("DuckFaintFoot")
                .rotationEffect(.degrees(pose.nearKick), anchor: UnitPoint(x: 0.76, y: 0.74))
            lyingPicture("DuckFaintHead")
                .rotationEffect(.degrees(pose.headTilt), anchor: UnitPoint(x: 0.3, y: 0.9))
            lyingPicture("DuckFaintArm")
        }
        .scaleEffect(x: 2 - pose.squash, y: pose.squash, anchor: UnitPoint(x: 0.6, y: 0.94))
        // 그림 오른쪽의 빈 곳만큼 밀어서 발끝을 막대 끝에 맞춘다
        .offset(x: pixels(6), y: pixels(15))
    }

    private func lyingPicture(_ name: String) -> some View {
        Image(name)
            .resizable()
            .interpolation(.high)
            .keepsColor()
            .frame(width: pixels(582), height: pixels(266))
    }
}

private extension Image {
    /// 홈 화면을 색조·투명 모양으로 꾸며도 오리는 제 색으로 그린다 (그냥 두면 하얀 덩어리가 된다)
    @ViewBuilder
    func keepsColor() -> some View {
        if #available(iOS 18.0, *) {
            widgetAccentedRenderingMode(.fullColor)
        } else {
            self
        }
    }
}

// MARK: - Joints

/// 서 있는 모습마다 관절이 있는 자리 (그림 크기의 몇 배)
private struct DuckJoints {
    /// 그림 이름의 앞부분
    let name: String
    let neck: UnitPoint
    let waist: UnitPoint
    let leftHip: UnitPoint
    let rightHip: UnitPoint
    let leftShoulder: UnitPoint
    let rightShoulder: UnitPoint

    init(look: DuckLook) {
        switch look {
        case .calm:
            name = "DuckCalm"
            neck = UnitPoint(x: 0.5, y: 0.53)
            waist = UnitPoint(x: 0.5, y: 0.86)
            leftHip = UnitPoint(x: 0.372, y: 0.846)
            rightHip = UnitPoint(x: 0.628, y: 0.846)
            leftShoulder = UnitPoint(x: 0.317, y: 0.54)
            rightShoulder = UnitPoint(x: 0.683, y: 0.54)
        case .full:
            name = "DuckFull"
            neck = UnitPoint(x: 0.45, y: 0.5)
            waist = UnitPoint(x: 0.53, y: 0.86)
            leftHip = UnitPoint(x: 0.378, y: 0.846)
            rightHip = UnitPoint(x: 0.678, y: 0.86)
            leftShoulder = UnitPoint(x: 0.317, y: 0.52)
            rightShoulder = UnitPoint(x: 0.8, y: 0.52)
        case .tired, .fainted:
            name = "DuckTired"
            neck = UnitPoint(x: 0.517, y: 0.512)
            waist = UnitPoint(x: 0.517, y: 0.88)
            leftHip = UnitPoint(x: 0.233, y: 0.88)
            rightHip = UnitPoint(x: 0.767, y: 0.88)
            leftShoulder = UnitPoint(x: 0.25, y: 0.55)
            rightShoulder = UnitPoint(x: 0.75, y: 0.55)
        }
    }

    /// 엉덩이를 축으로 넘어갈 때 가장 낮은 곳이 바닥에 닿게 올리는 길이 (그림의 픽셀)
    static func rise(_ angle: Double) -> Double {
        let radians = angle * .pi / 180
        return max(0, 172 * sin(radians) + 114 * cos(radians) - 114)
    }
}
