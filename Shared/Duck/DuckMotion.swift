import CoreGraphics
import Foundation

// 예산 막대 위 오리의 움직임을 시간으로 계산한다. 그리는 일은 StandingDuck 이 한다. 위젯에서는 멈춘 모습만 쓴다 (DuckMeal).
// 쓴 만큼 걸어가면서 배가 불러 온다: 순둥한 오리 → 배가 볼록한 오리 → 땀 흘리는 오리 → 기절한 오리 (사용자 요청 2026-12-28).

// MARK: - Look

/// 예산을 쓴 만큼 달라지는 오리의 모습
enum DuckLook: CaseIterable, Hashable {
    /// 0~49%: 평소의 순둥한 오리
    case calm
    /// 50~79%: 배가 볼록해지고 만족스러운 오리
    case full
    /// 80~100%: 땀을 흘리며 힘들어하는 오리
    case tired
    /// 100% 넘음: 배가 너무 불러 기절한 오리
    case fainted

    /// 모습이 바뀌는 자리
    static let marks: [Double] = [0.5, 0.8]

    /// 쓴 비율의 모습. 예산을 넘으면 기절한다.
    init(spent ratio: Double) {
        self = ratio > 1 ? .fainted : DuckLook(walkedTo: ratio)
    }

    /// 서 있거나 걷는 동안의 모습. 기절은 다 온 뒤에만 한다.
    init(walkedTo ratio: Double) {
        if ratio < DuckLook.marks[0] {
            self = .calm
        } else if ratio < DuckLook.marks[1] {
            self = .full
        } else {
            self = .tired
        }
    }
}

// MARK: - Pose

/// 오리의 한 순간 모습. 길이는 모두 오리 키의 몇 배인지로, 각도는 도로 적는다 (시계 방향이 +).
struct DuckPose: Equatable {
    var look: DuckLook = .calm
    /// 발을 뗀 정도 0...1
    var leftFoot: Double = 0
    var rightFoot: Double = 0
    /// 몸이 옆으로 기운 각도
    var roll: Double = 0
    /// 머리가 기운 각도와 옆으로·위로 움직인 거리
    var headTilt: Double = 0
    var headShift: Double = 0
    var headLift: Double = 0
    /// 몸이 떠오른 높이 (걸을 때의 들썩임)
    var bob: Double = 0
    /// 숨 쉴 때 배가 늘어난 정도
    var bodyScaleX: Double = 1
    var bodyScaleY: Double = 1
    /// 팔을 바깥으로 벌린 각도. 배가 볼록한 오리는 왼팔로 배를 두드린다.
    var leftArm: Double = 0
    var rightArm: Double = 0
    /// 눈을 감았는지 (순둥한 오리만. 나머지는 그림의 눈 그대로)
    var isBlinking = false
    /// 입을 벌렸는지 (순둥한 오리와 배가 볼록한 오리만. 힘든 오리는 늘 벌리고 있다). 위젯에서 영수증을 먹을 때 쓴다.
    var isMouthOpen = false
    /// 땀방울이 흘러내린 정도 0...1 (nil 이면 없다)
    var bigSweat: Double? = nil
    var smallSweat: Double? = nil
    /// 뒤로 넘어간 정도 0(서 있음)...1(누움)
    var fall: Double = 0
    /// 누운 오리가 발을 까딱인 각도
    var nearKick: Double = 0
    var farKick: Double = 0
    /// 뛰어오른 높이와 눌린 정도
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

    /// `travel` 이 place 에 닿는 때 0...1
    static func arrival(at place: Double) -> Double {
        var early = 0.0
        var late = 1.0
        for _ in 0..<24 {
            let middle = (early + late) / 2
            if travel(middle) < place { early = middle } else { late = middle }
        }
        return late
    }

    /// 걷는 동안: 발을 번갈아 떼고, 딛는 발 쪽으로 몸이 기운다. 머리는 반 박자 늦게 따라온다.
    /// 배가 부를수록 크게 뒤뚱거리고 발은 덜 떨어진다.
    /// - Parameters:
    ///   - elapsed: 걷기 시작한 뒤 지난 초
    ///   - duration: 다 걷는 데 걸리는 초
    ///   - look: 지금 자리의 모습
    static func walking(elapsed: Double, duration: Double, look: DuckLook = .calm) -> DuckPose {
        var pose = DuckPose()
        pose.look = look
        guard elapsed > 0, elapsed < duration else { return pose }
        let phase = elapsed * stepsPerSecond * .pi
        let swing = sin(phase)
        let strength = smooth(elapsed, 0, 0.25) * (1 - smooth(elapsed, duration - 0.3, duration))
        let lift: Double
        let sway: Double
        switch look {
        case .calm:
            lift = 1
            sway = 4.5
            pose.leftArm = (4 + 7 * swing) * strength
            pose.rightArm = (4 - 7 * swing) * strength
        case .full:
            lift = 0.85
            sway = 6.5
            pose.bodyScaleX = 1 + 0.02 * abs(swing) * strength
        case .tired, .fainted:
            lift = 0.6
            sway = 5.5
            pose.headLift = -0.012 * strength
            pose.bigSweat = (elapsed / 1.1).truncatingRemainder(dividingBy: 1)
            pose.smallSweat = (elapsed / 1.1 + 0.5).truncatingRemainder(dividingBy: 1)
        }
        pose.leftFoot = max(0, swing) * strength * lift
        pose.rightFoot = max(0, -swing) * strength * lift
        pose.roll = swing * sway * strength
        pose.bob = abs(swing) * 0.016 * strength * lift
        pose.headTilt = -sin(phase - 0.7) * sway * 0.75 * strength
        pose.bodyScaleY = 1 - 0.01 * cos(phase * 2) * strength
        return pose
    }

    /// 다 와서 쉬는 동안
    /// - Parameter time: 다 온 뒤 지난 초
    static func resting(_ time: Double, look: DuckLook) -> DuckPose {
        switch look {
        case .calm: return calm(max(0, time))
        case .full: return full(max(0, time))
        case .tired: return tired(max(0, time))
        case .fainted: return fainted(max(0, time))
        }
    }

    /// 순둥한 오리: 숨을 쉬고, 가끔 눈을 깜빡이고, 이쪽저쪽 갸웃하고, 제자리에서 발을 구르며 팔을 파닥인다.
    private static func calm(_ t: Double) -> DuckPose {
        var pose = DuckPose()
        let breath = (1 - cos(2 * .pi * t / 3.2)) / 2
        pose.bodyScaleY = 1 + 0.018 * breath
        pose.bodyScaleX = 1 + 0.008 * breath
        pose.headLift = 0.008 * breath
        pose.leftArm = 2 * breath
        pose.rightArm = 2 * breath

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
        let flap = 11 * (1 - cos(2 * .pi * (c - 10.6) / 0.28)) * shuffle
        pose.leftArm += flap
        pose.rightArm += flap

        // 다 왔을 때 한 번 웃고, 그 뒤로는 가끔 깜빡인다
        let blinks: [Double] = [1.6, 1.95, 5.8, 9.7, 12.5]
        pose.isBlinking = t < 1.1 || blinks.contains(where: { c > $0 && c < $0 + 0.13 })
        return pose
    }

    /// 배가 볼록한 오리: 흐뭇하게 고개를 흔들다가 배를 통통통 두드린다. 두드릴 때마다 배가 출렁인다.
    private static func full(_ t: Double) -> DuckPose {
        var pose = DuckPose()
        pose.look = .full
        let breath = (1 - cos(2 * .pi * t / 3.6)) / 2
        pose.bodyScaleY = 1 + 0.02 * breath
        pose.bodyScaleX = 1 + 0.014 * breath
        pose.headLift = 0.008 * breath
        let sway = sin(2 * .pi * t / 5.2)
        pose.headTilt = 3 * sway
        pose.headShift = 0.006 * sway
        pose.roll = -1.4 * sin(2 * .pi * (t - 0.4) / 5.2)

        // 0.9초부터 5.6초마다 세 번씩
        let c = t.truncatingRemainder(dividingBy: 5.6)
        for pat in 0..<3 {
            let hit = 1.15 + Double(pat) * 0.42
            // 팔을 들었다가 내려친다
            pose.leftArm += 13 * smooth(c, hit - 0.27, hit - 0.09) * (1 - smooth(c, hit - 0.09, hit))
            let after = c - hit
            if after > 0, after < 1.2 {
                let wobble = exp(-6 * after) * sin(20 * after)
                pose.bodyScaleX += 0.045 * wobble
                pose.bodyScaleY -= 0.03 * wobble
                pose.headLift -= 0.006 * wobble
            }
        }
        return pose
    }

    /// 힘든 오리: 배로 가쁘게 숨을 쉬며 땀을 흘린다. 가끔 뒤뚱거린다.
    private static func tired(_ t: Double) -> DuckPose {
        var pose = DuckPose()
        pose.look = .tired
        // 들이쉬기는 짧게, 내쉬기는 길게
        let u = t.truncatingRemainder(dividingBy: 1.7) / 1.7
        let breath = u < 0.38 ? smooth(u, 0, 0.38) : 1 - smooth(u, 0.38, 1)
        let settled = smooth(t, 0, 0.5)
        let sway = sin(2 * .pi * t / 4.6)
        pose.bodyScaleY = 1 + 0.03 * breath * settled
        pose.bodyScaleX = 1 + 0.035 * breath * settled
        pose.headLift = (0.016 * breath - 0.006) * settled
        pose.headTilt = 2.4 * sway * settled
        pose.roll = 2 * sway * settled

        let c = t.truncatingRemainder(dividingBy: 8)
        let stagger = bump(c, 6.2, 7.2, edge: 0.2)
        let swing = sin(.pi * (c - 6.2) / 0.33)
        pose.leftFoot = max(0, swing) * stagger * 0.5
        pose.rightFoot = max(0, -swing) * stagger * 0.5
        pose.roll += swing * 3 * stagger

        pose.bigSweat = (t / 2.4).truncatingRemainder(dividingBy: 1)
        pose.smallSweat = (t / 2.4 + 0.55).truncatingRemainder(dividingBy: 1)
        return pose
    }

    /// 휘청이다가 넘어지기 시작하는 때와 바닥에 닿는 때 (초)
    static let fallStart = 0.75
    static let landing = 1.15

    /// 기절하는 오리: 앞뒤로 휘청이다가 뒤로 벌러덩 넘어간다. 누워서는 배만 크게 오르내리고 가끔 발을 까딱인다.
    private static func fainted(_ t: Double) -> DuckPose {
        if t < landing {
            var pose = tired(t)
            let wobble = min(t / fallStart, 1)
            pose.roll = 7 * wobble * sin(2 * .pi * wobble)
            pose.headTilt = 8 * wobble * sin(2 * .pi * wobble - 0.8)
            pose.bodyScaleX = 1 + 0.05 * wobble
            pose.leftFoot = 0
            pose.rightFoot = 0
            let k = max(0, (t - fallStart) / (landing - fallStart))
            pose.fall = k * k
            return pose
        }
        var pose = DuckPose()
        pose.look = .fainted
        pose.fall = 1
        let s = t - landing
        // 쿵 하고 눌렸다가 튀어 오르고, 발이 덩달아 들린다
        pose.squash = 1 - 0.2 * exp(-7 * s) * cos(18 * s)
        let shake = exp(-4 * s) * sin(17 * s)
        pose.nearKick = -16 * shake
        pose.farKick = -20 * shake

        let settled = smooth(s, 0.5, 1.2)
        let u = s.truncatingRemainder(dividingBy: 3.4) / 3.4
        let breath = u < 0.4 ? smooth(u, 0, 0.4) : 1 - smooth(u, 0.4, 1)
        pose.bodyScaleY = 1 + 0.06 * breath * settled
        pose.bodyScaleX = 1 + 0.012 * breath * settled
        pose.headTilt = 1.4 * breath * settled

        let c = s.truncatingRemainder(dividingBy: 6.5)
        pose.farKick += 11 * bump(c, 3, 3.9, edge: 0.15) * sin(2 * .pi * (c - 3) / 0.3)
        pose.nearKick += 9 * bump(c, 5, 5.6, edge: 0.15) * sin(2 * .pi * (c - 5) / 0.3)
        return pose
    }

    /// 움직임을 줄였을 때의 모습
    static func still(_ look: DuckLook) -> DuckPose {
        var pose = DuckPose()
        pose.look = look
        if look == .tired {
            pose.bigSweat = 0.25
            pose.smallSweat = 0.25
        }
        pose.fall = look == .fainted ? 1 : 0
        return pose
    }

    /// 하던 몸짓을 거두고 바로 서는 모습. 누워 있었으면 일어난다.
    /// - Parameter progress: 0(하던 몸짓 그대로)...1(바로 섬)
    static func easing(_ before: DuckPose, by progress: Double) -> DuckPose {
        let left = 1 - progress
        var pose = DuckPose()
        pose.look = before.look
        pose.leftFoot = before.leftFoot * left
        pose.rightFoot = before.rightFoot * left
        pose.roll = before.roll * left
        pose.headTilt = before.headTilt * left
        pose.headShift = before.headShift * left
        pose.headLift = before.headLift * left
        pose.bob = before.bob * left
        pose.bodyScaleX = 1 + (before.bodyScaleX - 1) * left
        pose.bodyScaleY = 1 + (before.bodyScaleY - 1) * left
        pose.leftArm = before.leftArm * left
        pose.rightArm = before.rightArm * left
        pose.fall = before.fall * left
        pose.squash = 1 + (before.squash - 1) * left
        return pose
    }

    /// 모습이 바뀔 때를 더한 모습: 움츠렸다가 통 하고 부풀면서 다음 모습이 된다.
    /// - Parameter time: 바뀌는 순간에서 지난 초 (바뀌기 직전은 음수)
    static func changing(_ time: Double, on pose: DuckPose) -> DuckPose {
        guard time > -0.14, time < 0.8 else { return pose }
        var pose = pose
        let dip = time < 0 ? smooth(time, -0.14, 0) : exp(-6 * time) * cos(16 * time)
        pose.squash -= 0.13 * dip
        return pose
    }

    /// 눌렀을 때를 더한 모습: 순둥하면 웃으며 폴짝, 배가 볼록하면 살짝 뛰며 출렁, 힘들면 배만 출렁, 누워 있으면 발을 버둥거린다.
    /// - Parameters:
    ///   - time: 누른 뒤 지난 초
    ///   - start: 누른 순간의 모습. 뛰는 사이에 모습이 바뀌어도 뛰던 높이 그대로 내려온다.
    static func tapped(_ time: Double, as start: DuckLook? = nil, on pose: DuckPose) -> DuckPose {
        guard time >= 0, time < 1.1 else { return pose }
        var pose = pose
        let wobble = exp(-3.2 * time) * sin(15 * time)
        switch start ?? pose.look {
        case .calm: jump(time, height: 0.24, on: &pose)
        case .full: jump(time, height: 0.1, on: &pose)
        case .tired, .fainted: break
        }
        switch pose.look {
        case .calm:
            pose.isBlinking = true
            let flap = 32 * bump(time, 0.06, 0.62, edge: 0.12)
            pose.leftArm += flap
            pose.rightArm += flap
        case .full:
            pose.bodyScaleX += 0.06 * wobble
            pose.bodyScaleY -= 0.045 * wobble
        case .tired:
            pose.bodyScaleX += 0.07 * wobble
            pose.bodyScaleY -= 0.055 * wobble
            pose.headLift -= 0.02 * wobble
        case .fainted:
            pose.bodyScaleY -= 0.09 * wobble
            pose.nearKick += 16 * wobble
            pose.farKick -= 18 * wobble
        }
        return pose
    }

    /// 웅크렸다가 뛰어올라 내려앉는다
    private static func jump(_ time: Double, height: Double, on pose: inout DuckPose) {
        if time < 0.12 {
            pose.squash *= 1 - 0.12 * smooth(time, 0, 0.12)
        } else if time < 0.46 {
            let air = (time - 0.12) / 0.34
            pose.hop = height * 4 * air * (1 - air)
            pose.squash *= 0.88 + 0.2 * smooth(air, 0, 0.35) - 0.08 * smooth(air, 0.6, 1)
        } else {
            let settle = time - 0.46
            pose.squash *= 1 - 0.12 * exp(-7 * settle) * sin(16 * settle)
        }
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
