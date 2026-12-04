import Foundation
import LocalAuthentication

/// Face ID / Touch ID 잠금. 생체 인증이 안 되면 기기 암호로 대신한다 (.deviceOwnerAuthentication).
@MainActor
final class AppLockService {
    static let shared = AppLockService()

    /// 인증 창에 보이는 문구
    static let defaultReason = "한달 잠금을 해제해요"

    /// "Face ID" / "Touch ID" / "암호"
    var biometryName: String {
        switch currentBiometry() {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .passcode: return "암호"
        }
    }

    /// 버튼에 쓸 SF Symbol: "faceid" / "touchid" / "lock.fill"
    var biometrySystemImage: String {
        switch currentBiometry() {
        case .faceID: return "faceid"
        case .touchID: return "touchid"
        case .passcode: return "lock.fill"
        }
    }

    /// 생체 인증 또는 기기 암호로 인증할 수 있는지 (기기 암호가 아예 없으면 false)
    var canAuthenticate: Bool {
        let context = LAContext()
        var error: NSError?
        return context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    /// 인증한다. 성공하면 true. 인증할 수 없는 기기이거나 취소하면 false.
    func authenticate(reason: String = AppLockService.defaultReason) async -> Bool {
        let context = LAContext()
        context.localizedCancelTitle = "취소"
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return false }
        return await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
                continuation.resume(returning: success)
            }
        }
    }

    // MARK: - Private

    private enum Biometry {
        case faceID
        case touchID
        case passcode
    }

    private func currentBiometry() -> Biometry {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return .passcode
        }
        let type = context.biometryType
        if type == .faceID { return .faceID }
        if type == .touchID { return .touchID }
        return .passcode
    }
}
