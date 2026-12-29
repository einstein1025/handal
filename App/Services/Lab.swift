import SwiftUI
import Darwin
import Foundation
import QuartzCore

/// 임시: 화면이 언제 얼마나 멈추는지, 그동안 무엇을 하는지 잰다. 이 가지에만 있다.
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

    /// 0.03초마다 화면 일꾼에게 말을 걸어, 대답이 0.1초 넘게 늦으면 적는다. 실제로 계산한 시간(cpu)도 함께
    static func watch() {
        LabStacks.prepare()
        mark("== start")
        Thread.detachNewThread {
            var x: UInt64 = 88172645463325252
            let t = CACurrentMediaTime()
            for _ in 0..<50_000_000 { x ^= x << 13; x ^= x >> 7; x ^= x << 17 }
            mark(String(format: "bench %.0fms ", (CACurrentMediaTime() - t) * 1000) + String(x % 10))
            while true {
                let sent = CACurrentMediaTime()
                let cpu = LabStacks.mainCPU()
                let wait = DispatchSemaphore(value: 0)
                DispatchQueue.main.async { wait.signal() }
                wait.wait()
                let spent = (CACurrentMediaTime() - sent) * 1000
                if spent > 60 { mark(String(format: "HANG %.0fms cpu %.0fms", spent, LabStacks.mainCPU() - cpu)) }
                usleep(20_000)
            }
        }
    }
}

@_silgen_name("swift_demangle")
private func labDemangle(
    _ name: UnsafePointer<CChar>?, _ length: Int, _ out: UnsafeMutablePointer<CChar>?, _ size: UnsafeMutablePointer<Int>?, _ flags: UInt32
) -> UnsafeMutablePointer<CChar>?

/// 화면 일꾼이 무엇을 하는지 4ms 마다 들여다본다
enum LabStacks {
    nonisolated(unsafe) private static var main: thread_t = 0
    nonisolated(unsafe) private static var low: UInt = 0
    nonisolated(unsafe) private static var high: UInt = 0
    nonisolated(unsafe) private static var busy = false
    nonisolated(unsafe) private static var number = 0

    static func prepare() {
        main = mach_thread_self()
        let me = pthread_self()
        high = UInt(bitPattern: pthread_get_stackaddr_np(me))
        low = high - UInt(pthread_get_stacksize_np(me))
    }

    static func mainCPU() -> Double {
        var info = thread_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<thread_basic_info>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { thread_info(main, thread_flavor_t(THREAD_BASIC_INFO), $0, &count) }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        return Double(info.user_time.seconds + info.system_time.seconds) * 1000
            + Double(info.user_time.microseconds + info.system_time.microseconds) / 1000
    }

    /// 지금부터 seconds 동안 들여다보고 stack-번호-이름.txt 로 적는다
    static func watch(_ name: String, seconds: Double = 3) {
        guard !busy else { return }
        busy = true
        number += 1
        let label = String(number) + "-" + name
        Lab.mark("window " + label)
        let cpu = mainCPU()
        Thread.detachNewThread {
            let depth = 1200
            let buffer = UnsafeMutablePointer<UInt>.allocate(capacity: depth)
            var stacks: [[UInt]] = []
            stacks.reserveCapacity(2000)
            let start = CACurrentMediaTime()
            var last = mainCPU()
            var worked: [Double] = []
            while CACurrentMediaTime() - start < seconds {
                let n = grab(buffer, depth)
                if n > 0 { stacks.append(Array(UnsafeBufferPointer(start: buffer, count: n))) }
                let now = mainCPU()
                worked.append(now - last)
                last = now
                usleep(3_000)
            }
            Lab.mark(String(format: "window end %@ cpu %.0fms samples %d", label, mainCPU() - cpu, stacks.count))
            report(label, stacks, worked.reduce(0, +))
            buffer.deallocate()
            busy = false
        }
    }

    private static func grab(_ buffer: UnsafeMutablePointer<UInt>, _ depth: Int) -> Int {
        guard thread_suspend(main) == KERN_SUCCESS else { return 0 }
        defer { thread_resume(main) }
        var state = arm_thread_state64_t()
        var count = mach_msg_type_number_t(MemoryLayout<arm_thread_state64_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &state) { p in
            p.withMemoryRebound(to: natural_t.self, capacity: Int(count)) { thread_get_state(main, thread_state_flavor_t(ARM_THREAD_STATE64), $0, &count) }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        var n = 0
        buffer[n] = UInt(state.__pc); n += 1
        var fp = UInt(state.__fp)
        while n < depth, fp >= low, fp + 16 <= high, fp % 8 == 0, let p = UnsafePointer<UInt>(bitPattern: fp) {
            let next = p[0]
            let back = p[1] & 0x0000_007F_FFFF_FFFF
            if back == 0 { break }
            buffer[n] = back; n += 1
            if next <= fp { break }
            fp = next
        }
        return n
    }

    private final class Node {
        var count = 0
        var kids: [String: Node] = [:]
    }

    private static func report(_ label: String, _ stacks: [[UInt]], _ worked: Double) {
        var names: [UInt: String] = [:]
        func name(_ pc: UInt) -> String {
            if let known = names[pc] { return known }
            var info = Dl_info()
            var text = "?"
            if dladdr(UnsafeRawPointer(bitPattern: pc), &info) != 0 {
                let image = info.dli_fname.map { String(cString: $0).split(separator: "/").last.map(String.init) ?? "" } ?? ""
                if let raw = info.dli_sname {
                    if let nice = labDemangle(raw, strlen(raw), nil, nil, 0) {
                        text = String(cString: nice); free(nice)
                    } else { text = String(cString: raw) }
                }
                text = image + " " + String(text.prefix(170))
            }
            names[pc] = text
            return text
        }
        let root = Node()
        var inclusive: [String: Int] = [:]
        var own: [String: Int] = [:]
        for stack in stacks {
            var seen = Set<String>()
            var node = root
            root.count += 1
            for (i, pc) in stack.enumerated().reversed() {
                let text = name(i == 0 ? pc : pc - 4)
                let next = node.kids[text] ?? Node()
                node.kids[text] = next
                next.count += 1
                node = next
                if seen.insert(text).inserted { inclusive[text, default: 0] += 1 }
                if i == 0 { own[text, default: 0] += 1 }
            }
        }
        var out = "== " + label + " samples " + String(stacks.count) + String(format: " cpu %.0fms\n", worked)
        out += "-- app functions\n"
        for (k, v) in inclusive.filter({ $0.key.hasPrefix("Handal") }).sorted(by: { $0.value > $1.value }).prefix(80) { out += "\(v) \(k)\n" }
        out += "-- self\n"
        for (k, v) in own.sorted(by: { $0.value > $1.value }).prefix(50) { out += "\(v) \(k)\n" }
        out += "-- all\n"
        for (k, v) in inclusive.sorted(by: { $0.value > $1.value }).prefix(260) { out += "\(v) \(k)\n" }
        out += "-- tree\n"
        func dump(_ node: Node, _ level: Int) {
            for (k, v) in node.kids.sorted(by: { $0.value.count > $1.value.count }) where v.count >= max(4, stacks.count / 100) {
                out += String(repeating: " ", count: min(level, 220)) + "\(v.count) \(k)\n"
                dump(v, level + 1)
            }
        }
        dump(root, 0)
        try? out.write(toFile: "/tmp/handal-ui/stack-" + label + ".txt", atomically: true, encoding: .utf8)
        Lab.mark("report " + label)
    }
}

/// 뒤 화면을 다시 재게 만드는 값이 무엇인지 적는다
struct LabEnvProbe: View {
    @Environment(\.self) private var values

    var body: some View {
        let _ = LabEnvLog.note(String(describing: values))
        LabTraitProbe()
    }
}

@MainActor
enum LabEnvLog {
    private static var last: Set<String> = []
    private static var count = 0

    static func note(_ text: String) {
        count += 1
        guard count < 60 else { return }
        let parts = Set(text.components(separatedBy: ", ").map { String($0.prefix(220)) })
        let added = parts.subtracting(last).sorted().prefix(6).joined(separator: " | ")
        let gone = last.subtracting(parts).sorted().prefix(6).joined(separator: " | ")
        last = parts
        Lab.mark("env #" + String(count) + " +[" + String(added.prefix(700)) + "] -[" + String(gone.prefix(700)) + "]")
    }
}

struct LabTraitProbe: UIViewRepresentable {
    static func parts(_ text: String) -> Set<String> {
        Set(text.replacingOccurrences(of: ";", with: ",").components(separatedBy: ",").map { String($0.prefix(120)) }.filter { !$0.hasPrefix("<UITraitCollection") })
    }

    func makeUIView(context: Context) -> Probe { Probe() }
    func updateUIView(_ view: Probe, context: Context) {}

    final class Probe: UIView {
        override func tintColorDidChange() {
            super.tintColorDidChange()
            Lab.mark("tint changed, mode " + String(tintAdjustmentMode.rawValue))
        }

        override func traitCollectionDidChange(_ previous: UITraitCollection?) {
            super.traitCollectionDidChange(previous)
            let now = LabTraitProbe.parts(String(describing: traitCollection))
            let old = previous.map { LabTraitProbe.parts(String(describing: $0)) } ?? []
            let added: String = String(now.subtracting(old).sorted().joined(separator: "|").prefix(600))
            let gone: String = String(old.subtracting(now).sorted().joined(separator: "|").prefix(600))
            Lab.mark("traits +[" + added + "] -[" + gone + "]")
        }
    }
}

/// 견줄 빈 창: 아무것도 없는 창 하나를 여닫는 데 드는 시간
struct LabEmptySheet: View {
    @State private var isShown = false

    var body: some View {
        Button("빈창") {
            LabStacks.watch("open-빈창")
            isShown = true
        }
        .padding(.leading, 6)
        .padding(.bottom, 110)
        .sheet(isPresented: $isShown) {
            NavigationStack {
                Text("비어 있음")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("취소") { isShown = false }
                        }
                    }
            }
        }
    }
}
