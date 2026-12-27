import Foundation

/// 화면 아래에 잠깐 뜨는 알림 (예: "삭제했어요" + 되돌리기). AppStore.showToast 로 띄운다.
struct Toast: Identifiable, Equatable {
    let id: UUID
    let message: String
    /// SF Symbol 이름 (선택)
    let systemImage: String?
    /// 있으면 "되돌리기" 버튼을 보여준다.
    let undo: (() -> Void)?
    /// 그 버튼에 적는 말
    let undoTitle: String
    /// 있으면 영수증으로 보여 준다 (새 지출·수입을 저장했을 때)
    let receipt: ToastReceipt?

    init(id: UUID = UUID(), message: String, systemImage: String? = nil, undo: (() -> Void)? = nil, undoTitle: String = "되돌리기", receipt: ToastReceipt? = nil) {
        self.id = id
        self.message = message
        self.systemImage = systemImage
        self.undo = undo
        self.undoTitle = undoTitle
        self.receipt = receipt
    }

    var hasUndo: Bool { undo != nil }

    static func == (lhs: Toast, rhs: Toast) -> Bool {
        lhs.id == rhs.id
    }
}

/// 영수증 토스트에 적는 것
struct ToastReceipt: Equatable {
    let title: String
    let amount: Won
    let kind: TransactionKind
}
