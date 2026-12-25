import SwiftUI

/// 우리 앱의 마스코트 오리. 가끔 눈을 깜빡이고, 누르면 웃으며 폴짝 뛴다.
/// 화면마다 넣지 않고 가계부의 예산 막대와 아무것도 없는 날, 두 곳에만 둔다 (사용자 요청 2026-12-26).
/// "동작 줄이기"를 켜 두면 움직이지 않는다.
///
///     StandingDuck(height: 58)
///     StandingDuck(height: 84, greets: true)   // 나타나면서 한 번 폴짝
struct StandingDuck: View {
    private let height: CGFloat
    private let greets: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBlinking = false
    @State private var isSmiling = false
    @State private var hops = 0

    /// - Parameters:
    ///   - height: 오리의 키
    ///   - greets: 나타날 때 한 번 폴짝 뛰며 인사할지
    init(height: CGFloat, greets: Bool = false) {
        self.height = height
        self.greets = greets
    }

    /// 그림(360 × 725)의 비율대로 구한 폭
    static func width(forHeight height: CGFloat) -> CGFloat {
        height * 360 / 725
    }

    var body: some View {
        picture("DuckStand")
            .overlay {
                // 같은 크기의 그림에 웃는 눈만 있다
                picture("DuckStandSmile")
                    .opacity(isBlinking || isSmiling ? 1 : 0)
            }
            .frame(width: StandingDuck.width(forHeight: height), height: height)
            .keyframeAnimator(initialValue: DuckHop(), trigger: hops) { [height] content, move in
                content
                    .scaleEffect(x: 2 - move.stretch, y: move.stretch, anchor: .bottom)
                    .offset(y: -move.lift * height)
            } keyframes: { _ in
                KeyframeTrack(\DuckHop.stretch) {
                    CubicKeyframe(0.88, duration: 0.12)
                    CubicKeyframe(1.08, duration: 0.14)
                    CubicKeyframe(1, duration: 0.16)
                    CubicKeyframe(0.93, duration: 0.09)
                    SpringKeyframe(1, duration: 0.3)
                }
                KeyframeTrack(\DuckHop.lift) {
                    LinearKeyframe(0, duration: 0.12)
                    CubicKeyframe(0.26, duration: 0.17)
                    CubicKeyframe(0, duration: 0.17)
                    LinearKeyframe(0, duration: 0.35)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                Haptics.lightImpact()
                hop()
            }
            .task {
                await live()
            }
            .accessibilityHidden(true)
    }

    private func picture(_ name: String) -> some View {
        Image(name)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
    }

    private func hop() {
        guard !reduceMotion else { return }
        hops += 1
        isSmiling = true
        let current = hops
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_100_000_000)
            // 그 사이에 또 뛰었으면 계속 웃는다
            if hops == current {
                isSmiling = false
            }
        }
    }

    /// 화면에 있는 동안 몇 초에 한 번씩 눈을 깜빡인다
    private func live() async {
        guard !reduceMotion else { return }
        if greets {
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            hop()
        }
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: UInt64.random(in: 2_600_000_000...5_200_000_000))
            guard !Task.isCancelled else { return }
            isBlinking = true
            try? await Task.sleep(nanoseconds: 140_000_000)
            isBlinking = false
        }
    }
}

/// 폴짝 뛰는 동안의 모습
private struct DuckHop {
    /// 세로로 늘어난 정도 (1 = 그대로, 가로는 반대로 줄어든다)
    var stretch: CGFloat = 1
    /// 떠오른 높이 (키의 몇 배)
    var lift: CGFloat = 0
}

/// 옆으로 옮겨 가는 동안 뒤뚱뒤뚱 걷는다. goal 에 닿으면 똑바로 선다.
struct DuckWalk: ViewModifier, Animatable {
    /// 지금 자리 (왼쪽 끝에서 pt)
    var position: CGFloat
    /// 걸어가서 설 자리
    let goal: CGFloat

    /// 한 걸음의 폭
    private let step: CGFloat = 9

    init(position: CGFloat, goal: CGFloat) {
        self.position = position
        self.goal = goal
    }

    var animatableData: CGFloat {
        get { position }
        set { position = newValue }
    }

    func body(content: Content) -> some View {
        // 다 와 갈수록 덜 흔들린다
        let sway = min(1, abs(goal - position) / 12)
        let swing = sin(position / step * .pi)
        content
            .rotationEffect(.degrees(Double(swing * sway) * 8), anchor: .bottom)
            .offset(x: position, y: -abs(swing) * sway * 3)
    }
}
