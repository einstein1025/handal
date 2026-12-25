import SwiftUI
import UIKit
import XCTest
@testable import Handal

/// 작성 중인 창을 아래로 밀었을 때 "작성 중인 내용이 있어요"를 묻는 부분
@MainActor
final class EditorDismissAttemptTests: XCTestCase {
    /// SwiftUI 가 시트에 넣어 두는 대리자 흉내
    private final class SheetOwner: NSObject, UIAdaptivePresentationControllerDelegate {
        var dismissCount = 0

        func presentationControllerShouldDismiss(_ presentationController: UIPresentationController) -> Bool {
            false
        }

        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
            dismissCount += 1
        }
    }

    func testRelayReportsAttemptAndForwardsTheRest() {
        let presentation = UIPresentationController(
            presentedViewController: UIViewController(),
            presenting: UIViewController()
        )
        let owner = SheetOwner()
        presentation.delegate = owner
        let relay = EditorDismissAttemptRelay()
        var attempts = 0
        relay.onAttempt = { attempts += 1 }

        relay.connect(to: presentation)
        relay.connect(to: presentation)
        XCTAssertTrue(presentation.delegate === relay)

        presentation.delegate?.presentationControllerDidAttemptToDismiss?(presentation)
        XCTAssertEqual(attempts, 1)
        // 나머지는 원래 대리자가 그대로 받는다 (시트가 닫힌 것을 SwiftUI 가 알아야 한다)
        XCTAssertEqual(presentation.delegate?.presentationControllerShouldDismiss?(presentation), false)
        presentation.delegate?.presentationControllerDidDismiss?(presentation)
        XCTAssertEqual(owner.dismissCount, 1)

        relay.disconnect()
        XCTAssertTrue(presentation.delegate === owner)
    }

    /// 진짜 시트에서: 작성 중인 창을 닫으려고 하면 확인 창이 뜬다
    func testDirtySheetAsksWhenPulledDown() async throws {
        let scene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "앱 화면이 없어요"
        )
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .normal + 1
        let root = UIHostingController(rootView: DirtySheetHost().environment(AppRouter()))
        window.rootViewController = root
        window.makeKeyAndVisible()
        defer {
            root.dismiss(animated: false)
            window.isHidden = true
        }

        try await waitUntil("시트가 떠서 이어졌어요") {
            root.presentedViewController?.presentationController?.delegate is EditorDismissAttemptRelay
        }
        let sheet = try XCTUnwrap(root.presentedViewController)
        let presentation = try XCTUnwrap(sheet.presentationController)
        XCTAssertNil(sheet.presentedViewController)

        presentation.delegate?.presentationControllerDidAttemptToDismiss?(presentation)
        try await waitUntil("확인 창이 떴어요") {
            sheet.presentedViewController != nil
        }
    }

    private func waitUntil(_ what: String, _ condition: () -> Bool) async throws {
        for _ in 0..<100 {
            if condition() { return }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        XCTFail("10초 안에 일어나지 않음: " + what)
    }
}

private struct DirtySheetHost: View {
    var body: some View {
        Color.clear
            .sheet(isPresented: .constant(true)) {
                NavigationStack {
                    Text("작성 중")
                        .editorDiscardGuard(isDirty: true) {}
                }
            }
    }
}
