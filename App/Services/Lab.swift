import Foundation
import QuartzCore

/// 임시: 화면이 언제 얼마나 멈추는지 잰다. 이 가지에만 있다.
enum Lab {
    private static let queue = DispatchQueue(label: "lab.log")
    private static let file: UnsafeMutablePointer<FILE>? = fopen("/tmp/handal-ui/lab.txt", "a")

    static func mark(_ text: String) {
        let now = Date().timeIntervalSince1970
        queue.async {
            guard let file else { return }
            fputs(String(format: "%.3f ", now) + text + "\n", file)
            fflush(file)
        }
    }

    static func time<T>(_ name: String, _ work: () -> T) -> T {
        let start = CACurrentMediaTime()
        let result = work()
        let spent = (CACurrentMediaTime() - start) * 1000
        if spent > 2 { mark(name + String(format: " %.0fms", spent)) }
        return result
    }

    /// 0.03초마다 화면 일꾼에게 말을 걸어, 대답이 0.1초 넘게 늦으면 적는다
    static func watch() {
        mark("== start")
        Thread.detachNewThread {
            while true {
                let sent = CACurrentMediaTime()
                let wait = DispatchSemaphore(value: 0)
                DispatchQueue.main.async { wait.signal() }
                wait.wait()
                let spent = (CACurrentMediaTime() - sent) * 1000
                if spent > 100 { mark(String(format: "HANG %.0fms", spent)) }
                usleep(30_000)
            }
        }
    }
}
