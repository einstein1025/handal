import SwiftUI
import UIKit

/// 화면 움직임 모음 (사용자 요청 2026-12-29: "아이폰 앱처럼, 밋밋하지 않게, 과하지 않게").
///
/// - 누르면 바로 작아지고, 손을 떼면 살짝 튕기며 돌아온다. 한 번 넘쳤다가 멈추는 정도까지만.
/// - 막대와 그래프는 처음 보일 때 한 번만 차오른다.
/// - 아이폰의 "동작 줄이기"를 켜면 크기나 자리가 움직이지 않는다
///   (`GrowingIn`, `pops`, 아래 전환들, 누름 버튼 스타일이 알아서 한다. 부르는 쪽에서 또 확인하지 않아도 된다).
enum Motion {
    /// 누르는 순간. 손가락을 바로 따라간다
    static let press: Animation = .spring(response: 0.18, dampingFraction: 0.9)
    /// 손을 뗀 뒤 제자리로, 고른 것이 톡 튀어나올 때
    static let bounce: Animation = .spring(response: 0.34, dampingFraction: 0.62)
    /// 화면 조각이나 줄이 들어오고 나갈 때
    static let settle: Animation = .spring(response: 0.38, dampingFraction: 0.86)
    /// 막대와 그래프가 차오를 때
    static let grow: Animation = .spring(response: 0.75, dampingFraction: 0.9)
}

/// 처음 보일 때 0에서 1로 차오르는 값을 내용에 넘겨 준다. 막대 길이나 선의 끝에 곱해서 쓴다.
/// 화면 밖에 미리 그려 둔 가계부 화면에서는 기다렸다가, 그 화면으로 넘어왔을 때 차오른다 (`isPageOnScreen`).
///
///     GrowingIn(delay: 0.05) { grown in
///         ProgressBar(progress: share * grown)
///     }
struct GrowingIn<Content: View>: View {
    private let delay: Double
    private let content: (Double) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isPageOnScreen) private var isPageOnScreen
    @State private var isShown = false

    init(delay: Double = 0, @ViewBuilder content: @escaping (Double) -> Content) {
        self.delay = delay
        self.content = content
    }

    var body: some View {
        content(isShown || reduceMotion ? 1 : 0)
            .onAppear {
                if isPageOnScreen { grow(after: delay) }
            }
            .onChange(of: isPageOnScreen) { _, isOnScreen in
                // 절반쯤 넘어왔을 때 불린다. 넘어가는 움직임이 멎은 다음에 차오르게 조금 더 기다린다
                if isOnScreen { grow(after: delay + 0.25) }
            }
    }

    private func grow(after seconds: Double) {
        guard !isShown else { return }
        withAnimation(reduceMotion ? nil : Motion.grow.delay(seconds)) {
            isShown = true
        }
    }
}

private struct PageOnScreenKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// 이 화면이 지금 보이는지. `LedgerPagePager` 가 미리 그려 둔 옆 화면에만 false 를 넘긴다
    var isPageOnScreen: Bool {
        get { self[PageOnScreenKey.self] }
        set { self[PageOnScreenKey.self] = newValue }
    }
}

extension View {
    /// 값이 바뀔 때마다 살짝 커졌다가 튕기며 돌아온다 (고른 아이콘, 새로 켠 칩). 처음 보일 때는 움직이지 않는다.
    func pops<Value: Equatable>(on value: Value, scale: CGFloat = 1.12) -> some View {
        modifier(PopModifier(trigger: value, scale: scale))
    }
}

private struct PopModifier<Value: Equatable>: ViewModifier {
    let trigger: Value
    let scale: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .phaseAnimator([false, true], trigger: trigger) { view, isBig in
                view.scaleEffect(isBig && !reduceMotion ? scale : 1)
            } animation: { isBig in
                isBig ? .spring(response: 0.16, dampingFraction: 0.8) : .spring(response: 0.32, dampingFraction: 0.5)
            }
    }
}

/// "동작 줄이기"를 켜면 모두 제자리에서 옅어지기만 한다
@MainActor
extension AnyTransition {
    /// 먼저 있던 화면이 얼른 비켜난다. 천천히 사라지면 새 화면의 글자와 겹쳐 지저분해 보인다
    static var quickFade: AnyTransition { .opacity.animation(.easeOut(duration: 0.12)) }

    /// 요약·내역·분석처럼 옆으로 나란한 화면이 바뀔 때: 가는 쪽에서 조금 밀려 들어온다
    static func sideStep(forward: Bool) -> AnyTransition {
        if UIAccessibility.isReduceMotionEnabled { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(x: forward ? 22 : -22)),
            removal: .quickFade
        )
    }

    /// 목록에 줄이 새로 생길 때: 위에서 살짝 내려오며 나타난다
    static var dropIn: AnyTransition {
        if UIAccessibility.isReduceMotionEnabled { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .offset(y: -10)).combined(with: .scale(scale: 0.97, anchor: .top)),
            removal: .opacity
        )
    }

    /// 고른 표시(체크)나 새로 넣은 카드가 제자리에서 톡 커지며 나타날 때
    static func popIn(from scale: CGFloat = 0.4) -> AnyTransition {
        if UIAccessibility.isReduceMotionEnabled { return .opacity }
        return .scale(scale: scale).combined(with: .opacity)
    }
}
