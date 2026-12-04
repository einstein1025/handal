import Foundation

/// 화면 아래에 잠깐 뜨는 알림 (예: "삭제했어요" + 되돌리기). AppStore.showToast 로 띄운다.
struct Toast: Identifiable, Equatable {
    let id: UUID
    let message: String
    /// SF Symbol 이름 (선택)
    let systemImage: String?
    /// 있으면 "되돌리기" 버튼을 보여준다.
    let undo: (() -> Void)?

    init(id: UUID = UUID(), message: String, systemImage: String? = nil, undo: (() -> Void)? = nil) {
        self.id = id
        self.message = message
        self.systemImage = systemImage
        self.undo = undo
    }

    var hasUndo: Bool { undo != nil }

    static func == (lhs: Toast, rhs: Toast) -> Bool {
        lhs.id == rhs.id
    }
}
