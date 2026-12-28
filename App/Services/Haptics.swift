import UIKit

/// 짧은 진동 피드백. 뷰에서는 SwiftUI `.sensoryFeedback` 을 우선 쓰고, 그게 어려운 곳(비동기 처리 끝 등)에서 쓴다.
@MainActor
enum Haptics {
    /// 저장 완료
    static func success() {
        Lab.time("haptic success") { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    }

    /// 삭제·경고
    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    /// 실패
    static func error() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }

    /// 선택 변경 (달 넘김, 칩 선택)
    static func selection() {
        Lab.time("haptic selection") { UISelectionFeedbackGenerator().selectionChanged() }
    }

    /// 가벼운 탭
    static func lightImpact() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}
