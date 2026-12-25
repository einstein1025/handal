import SwiftUI
import UIKit

/// 작성 중이라 닫히지 않는 창을 아래로 밀었을 때를 알려 준다.
///
/// SwiftUI 의 `interactiveDismissDisabled` 는 창이 닫히지 않게만 하고 아무 말도 해 주지 않아서,
/// 밀어도 반응이 없는 고장 난 창처럼 보인다. 아이폰 기본 캘린더처럼 "버릴까요?"를 묻는 데 쓴다.
///
///     .interactiveDismissDisabled(isDirty)
///     .background { EditorDismissAttemptObserver { isConfirming = true } }
struct EditorDismissAttemptObserver: UIViewControllerRepresentable {
    let onAttempt: () -> Void

    func makeCoordinator() -> EditorDismissAttemptRelay {
        EditorDismissAttemptRelay()
    }

    func makeUIViewController(context: Context) -> EditorDismissAttemptController {
        context.coordinator.onAttempt = onAttempt
        return EditorDismissAttemptController(relay: context.coordinator)
    }

    func updateUIViewController(_ controller: EditorDismissAttemptController, context: Context) {
        context.coordinator.onAttempt = onAttempt
        controller.connect()
    }

    static func dismantleUIViewController(
        _ controller: EditorDismissAttemptController,
        coordinator: EditorDismissAttemptRelay
    ) {
        coordinator.disconnect()
    }
}

/// 화면에는 아무것도 그리지 않고, 자기가 들어 있는 시트를 찾아 `EditorDismissAttemptRelay` 를 이어 준다.
final class EditorDismissAttemptController: UIViewController {
    private let relay: EditorDismissAttemptRelay

    init(relay: EditorDismissAttemptRelay) {
        self.relay = relay
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        connect()
    }

    /// 이 화면을 띄운 시트에 이어 준다 (이미 이어져 있으면 아무것도 하지 않는다).
    func connect() {
        var top: UIViewController = self
        while let parent = top.parent {
            top = parent
        }
        // 띄워진 화면이 아닐 때 presentationController 를 읽으면 새로 만들어지므로 먼저 확인한다
        guard top !== self, top.presentingViewController != nil,
              let presentation = top.presentationController else { return }
        relay.connect(to: presentation)
    }
}

/// 시트의 대리자 자리에 끼어들어 "닫으려고 했다"만 듣고, 나머지는 모두 원래 대리자(SwiftUI)에게 넘긴다.
final class EditorDismissAttemptRelay: NSObject, UIAdaptivePresentationControllerDelegate {
    var onAttempt: () -> Void = {}

    private weak var presentation: UIPresentationController?
    /// SwiftUI 가 넣어 둔 원래 대리자. 메인 스레드에서만 쓴다.
    nonisolated(unsafe) private weak var original: NSObject?

    func connect(to presentation: UIPresentationController) {
        let current = presentation.delegate
        guard current !== self else { return }
        if let current {
            // 넘겨줄 수 없는 대리자라면 끼어들지 않는다 (시트가 닫힌 것을 SwiftUI 가 모르게 되면 안 된다)
            guard let object = current as? NSObject else { return }
            original = object
        } else {
            original = nil
        }
        presentation.delegate = self
        self.presentation = presentation
    }

    /// 원래 대리자를 되돌려 놓는다.
    func disconnect() {
        guard let presentation, presentation.delegate === self else { return }
        presentation.delegate = original as? UIAdaptivePresentationControllerDelegate
        self.presentation = nil
    }

    func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
        (original as? UIAdaptivePresentationControllerDelegate)?
            .presentationControllerDidAttemptToDismiss?(presentationController)
        onAttempt()
    }

    // MARK: Forwarding

    nonisolated override func responds(to aSelector: Selector!) -> Bool {
        if super.responds(to: aSelector) { return true }
        return original?.responds(to: aSelector) ?? false
    }

    nonisolated override func forwardingTarget(for aSelector: Selector!) -> Any? {
        if let original, original.responds(to: aSelector) { return original }
        return super.forwardingTarget(for: aSelector)
    }
}
