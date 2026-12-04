import Foundation
import WidgetKit

/// 위젯 타임라인 새로고침. 짧은 시간에 여러 번 불러도 마지막 한 번만 (약 0.3초 뒤) 실행한다.
@MainActor
final class WidgetRefresher {
    static let shared = WidgetRefresher()

    private var pendingTask: Task<Void, Never>?
    private let delayNanoseconds: UInt64 = 300_000_000

    /// 잠시 뒤 모든 위젯을 새로고침한다 (디바운스).
    func reload() {
        pendingTask?.cancel()
        let delay = delayNanoseconds
        pendingTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delay)
            guard !Task.isCancelled else { return }
            WidgetCenter.shared.reloadAllTimelines()
            self?.pendingTask = nil
        }
    }

    /// 바로 새로고침한다.
    func reloadNow() {
        pendingTask?.cancel()
        pendingTask = nil
        WidgetCenter.shared.reloadAllTimelines()
    }
}
