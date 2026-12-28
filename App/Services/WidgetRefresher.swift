import UIKit
import WidgetKit

/// 위젯 타임라인 새로고침. 짧은 시간에 여러 번 불러도 마지막 한 번만 (약 0.3초 뒤) 실행한다.
@MainActor
final class WidgetRefresher {
    static let shared = WidgetRefresher()

    private var pendingTask: Task<Void, Never>?
    private var reminder: Task<Void, Never>?
    /// 앱을 닫은 뒤 잠깐 더 일할 수 있게 받은 시간
    private var extraTime = UIBackgroundTaskIdentifier.invalid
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

    /// 앱 화면이 가려진 채 1초가 지나면 한다. 그 전에 앱이 다시 앞에 오거나 뒤로 가면 하지 않는다.
    func ifStillCovered(_ action: @escaping () -> Void) {
        stopReminding()
        reminder = Task {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            guard !Task.isCancelled else { return }
            action()
        }
    }

    /// 앱을 닫은 뒤 오리 위젯이 영수증을 받아 갈 때까지 몇 번 더 부탁한다.
    /// 위젯을 눌러 앱을 열었을 때 아이폰이 새로 고침을 30초쯤 미루기도 한다.
    func remindDuck(until hasStarted: @escaping () -> Bool) {
        stopReminding()
        extraTime = UIApplication.shared.beginBackgroundTask { [weak self] in
            self?.stopReminding()
        }
        reminder = Task { [weak self] in
            for seconds in [4, 8, 10] {
                try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
                guard !Task.isCancelled else { return }
                if hasStarted() { break }
                WidgetCenter.shared.reloadTimelines(ofKind: DuckMealStore.widgetKind)
            }
            self?.stopReminding()
        }
    }

    func stopReminding() {
        reminder?.cancel()
        reminder = nil
        guard extraTime != .invalid else { return }
        UIApplication.shared.endBackgroundTask(extraTime)
        extraTime = .invalid
    }
}
