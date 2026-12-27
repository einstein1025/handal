import XCTest

/// 임시: 단축어 앱, 제어 센터, 잠금 화면에서 "바로 적기"를 실제로 눌러 본다. 걸음마다 사진과 보이는 글자를 남긴다.
final class ButtonUITests: XCTestCase {
    private let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private let shortcuts = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")
    private let app = XCUIApplication()
    private let folder = URL(fileURLWithPath: "/tmp/handal-ui")
    private var step = 0
    private let lock = NSSelectorFromString("pressLockButton")

    override func setUp() {
        continueAfterFailure = true
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func labels(_ target: XCUIApplication) -> [String] {
        let tree = target.debugDescription as NSString
        guard let regex = try? NSRegularExpression(pattern: "(label|placeholderValue|value): '?([^',\\n]*)") else { return [] }
        return regex.matches(in: tree as String, range: NSRange(location: 0, length: tree.length)).map { tree.substring(with: $0.range(at: 2)) }
    }

    private func snap(_ name: String, in target: XCUIApplication? = nil) {
        step += 1
        let parts = name.components(separatedBy: ".")
        let base = String(format: "%@-%02d-%@", parts[0], step, parts[1])
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent(base + ".png"))
        try? labels(target ?? board).joined(separator: "\n").write(to: folder.appendingPathComponent(base + ".txt"), atomically: true, encoding: .utf8)
    }

    private func note(_ line: String) {
        let url = folder.appendingPathComponent("result.txt")
        let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (old + line + "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    private func at(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        board.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }

    private func isOnScreen(_ element: XCUIElement) -> Bool {
        let frame = element.frame
        return frame.width > 0 && frame.height > 0 && frame.midY > 0 && frame.midY < board.frame.height && frame.midX > 0 && frame.midX < board.frame.width
    }

    /// 이름이 꼭 같은 것을 먼저, 없으면 들어 있는 것을 찾는다
    private func element(_ name: String, in target: XCUIApplication, exact: Bool = false) -> XCUIElement? {
        for format in exact ? ["label == %@"] : ["label == %@", "label CONTAINS[c] %@", "identifier CONTAINS[c] %@"] {
            let all = target.descendants(matching: .any).matching(NSPredicate(format: format, name)).allElementsBoundByIndex
            if let found = all.last(where: { $0.isHittable }) ?? all.last(where: { isOnScreen($0) }) { return found }
        }
        return nil
    }

    private func press(_ element: XCUIElement) {
        let frame = element.frame
        board.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
    }

    @discardableResult
    private func tapFirst(_ names: [String], in target: XCUIApplication? = nil, exact: Bool = false, fallback: XCUICoordinate? = nil) -> Bool {
        for name in names {
            if let found = element(name, in: target ?? board, exact: exact) { press(found); return true }
        }
        fallback?.tap()
        return false
    }

    private func scrollDown() {
        at(0.5, 0.75).press(forDuration: 0.05, thenDragTo: at(0.5, 0.35))
        usleep(900_000)
    }

    // MARK: - 앱

    private func openApp() {
        app.launch()
        sleep(10)
        let sample = app.buttons["예시 데이터로 둘러볼게요"]
        if sample.waitForExistence(timeout: 10) { sample.tap(); sleep(3) }
        for _ in 0..<8 {
            let allow = board.buttons["Allow"]
            if allow.exists { allow.tap(); sleep(2); break }
            sleep(1)
        }
        snap("open.app", in: app)
        XCUIDevice.shared.press(.home)
        sleep(3)
    }

    private func showSaved(_ name: String) {
        app.activate()
        sleep(4)
        snap(name, in: app)
        XCUIDevice.shared.press(.home)
        sleep(2)
    }

    // MARK: - 바로 적기

    /// 단축어 고르는 화면에서 한달의 "바로 적기"를 찾아 누른다. 어떤 화면이 나올지 몰라 보이는 대로 따라간다
    @discardableResult
    private func choose(_ prefix: String) -> Bool {
        for turn in 0..<9 {
            snap("\(prefix).choose\(turn)")
            for target in [board, shortcuts] where target.state != .notRunning && target.state != .unknown {
                if let found = element("바로 적기", in: target) { press(found); sleep(3); snap("\(prefix).chosen"); return true }
            }
            if tapFirst(["Choose"], exact: false) { sleep(3); continue }
            if tapFirst(["한달"], exact: true) { sleep(3); continue }
            scrollDown()
        }
        note("\(prefix): 바로 적기를 못 찾았어요")
        return false
    }

    /// 아이폰이 띄운 글자 칸에 적고 완료를 누른다
    private func answer(_ prefix: String, _ text: String) {
        for target in [board, shortcuts, app] where target.state != .notRunning && target.state != .unknown {
            for query in [target.textFields, target.textViews] {
                guard let field = query.allElementsBoundByIndex.last(where: { isOnScreen($0) }) else { continue }
                note("\(prefix): 글자 칸 \(field.frame), 앱 상태 \(app.state.rawValue)")
                if !board.keyboards.firstMatch.exists { press(field); sleep(1) }
                field.typeText(text)
                sleep(1)
                snap("\(prefix).typed")
                if !tapFirst(["Done"], in: target, exact: true) && !tapFirst(["Done", "Submit", "완료"]) { field.typeText("\n") }
                sleep(2)
                snap("\(prefix).reply1")
                sleep(3)
                snap("\(prefix).reply2")
                note("\(prefix): 적은 뒤 앱 상태 \(app.state.rawValue) (4 = 앞, 3 = 뒤, 1 = 꺼짐)")
                return
            }
        }
        note("\(prefix): 글자 칸이 안 보여요")
        snap("\(prefix).nofield", in: shortcuts)
    }

    private func closeReply() {
        if !tapFirst(["Done", "OK", "Dismiss"], exact: true) { at(0.5, 0.6).tap() }
        sleep(2)
    }

    func test1ShortcutsApp() {
        openApp()
        app.terminate()
        shortcuts.launch()
        sleep(6)
        for _ in 0..<3 { if tapFirst(["Continue", "Not Now", "Get Started"], in: shortcuts, exact: true) { sleep(3) } }
        snap("s1.home", in: shortcuts)
        if element("바로 적기", in: shortcuts) == nil {
            tapFirst(["Shortcuts", "Library"], in: shortcuts, exact: true)
            sleep(2)
            snap("s1.list", in: shortcuts)
        }
        for turn in 0..<8 {
            if let found = element("바로 적기", in: shortcuts) { press(found); note("s1: 단축어 앱에서 찾음 \(turn)"); break }
            if let ours = element("한달", in: shortcuts, exact: true) { press(ours); sleep(3); snap("s1.ours", in: shortcuts); continue }
            scrollDown()
        }
        sleep(4)
        snap("s1.asked", in: shortcuts)
        answer("s1", "점심 12000 아빠")
        closeReply()
        showSaved("s1.saved")
    }

    func test2ControlCenter() {
        openApp()
        at(0.9, 0.005).press(forDuration: 0.05, thenDragTo: at(0.9, 0.6))
        sleep(3)
        tapFirst(["add-controls", "Edit", "Add"], fallback: at(0.09, 0.065))
        sleep(2)
        tapFirst(["Add a Control", "Add Controls"], fallback: at(0.5, 0.93))
        sleep(4)
        guard pickShortcutControl("c2") else { return }
        choose("c2")
        for _ in 0..<2 { at(0.5, 0.95).tap(); sleep(2) }
        snap("c2.ready")
        app.terminate()
        sleep(2)
        let names = ["바로 적기", "Run Shortcut", "Shortcut"]
        guard tapFirst(names) else { note("c2: 버튼이 안 보여요"); return }
        sleep(4)
        snap("c2.asked")
        answer("c2", "커피")
        answer("c3", "4500")
        closeReply()
        XCUIDevice.shared.press(.home)
        sleep(2)
        showSaved("c2.saved")
    }

    /// 버튼 목록에서 아이폰의 '단축어' 버튼을 고른다
    private func pickShortcutControl(_ prefix: String) -> Bool {
        for turn in 0..<14 {
            if let found = element("Shortcut", in: board, exact: true) ?? element("Run Shortcut", in: board, exact: true) {
                snap("\(prefix).found\(turn)")
                press(found)
                sleep(4)
                return true
            }
            scrollDown()
        }
        note("\(prefix): 단축어 버튼을 못 찾았어요")
        snap("\(prefix).bottom")
        return false
    }

    private func pickOurs(_ prefix: String, _ names: [String]) -> Bool {
        for turn in 0..<14 {
            if tapFirst(names, exact: true) { sleep(3); snap("\(prefix).ours\(turn)"); return true }
            scrollDown()
        }
        note("\(prefix): \(names) 못 찾았어요")
        return false
    }

    private func wakeLocked() {
        XCUIDevice.shared.perform(lock)
        sleep(2)
        XCUIDevice.shared.perform(lock)
        sleep(3)
    }

    /// 우리 앱이 앞에 나올 때까지 기다렸다가 상태를 적는다
    private func waitForApp(_ name: String) {
        var waited = 0
        while app.state != .runningForeground && waited < 20 { sleep(1); waited += 1 }
        sleep(4)
        let front = app.state == .runningForeground
        note("\(name): 앱 상태 \(app.state.rawValue) (4 = 앞), \(waited)초, 빠른 입력 창 \(front && app.staticTexts["빠른 입력"].exists)")
        snap(name)
        XCUIDevice.shared.press(.home)
        sleep(2)
    }

    func test3LockScreen() {
        openApp()
        wakeLocked()
        at(0.5, 0.45).press(forDuration: 2)
        sleep(3)
        tapFirst(["Customize"], fallback: at(0.5, 0.92))
        sleep(4)
        snap("l3.editor")
        // 왼쪽: 아이폰의 단축어 버튼에 바로 적기, 오른쪽: 우리 빠른 입력 버튼
        if tapFirst(["Remove Flashlight"]) { sleep(3) }
        at(0.185, 0.91).tap()
        sleep(4)
        if pickShortcutControl("l3") {
            snap("l3.added")
            if !choose("l3") { at(0.185, 0.91).tap(); sleep(3); choose("l4") }
        }
        snap("l3.left")
        at(0.815, 0.91).tap()
        sleep(4)
        _ = pickOurs("l3", ["빠른 입력"])
        snap("l3.both")
        // 위에 뜬 창이 있으면 첫 번째 누름은 그 창만 닫는다
        for turn in 0..<4 {
            guard element("Cancel", in: board, exact: true) != nil || element("Dynamic", in: board, exact: true) != nil else { break }
            at(0.82, 0.037).tap()
            sleep(4)
            snap("l3.done\(turn)")
            if tapFirst(["Set as Wallpaper Pair"]) { sleep(4) }
        }
        at(0.5, 0.45).tap()
        sleep(3)
        app.terminate()
        wakeLocked()
        snap("l3.locked")
        at(0.185, 0.91).press(forDuration: 1.2)
        sleep(5)
        snap("l3.asked")
        answer("l3", "지에스이십오 6000원 아빠")
        closeReply()
        snap("l3.after")
        // 꺼진 앱에서 우리 버튼
        app.terminate()
        wakeLocked()
        at(0.815, 0.91).press(forDuration: 1.2)
        waitForApp("l3.oursCold")
        wakeLocked()
        at(0.815, 0.91).press(forDuration: 1.2)
        waitForApp("l3.oursWarm")
        showSaved("l3.saved")
    }
}
