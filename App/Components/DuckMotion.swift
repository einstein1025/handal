import CoreGraphics
import Foundation

// 예산 막대 위 오리의 움직임을 시간으로 계산한다. 그리는 일은 StandingDuck 이 한다.
// 머리·몸·다리를 따로 움직여서 걷고, 숨 쉬고, 갸웃하고, 예산을 넘으면 배가 불러 힘들어한다 (사용자 요청 2026-12-27).

// MARK: - Pose

/// 오리의 한 순간 모습. 길이는 모두 오리 키의 몇 배인지로 적는다.
struct DuckPose: Equatable {
    enum Eyes: Equatable {
        case open
        /// 감은 눈 (깜빡일 때, 웃을 때)
        case closed
        /// 꾹 감은 눈과 처진 눈썹 (배가 부를 때)
        case tired
    }

    /// 발을 뗀 정도 0...1
    var leftFoot: Double = 0
    var rightFoot: Double = 0
    /// 몸이 옆으로 기운 각도 (도)
    var roll: Double = 0
    /// 머리가 기운 각도 (도)
    var headTilt: Double = 0
    /// 머리가 옆으로·위로 움직인 거리
    var headShift: Double = 0
    var headLift: Double = 0
    /// 몸이 떠오른 높이 (걸을 때의 들썩임)
    var bob: Double = 0
    /// 숨 쉴 때 몸이 늘어난 정도
    var bodyScaleX: Double = 1
    var bodyScaleY: Double = 1
    /// 배가 부른 정도 0...1 (부풀 때 잠깐 1을 넘는다)
    var fullness: Double = 0
    var eyes: Eyes = .open
    /// 땀방울이 흘러내린 정도 0...1 (nil 이면 없다)
    var sweatRight: Double? = nil
    var sweatLeft: Double? = nil
    /// 눌렀을 때 뛰어오른 높이와 눌린 정도
    var hop: Double = 0
    var squash: Double = 1
}

// MARK: - Motion

enum DuckMotion {
    /// 1초에 걷는 걸음 수. 멀리 가도 발 구르는 빠르기는 같다
    static let stepsPerSecond = 5.2

    /// 막대의 몇 배를 걸어가는지에 따른 시간 (초)
    static func walkDuration(distance: Double) -> Double {
        min(max(0.8 + abs(distance) * 2.4, 0.9), 3)
    }

    /// 걷기 시작해서 다 갈 때까지의 자리 0...1. 천천히 출발해 같은 빠르기로 걷다가 천천히 멈춘다.
    static func travel(_ time: Double) -> Double {
        let t = min(max(time, 0), 1)
        let start = 0.12
        let end = 0.2
        // 사다리꼴 빠르기의 넓이가 1이 되게 하는 가운데 빠르기
        let speed = 1 / (1 - start / 2 - end / 2)
        if t < start {
            return speed * t * t / (2 * start)
        }
        if t <= 1 - end {
            return speed * (t - start / 2)
        }
        let left = 1 - t
        return 1 - speed * left * left / (2 * end)
    }

    /// 걷는 동안: 발을 번갈아 떼고, 딛는 발 쪽으로 몸이 기운다. 머리는 반 박자 늦게 따라온다.
    /// - Parameters:
    ///   - elapsed: 걷기 시작한 뒤 지난 초
    ///   - duration: 다 걷는 데 걸리는 초
    static func walking(elapsed: Double, duration: Double) -> DuckPose {
        var pose = DuckPose()
        guard elapsed > 0, elapsed < duration else { return pose }
        let phase = elapsed * stepsPerSecond * .pi
        let swing = sin(phase)
        let strength = smooth(elapsed, 0, 0.25) * (1 - smooth(elapsed, duration - 0.3, duration))
        pose.leftFoot = max(0, swing) * strength
        pose.rightFoot = max(0, -swing) * strength
        pose.roll = swing * 4.5 * strength
        pose.bob = abs(swing) * 0.016 * strength
        pose.headTilt = -sin(phase - 0.7) * 3.5 * strength
        pose.bodyScaleY = 1 - 0.01 * cos(phase * 2) * strength
        pose.bodyScaleX = 2 - pose.bodyScaleY
        return pose
    }

    /// 다 와서 쉬는 동안: 숨을 쉬고, 가끔 눈을 깜빡이고, 이쪽저쪽 갸웃하고, 제자리에서 발을 구른다.
    /// - Parameter time: 다 온 뒤 지난 초
    static func resting(_ time: Double) -> DuckPose {
        var pose = DuckPose()
        let t = max(0, time)
        let breath = (1 - cos(2 * .pi * t / 3.2)) / 2
        pose.bodyScaleY = 1 + 0.018 * breath
        pose.bodyScaleX = 1 - 0.004 * breath
        pose.headLift = 0.008 * breath

        let c = t.truncatingRemainder(dividingBy: 13)
        let left = bump(c, 3, 5, edge: 0.45)
        let right = bump(c, 7.4, 9.2, edge: 0.45)
        pose.headTilt = (right - left) * 6
        pose.headShift = (right - left) * 0.012
        pose.roll = 1.2 * sin(2 * .pi * t / 6.5)

        let shuffle = bump(c, 10.6, 12, edge: 0.2)
        let swing = sin(.pi * (c - 10.6) / 0.28)
        pose.leftFoot = max(0, swing) * shuffle * 0.7
        pose.rightFoot = max(0, -swing) * shuffle * 0.7
        pose.roll += swing * 2.6 * shuffle

        // 다 왔을 때 한 번 웃고, 그 뒤로는 가끔 깜빡인다
        let blinks: [Double] = [1.6, 1.95, 5.8, 9.7, 12.5]
        if t < 1.1 || blinks.contains(where: { c > $0 && c < $0 + 0.13 }) {
            pose.eyes = .closed
        }
        return pose
    }

    /// 예산을 넘었을 때: 배가 불룩 부풀고, 눈을 꾹 감은 채 크게 숨을 쉬며 땀을 흘린다. 가끔 뒤뚱거린다.
    /// - Parameter time: 다 온 뒤 지난 초
    static func stuffed(_ time: Double) -> DuckPose {
        var pose = DuckPose()
        guard time > 0 else { return pose }
        let grow = min(time / 0.75, 1)
        pose.fullness = grow >= 1 ? 1 : 1 - exp(-5 * grow) * cos(9 * grow)

        // 들이쉬기는 짧게, 내쉬기는 길게
        let u = time.truncatingRemainder(dividingBy: 2.3) / 2.3
        let breath = u < 0.38 ? smooth(u, 0, 0.38) : 1 - smooth(u, 0.38, 1)
        let settled = smooth(time, 0.6, 1.2)
        let sway = sin(2 * .pi * time / 4.6)
        pose.bodyScaleY = 1 + 0.035 * breath * settled
        pose.bodyScaleX = 1 + 0.045 * breath * settled
        pose.headLift = 0.012 * breath * settled
        pose.headTilt = 2.2 * sway * settled
        pose.roll = 2.4 * sway * settled

        let c = time.truncatingRemainder(dividingBy: 9)
        let isPeeking = c > 5.6 && c < 6.9
        pose.eyes = time < 0.35 || isPeeking ? .open : .tired

        let stagger = bump(c, 7.2, 8.2, edge: 0.2)
        let swing = sin(.pi * (c - 7.2) / 0.33)
        pose.leftFoot = max(0, swing) * stagger * 0.5
        pose.rightFoot = max(0, -swing) * stagger * 0.5
        pose.roll += swing * 3 * stagger

        if time > 1 {
            pose.sweatRight = (time - 1).truncatingRemainder(dividingBy: 2.6) / 2.6
            pose.sweatLeft = (time + 0.4).truncatingRemainder(dividingBy: 2.6) / 2.6
        }
        return pose
    }

    /// 움직임을 줄였을 때의 배부른 모습
    static var stuffedStill: DuckPose {
        var pose = DuckPose()
        pose.fullness = 1
        pose.eyes = .tired
        pose.sweatRight = 0.35
        return pose
    }

    /// 눌렀을 때를 더한 모습: 보통은 웃으며 폴짝 뛰고, 배가 부르면 뛰지 못하고 배만 출렁인다.
    /// - Parameter time: 누른 뒤 지난 초
    static func tapped(_ time: Double, on pose: DuckPose) -> DuckPose {
        guard time >= 0, time < 1.1 else { return pose }
        var pose = pose
        if pose.fullness > 0.5 {
            let wobble = exp(-3.2 * time) * sin(15 * time)
            pose.bodyScaleX += 0.09 * wobble
            pose.bodyScaleY -= 0.07 * wobble
            pose.headLift -= 0.02 * wobble
            pose.eyes = .open
            return pose
        }
        pose.eyes = .closed
        // 웅크렸다가 뛰어올라 내려앉는다
        if time < 0.12 {
            pose.squash = 1 - 0.12 * smooth(time, 0, 0.12)
        } else if time < 0.46 {
            let air = (time - 0.12) / 0.34
            pose.hop = 0.26 * 4 * air * (1 - air)
            pose.squash = 0.88 + 0.2 * smooth(air, 0, 0.35) - 0.08 * smooth(air, 0.6, 1)
        } else {
            let settle = time - 0.46
            pose.squash = 1 - 0.12 * exp(-7 * settle) * sin(16 * settle)
        }
        return pose
    }

    // MARK: Helpers

    /// a 에서 b 사이에 0 → 1 로 부드럽게
    static func smooth(_ x: Double, _ a: Double, _ b: Double) -> Double {
        guard b > a else { return x < a ? 0 : 1 }
        let t = min(max((x - a) / (b - a), 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// a...b 동안만 1. 양 끝은 edge 초에 걸쳐 부드럽게
    static func bump(_ x: Double, _ a: Double, _ b: Double, edge: Double) -> Double {
        smooth(x, a, a + edge) * (1 - smooth(x, b - edge, b))
    }
}
