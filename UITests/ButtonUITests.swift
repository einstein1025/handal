import XCTest

/// 임시: 단축어 앱, 제어 센터, 잠금 화면에서 "바로 적기"를 실제로 눌러 본다. 걸음마다 사진과 보이는 글자를 남긴다.
final class ButtonUITests: XCTestCase {
    private let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private let shortcuts = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")
    private let app = XCUIApplication()
    /// 단축어가 글자 칸을 띄우는 프로그램 (이름은 시험을 시작하기 전에 찾아 둔다)
    private lazy var helpers: [XCUIApplication] = ((try? String(contentsOfFile: "/tmp/handal-ids.txt", encoding: .utf8)) ?? "")
        .split(separator: "\n").map { XCUIApplication(bundleIdentifier: String($0)) }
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
        let clock = DateFormatter()
        clock.dateFormat = "HH:mm:ss.SSS"
        clock.timeZone = TimeZone(identifier: "UTC")
        try? (old + clock.string(from: Date()) + " " + line + "\n").write(to: url, atomically: true, encoding: .utf8)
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
        sleep(8)
        let sample = app.buttons["예시 데이터로 둘러볼게요"]
        if sample.waitForExistence(timeout: 8) { sample.tap(); sleep(3) }
        for _ in 0..<6 {
            if tapFirst(["허용", "Allow"], exact: true) { sleep(2); break }
            sleep(1)
        }
        snap("open.app", in: app)
        XCUIDevice.shared.press(.home)
        sleep(3)
    }

    private func showSaved(_ name: String) {
        app.activate()
        sleep(3)
        snap(name, in: app)
        sleep(2)
        XCUIDevice.shared.press(.home)
        sleep(2)
    }

    private func wakeLocked() {
        XCUIDevice.shared.perform(lock)
        sleep(2)
        XCUIDevice.shared.perform(lock)
        sleep(3)
    }

    /// 잠금 화면에 뜬 영어 알림이 사진에 끼지 않게 지운다
    private func clearNotice() {
        guard let notice = element("Apple Intelligence", in: board) else { return }
        let y = notice.frame.midY / board.frame.height
        at(0.88, y).press(forDuration: 0.05, thenDragTo: at(0.35, y))
        sleep(2)
        if !tapFirst(["지우기", "Clear"]) { note("알림을 못 지웠어요"); snap("g.notice") }
        sleep(3)
    }

    // MARK: - 바로 적기

    /// 지금 앞에 보이는 것들
    private var fronts: [XCUIApplication] {
        [board] + ([shortcuts, app] + helpers).filter { $0.state == .runningForeground }
    }

    private func field() -> (XCUIElement, XCUIApplication)? {
        for target in fronts {
            for query in [target.textFields, target.textViews] {
                if let found = query.allElementsBoundByIndex.last(where: { isOnScreen($0) }) { return (found, target) }
            }
        }
        return nil
    }

    private func states() -> String {
        ([shortcuts, app] + helpers).map { String($0.state.rawValue) }.joined(separator: ",")
    }

    /// 아이폰이 띄운 글자 칸에 적고 완료를 누른다
    private func answer(_ prefix: String, _ text: String) {
        var found: (XCUIElement, XCUIApplication)?
        for _ in 0..<4 {
            found = field()
            if found != nil { break }
            sleep(1)
        }
        guard let (box, target) = found else {
            note("\(prefix): 글자 칸이 안 보여요, 상태 \(states()), 자판 \(board.keyboards.firstMatch.exists)")
            snap("\(prefix).nofield")
            for (index, helper) in helpers.enumerated() where helper.state == .runningForeground { snap("\(prefix).helper\(index)", in: helper) }
            return
        }
        note("\(prefix): 글자 칸 \(box.frame), 이름 \(box.placeholderValue ?? "-"), 상태 \(states()), 우리 앱 \(app.state.rawValue)")
        snap("\(prefix).box", in: target)
        box.typeText(text)
        sleep(1)
        // iOS 26 에서는 단축어 앱 밖에 뜬 글자 칸에 시험 도구의 글자가 안 들어간다. 그때는 자판을 하나씩 누른다
        let written = (box.value as? String) ?? ""
        if !written.contains(text.prefix(1)) {
            note("\(prefix): 자판을 눌러 적어요 (칸에는 '\(written)')")
            typeByKeys(text)
            sleep(1)
        }
        snap("\(prefix).typed", in: target)
        if !tapFirst(["완료", "Done", "확인", "제출", "Submit"], in: target, exact: true) { box.typeText("\n") }
        for turn in 0..<10 {
            sleep(1)
            snap("\(prefix).reply\(turn)")
            // 답이 뜨거나 다시 물으면 그만 기다린다
            if fronts.contains(where: { $0.staticTexts.matching(NSPredicate(format: "label CONTAINS '적었어요' OR label CONTAINS '였나요'")).count > 0 }) { break }
        }
        note("\(prefix): 적은 뒤 우리 앱 상태 \(app.state.rawValue) (4 = 앞, 3 = 뒤에서 도는 중, 2 = 멈춤, 1 = 꺼짐)")
    }

    /// 한글 자판(두벌식)을 자리로 눌러 적는다. 숫자는 맨 뒤에 한 번만 온다고 본다
    private func typeByKeys(_ text: String) {
        let size = board.frame.size
        let ys: [CGFloat] = [0.699, 0.761, 0.824, 0.886]
        let rows = ["ㅂㅈㄷㄱㅅㅛㅕㅑㅐㅔ", "ㅁㄴㅇㄹㅎㅗㅓㅏㅣ", "ㅋㅌㅊㅍㅠㅜㅡ"].map(Array.init)
        let unit = (size.width - 12) / 10
        func hit(_ x: CGFloat, _ row: Int) {
            board.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: size.height * ys[row])).tap()
            usleep(150_000)
        }
        func key(_ letter: Character) {
            for (row, letters) in rows.enumerated() {
                guard let column = letters.firstIndex(of: letter) else { continue }
                hit(size.width / 2 + (CGFloat(column) - CGFloat(letters.count - 1) / 2) * unit, row)
            }
        }
        let first = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ")
        let middle = ["ㅏ", "ㅐ", "ㅑ", "ㅒ", "ㅓ", "ㅔ", "ㅕ", "ㅖ", "ㅗ", "ㅗㅏ", "ㅗㅐ", "ㅗㅣ", "ㅛ", "ㅜ", "ㅜㅓ", "ㅜㅔ", "ㅜㅣ", "ㅠ", "ㅡ", "ㅡㅣ", "ㅣ"]
        let last = ["", "ㄱ", "ㄲ", "ㄱㅅ", "ㄴ", "ㄴㅈ", "ㄴㅎ", "ㄷ", "ㄹ", "ㄹㄱ", "ㄹㅁ", "ㄹㅂ", "ㄹㅅ", "ㄹㅌ", "ㄹㅍ", "ㄹㅎ", "ㅁ", "ㅂ", "ㅂㅅ", "ㅅ", "ㅆ", "ㅇ", "ㅈ", "ㅊ", "ㅋ", "ㅌ", "ㅍ", "ㅎ"]
        var showsNumbers = false
        for letter in text {
            if letter == " " {
                hit(size.width * 0.45, 3)
            } else if let digit = Array("1234567890").firstIndex(of: letter) {
                if !showsNumbers { hit(size.width * 0.07, 3); showsNumbers = true; usleep(500_000) }
                hit(size.width / 2 + (CGFloat(digit) - 4.5) * unit, 0)
            } else if let code = letter.unicodeScalars.first?.value, (0xAC00...0xD7A3).contains(code) {
                let index = Int(code - 0xAC00)
                key(first[index / 588])
                middle[index % 588 / 28].forEach(key)
                last[index % 28].forEach(key)
            }
        }
    }

    private func closeReply() {
        if !tapFirst(["완료", "확인", "Done", "OK"], exact: true) { at(0.5, 0.6).tap() }
        sleep(2)
    }

    func test1ShortcutsApp() {
        openApp()
        app.terminate()
        shortcuts.launch()
        sleep(6)
        for _ in 0..<3 where tapFirst(["계속", "나중에", "시작하기", "Continue"], in: shortcuts, exact: true) { sleep(3) }
        snap("s1.home", in: shortcuts)
        let ours = shortcuts.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "바로 적기"))
        note("s1: 바로 적기 \(ours.count)개 \(ours.allElementsBoundByIndex.map { "\($0.elementType.rawValue) \($0.frame)" })")
        for index in 0..<min(ours.count, 3) {
            ours.element(boundBy: index).tap()
            sleep(4)
            snap("s1.asked\(index)", in: shortcuts)
            if let alert = fronts.lazy.compactMap({ $0.alerts.allElementsBoundByIndex.first }).first { note("s1: 알림창 \(alert.label)") }
            if field() != nil && shortcuts.keyboards.firstMatch.exists || board.keyboards.firstMatch.exists { break }
        }
        answer("s1", "점심 12000 아빠")
        closeReply()
        showSaved("s1.saved")
    }

    /// 버튼 목록에서 아이폰의 '단축어' 버튼을 고르고, 그 안에서 한달의 바로 적기를 고른다
    private func addShortcutControl(_ prefix: String) -> Bool {
        var opened = false
        for _ in 0..<14 {
            let all = board.descendants(matching: .any).matching(NSPredicate(format: "identifier CONTAINS %@", "ShortcutsControl")).allElementsBoundByIndex
            if let found = all.last(where: { isOnScreen($0) && $0.frame.midY < board.frame.height * 0.93 }) {
                note("\(prefix): 단축어 버튼 이름 \(found.label)")
                snap("\(prefix).list")
                press(found)
                opened = true
                break
            }
            scrollDown()
        }
        guard opened else { note("\(prefix): 단축어 버튼을 못 찾았어요"); snap("\(prefix).bottom"); return false }
        return pickOurs(prefix)
    }

    /// '선택'을 누르고 한달 > 바로 적기
    private func pickOurs(_ prefix: String) -> Bool {
        for _ in 0..<40 {
            if element("선택", in: board, exact: true) != nil { break }
            sleep(2)
        }
        snap("\(prefix).card")
        guard tapFirst(["선택", "Choose"], exact: true) else { note("\(prefix): 선택이 안 보여요"); return false }
        sleep(5)
        // 가상 아이폰은 목록을 늦게 불러오기도 한다. 뜰 때까지 기다린다
        for wait in 0..<45 {
            if element("한달", in: board, exact: true) != nil || element("바로 적기", in: board, exact: true) != nil {
                if wait > 0 { note("\(prefix): 목록이 늦게 떴어요 (\(wait)번 기다림)") }
                break
            }
            sleep(2)
        }
        snap("\(prefix).choose")
        for turn in 0..<8 {
            // 고르고 나면 고르는 창이 닫힌다
            if turn > 0, element("닫기", in: board, exact: true) == nil, element("단축어 검색", in: board, exact: true) == nil {
                note("\(prefix): \(turn)번 눌러 골랐어요")
                snap("\(prefix).chosen")
                return true
            }
            if !tapFirst(["바로 적기", "한달"], exact: true) { scrollDown() }
            sleep(4)
            snap("\(prefix).pick\(turn)")
        }
        note("\(prefix): 바로 적기를 못 골랐어요")
        return false
    }

    private func openControlCenter() {
        at(0.9, 0.005).press(forDuration: 0.05, thenDragTo: at(0.9, 0.6))
        sleep(3)
    }

    private func pressOurs(_ prefix: String) -> Bool {
        snap("\(prefix).center")
        guard tapFirst(["바로 적기", "ShortcutsControl"]) else { note("\(prefix): 버튼이 안 보여요"); return false }
        sleep(4)
        snap("\(prefix).asked")
        return true
    }

    func test2ControlCenter() {
        openApp()
        openControlCenter()
        at(0.113, 0.043).tap()
        sleep(2)
        tapFirst(["제어 항목 추가", "Add a Control"], fallback: at(0.525, 0.915))
        sleep(4)
        snap("c2.gallery")
        guard addShortcutControl("c2") else { return }
        at(0.5, 0.8).tap()
        sleep(2)
        snap("c2.ready")
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.terminate()
        sleep(1)
        // 꺼진 앱, 금액을 빼먹고
        openControlCenter()
        if pressOurs("c2") {
            answer("c2", "커피")
            answer("c3", "4500")
            closeReply()
        }
        // 잠근 채로
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.terminate()
        wakeLocked()
        snap("c4.locked")
        openControlCenter()
        if pressOurs("c4") {
            answer("c4", "택시 8000")
            closeReply()
            snap("c4.after")
        }
        XCUIDevice.shared.press(.home)
        sleep(2)
        showSaved("c4.saved")
    }

    /// 도움말에 적은 순서대로 되는지 (메뉴 이름 확인)
    private func placeLockButton() -> Bool {
        wakeLocked()
        at(0.5, 0.45).press(forDuration: 2)
        sleep(3)
        snap("l3.held")
        tapFirst(["사용자화", "Customize"], fallback: at(0.5, 0.93))
        sleep(4)
        snap("l3.editor")
        // iOS 18 은 잠금 화면과 홈 화면 중 하나를 먼저 고르게 한다
        if element("완료", in: board, exact: true) == nil {
            if !tapFirst(["잠금 화면"], exact: true) { at(0.28, 0.45).tap() }
            sleep(4)
            snap("l3.editor2")
        }
        at(0.124, 0.881).tap()
        sleep(3)
        at(0.185, 0.91).tap()
        sleep(4)
        snap("l3.gallery")
        let added = addShortcutControl("l3")
        at(0.5, 0.35).tap()
        sleep(2)
        snap("l3.added")
        for turn in 0..<4 {
            if !tapFirst(["완료", "Done"], exact: true) { at(0.82, 0.037).tap() }
            sleep(4)
            snap("l3.done\(turn)")
            if element("사용자화", in: board, exact: true) != nil { break }
        }
        at(0.5, 0.45).tap()
        sleep(3)
        return added
    }

    func test3LockScreenEditor() {
        openApp()
        guard placeLockButton() else { return }
        app.terminate()
        wakeLocked()
        snap("l3.locked")
        // 잠금 화면 맨 아래 버튼을 손전등처럼 지그시 (꺼진 앱)
        if let ours = element("바로 적기", in: board) {
            note("l3: 잠금 화면 버튼 \(ours.label) \(ours.frame)")
            press2(ours)
        } else {
            note("l3: 이름으로 못 찾아 자리로 눌러요")
            at(0.17, 0.905).press(forDuration: 0.8)
        }
        sleep(4)
        snap("l3.asked")
        answer("l3", "점심 12000")
        closeReply()
        snap("l3.after")
        // 한 번 더, 이번에는 금액을 빼먹고 (앱이 뒤에서 켜져 있는 채로)
        wakeLocked()
        if let ours = element("바로 적기", in: board) { press2(ours) } else { at(0.17, 0.905).press(forDuration: 0.8) }
        sleep(4)
        answer("l4", "커피")
        answer("l5", "4500")
        closeReply()
        XCUIDevice.shared.press(.home)
        sleep(2)
        showSaved("l5.saved")
    }

    private func press2(_ element: XCUIElement) {
        let frame = element.frame
        board.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY)).press(forDuration: 0.8)
    }

    // MARK: - 되묻고 답하기

    private func shows(_ word: String) -> Bool {
        fronts.contains { $0.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", word)).count > 0 }
    }

    private func waitFor(_ word: String, seconds: TimeInterval) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if shows(word) { return true }
            usleep(500_000)
        }
        return false
    }

    /// 첫 칸에서 `first` 초 있다가 이름만 적고, 되묻는 말에 `wait` 초 뒤에 답한다. 답이 뜰 때까지 앱도 화면도 건드리지 않는다
    private func askAgain(_ prefix: String, _ name: String, _ price: String, first: UInt32 = 0, wait: UInt32 = 0, cancel: Bool = false) {
        guard waitFor("무엇을 적을까요", seconds: 20) else { note("\(prefix): 첫 칸이 안 떠요"); snap("\(prefix).none"); return }
        note("\(prefix): 첫 칸, \(first)초 기다림")
        sleep(first)
        typeByKeys(name)
        sleep(1)
        tapFirst(["완료", "Done"], exact: true)
        note("\(prefix): \(name) 완료 누름")
        guard waitFor("였나요", seconds: 30) else {
            note("\(prefix): 되묻지 않아요")
            snap("\(prefix).noask")
            return
        }
        note("\(prefix): 되물음, \(wait)초 기다림")
        if cancel { tapFirst(["취소", "Cancel"], exact: true); note("\(prefix): 취소 누름"); sleep(3); return }
        sleep(wait + 1)
        typeByKeys(price)
        sleep(1)
        snap("\(prefix).typed")
        tapFirst(["완료", "Done"], exact: true)
        note("\(prefix): \(price) 완료 누름")
        waitSaved(prefix)
    }

    private func waitSaved(_ prefix: String) {
        // 답에는 말이 없어서 글자로 찾을 수 없다. 자판이 내려가고 답이 뜰 때까지 넉넉히 기다린다
        sleep(9)
        note("\(prefix): 사진 찍음, 자판 \(board.keyboards.firstMatch.exists)")
        snap("\(prefix).saved")
        tapFirst(["완료", "Done"], exact: true)
        sleep(3)
    }

    /// 한 번에 적기
    private func writeOnce(_ prefix: String, _ text: String) {
        guard waitFor("무엇을 적을까요", seconds: 20) else { note("\(prefix): 첫 칸이 안 떠요"); snap("\(prefix).none"); return }
        typeByKeys(text)
        sleep(1)
        snap("\(prefix).typed")
        tapFirst(["완료", "Done"], exact: true)
        note("\(prefix): \(text) 완료 누름")
        waitSaved(prefix)
    }

    private func openFromCenter(_ prefix: String, off: Bool = false) -> Bool {
        XCUIDevice.shared.press(.home)
        sleep(3)
        if off { app.terminate(); sleep(2) }
        openControlCenter()
        note("\(prefix): 시작 (꺼짐 \(off))")
        if tapFirst(["바로 적기", "ShortcutsControl"]) { return true }
        note("\(prefix): 버튼이 안 보여요")
        return false
    }

    func test6Center() {
        openApp()
        openControlCenter()
        at(0.113, 0.043).tap()
        sleep(2)
        tapFirst(["제어 항목 추가", "Add a Control"], fallback: at(0.525, 0.915))
        sleep(4)
        guard addShortcutControl("k0") else { return }
        at(0.5, 0.8).tap()
        sleep(2)
        if openFromCenter("n1", off: true) { askAgain("n1", "과자", "4701") }
        if openFromCenter("n2") { askAgain("n2", "과자", "4702", wait: 90) }
        if openFromCenter("n3") { askAgain("n3", "커피", "4703", first: 90) }
        if openFromCenter("n4") { askAgain("n4", "과자", "4704", cancel: true) }
        if openFromCenter("n5") { writeOnce("n5", "점심 4705") }
        if openFromCenter("n6", off: true) { askAgain("n6", "커피", "4706", wait: 90) }
        XCUIDevice.shared.press(.home)
        sleep(2)
        showSaved("n9.saved")
    }

    private func openFromLock(_ prefix: String) {
        wakeLocked()
        note("\(prefix): 잠금 화면에서 시작")
        if let ours = element("바로 적기", in: board) { press2(ours) } else { at(0.17, 0.905).press(forDuration: 0.8) }
    }

    func test7Lock() {
        openApp()
        guard placeLockButton() else { return }
        openFromLock("p1"); askAgain("p1", "커피", "4801")
        openFromLock("p2"); askAgain("p2", "커피", "4802", wait: 90)
        openFromLock("p3"); askAgain("p3", "과자", "4803", wait: 90)
        openFromLock("p4"); askAgain("p4", "커피", "4804", first: 90)
        XCUIDevice.shared.press(.home)
        sleep(2)
        showSaved("p9.saved")
    }

    // MARK: - 적다 만 것 이어 적기

    /// 이름만 적고, 되묻는 데서 멈춘다
    private func writeName(_ prefix: String, _ name: String) -> Bool {
        guard waitFor("무엇을 적을까요", seconds: 20) else { note("\(prefix): 첫 칸이 안 떠요"); snap("\(prefix).none"); return false }
        typeByKeys(name)
        sleep(1)
        tapFirst(["완료", "Done"], exact: true)
        guard waitFor("였나요", seconds: 30) else { note("\(prefix): 되묻지 않아요"); snap("\(prefix).noask"); return false }
        note("\(prefix): 되물음")
        snap("\(prefix).asked")
        return true
    }

    private func promptShows() -> Bool { shows("얼마였나요") }

    private func cancelPrompt(_ prefix: String) {
        let found = tapFirst(["취소", "Cancel"], exact: true)
        note("\(prefix): 묻는 칸 취소 \(found)")
    }

    /// 앱을 앞으로 띄우고 이어 적기 알림이 뜨는지 본다. 묻는 칸이 떠 있으면 취소하고 본다
    @discardableResult
    private func lookForLeftover(_ prefix: String, home: Bool = true) -> Bool {
        if home { XCUIDevice.shared.press(.home); sleep(3) }
        app.activate()
        sleep(2)
        if promptShows() {
            note("\(prefix): 묻는 칸이 앱 위에 떠 있어요, 뒤에 이어 적기 \(app.buttons["이어 적기"].exists)")
            sleep(9)
            note("\(prefix): 9초 뒤, 이어 적기 \(app.buttons["이어 적기"].exists)")
            cancelPrompt(prefix)
        }
        let button = app.buttons["이어 적기"]
        let found = button.waitForExistence(timeout: 7)
        note("\(prefix): 이어 적기 \(found ? "떴어요" : "안 떴어요")")
        snap("\(prefix).app", in: app)
        return found
    }

    private func finishInApp(_ prefix: String, _ price: String) {
        app.buttons["이어 적기"].firstMatch.tap()
        sleep(3)
        let box = [app.textViews.firstMatch, app.textFields.firstMatch].first { $0.exists }
        note("\(prefix): 창의 글 '\((box?.value as? String) ?? "-")', 자판 \(app.keyboards.firstMatch.exists)")
        snap("\(prefix).sheet", in: app)
        box?.typeText(price)
        sleep(2)
        if let text = box?.value as? String, !text.contains(price) { typeByKeys(price); sleep(1) }
        note("\(prefix): 적은 뒤 '\((box?.value as? String) ?? "-")'")
        snap("\(prefix).filled", in: app)
        let save = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '저장' OR label ENDSWITH '저장'")).firstMatch
        note("\(prefix): 저장 버튼 \(save.exists ? save.label + (save.isEnabled ? " 켜짐" : " 꺼짐") : "없음")")
        if save.exists, save.isEnabled { save.tap() }
        usleep(1_200_000)
        snap("\(prefix).done", in: app)
        sleep(3)
    }

    @discardableResult
    private func tapInApp(_ names: [String]) -> Bool {
        for name in names {
            let button = app.buttons[name].firstMatch
            if button.exists, button.isHittable { button.tap(); return true }
        }
        return false
    }

    private func placeInCenter(_ prefix: String) -> Bool {
        openControlCenter()
        at(0.113, 0.043).tap()
        sleep(2)
        tapFirst(["제어 항목 추가", "Add a Control"], fallback: at(0.525, 0.915))
        // 가상 아이폰은 처음에 목록을 천천히 그린다
        sleep(15)
        guard addShortcutControl(prefix) else { return false }
        at(0.5, 0.8).tap()
        sleep(2)
        return true
    }

    /// 답하는 창에 뜨는 영수증
    func test10Reply() {
        openApp()
        // 가게 그림을 받을 시간
        app.activate(); sleep(25); XCUIDevice.shared.press(.home); sleep(2)
        guard placeInCenter("k0") else { return }
        for (index, text) in ["지에스이십오 6000", "점심 12000", "내일 치과", "매달 넷플릭스 17000", "용돈 50000"].enumerated() {
            if openFromCenter("e\(index)", off: index == 0) { writeOnce("e\(index)", text) }
        }
        wakeLocked()
        openControlCenter()
        if tapFirst(["바로 적기", "ShortcutsControl"]) { writeOnce("l1", "커피 4500") }
        XCUIDevice.shared.press(.home)
        sleep(2)
        XCUIDevice.shared.appearance = .dark
        sleep(3)
        for (index, text) in ["지에스이십오 6100", "매달 유튜브 14900"].enumerated() {
            if openFromCenter("d\(index)") { writeOnce("d\(index)", text) }
        }
        XCUIDevice.shared.appearance = .light
    }

    // MARK: - 도움말에 넣을 사진

    /// 누를 자리(점 단위)를 함께 적어 둔다. 나중에 빨간 동그라미를 그린다
    private func shot(_ name: String, _ mark: CGRect?) {
        snap(name)
        let size = board.frame.size
        let place = mark.map { "\(Int($0.minX)) \(Int($0.minY)) \(Int($0.width)) \(Int($0.height))" } ?? "-"
        note("mark \(name) \(Int(size.width)) \(Int(size.height)) \(place)")
    }

    private func wait(_ names: [String], _ seconds: Int, exact: Bool = true) -> XCUIElement? {
        let end = Date().addingTimeInterval(TimeInterval(seconds))
        repeat {
            for name in names { if let found = element(name, in: board, exact: exact) { return found } }
            sleep(1)
        } while Date() < end
        return nil
    }

    /// 사용자화를 눌러 잠금 화면을 고치는 화면까지 간다
    private func enterEditor(_ prefix: String) -> Bool {
        if let custom = wait(["사용자화"], 25) {
            sleep(3)
            shot("\(prefix).customize", custom.frame)
            press(custom)
        } else {
            note("\(prefix): 사용자화가 안 보여요")
            snap("\(prefix).nocustomize")
            at(0.5, 0.93).tap()
        }
        if let choice = wait(["완료", "잠금 화면 배경 사용자화"], 40), choice.label != "완료" {
            sleep(2)
            shot("\(prefix).which", choice.frame)
            press(choice)
        }
        guard wait(["완료"], 40) != nil else { note("\(prefix): 고치는 화면이 안 떠요"); snap("\(prefix).noeditor"); return false }
        sleep(8)
        return true
    }

    private func guideWidget() {
        guard let box = wait(["위젯 추가"], 20) else { note("w: 위젯 추가가 안 보여요"); snap("w.nobox"); return }
        shot("w.box", box.frame)
        press(box)
        sleep(6)
        snap("w.sheet")
        var cell: XCUIElement?
        for _ in 0..<8 {
            cell = wait(["한달"], 3)
            if let found = cell, found.frame.midY < board.frame.height * 0.95 { break }
            scrollDown()
        }
        guard let ours = cell else { note("w: 한달이 안 보여요"); snap("w.nolist"); return }
        sleep(4)
        shot("w.list", ours.frame)
        press(ours)
        sleep(8)
        snap("w.first")
        for turn in 0..<2 {
            at(0.85, 0.72).press(forDuration: 0.05, thenDragTo: at(0.15, 0.72))
            sleep(3)
            snap("w.swipe\(turn)")
        }
        sleep(15)
        let quick = board.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "빠른 입력")).allElementsBoundByIndex.filter { isOnScreen($0) }
        note("w: 빠른 입력 \(quick.map { "\($0.label) \($0.frame)" })")
        let widget = quick.min { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
        shot("w.pick", widget?.frame)
        if let widget { press(widget) } else { at(0.5, 0.71).tap() }
        sleep(6)
        snap("w.added")
        tapFirst(["닫기", "close"], exact: true)
        sleep(3)
        snap("w.closed")
        for turn in 0..<3 {
            if let done = element("완료", in: board, exact: true), done.isHittable { break }
            if turn == 0 { at(0.5, 0.48).press(forDuration: 0.05, thenDragTo: at(0.5, 0.99)) } else { at(0.5, 0.43).tap() }
            sleep(3)
            snap("w.closing\(turn)")
        }
        sleep(12)
        shot("w.done", element("완료", in: board, exact: true)?.frame)
        // 버튼 사진에는 위젯이 없도록 취소한다
        tapFirst(["취소"], exact: true)
        sleep(3)
        snap("w.cancel")
        tapFirst(["변경 사항 폐기", "변경사항 폐기", "폐기", "저장하지 않음"])
        sleep(4)
        snap("w.end")
    }

    private func guideButton() {
        guard let minus = wait(["손전등 제거"], 15) ?? wait(["제거"], 3, exact: false) else { note("b: 빼기가 안 보여요"); snap("b.nominus"); return }
        shot("b.minus", minus.frame)
        press(minus)
        sleep(4)
        // 한 번에 안 빠지기도 한다
        for turn in 0..<5 {
            guard let left = element("손전등 제거", in: board, exact: true) else { break }
            note("b: 아직 안 빠졌어요 \(turn) \(left.frame)")
            if turn % 2 == 0 { left.tap() } else {
                board.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: left.frame.minX + 9, dy: left.frame.minY + 9)).press(forDuration: 0.12)
            }
            sleep(4)
        }
        let empty = board.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "빠른 동작 추가")).allElementsBoundByIndex
            .filter { isOnScreen($0) }.min { $0.frame.minX < $1.frame.minX }
        shot("b.plus", empty?.frame)
        if let empty { press(empty) } else { at(0.185, 0.91).tap() }
        sleep(15)
        var spot: XCUIElement?
        for _ in 0..<6 {
            spot = board.descendants(matching: .any).matching(NSPredicate(format: "identifier CONTAINS %@", "ShortcutsControl"))
                .allElementsBoundByIndex.first { isOnScreen($0) }
            if spot != nil { break }
            sleep(3)
        }
        guard let control = spot else { note("b: 단축어 버튼을 못 찾았어요"); snap("b.nocontrol"); return }
        shot("b.list", control.frame)
        press(control)
        guard let choose = wait(["선택"], 80) else { note("b: 선택이 안 보여요"); snap("b.nocard"); return }
        sleep(3)
        shot("b.card", choose.frame)
        press(choose)
        sleep(4)
        guard wait(["한달"], 90) != nil else { note("b: 한달이 안 보여요"); snap("b.nochoose"); return }
        sleep(5)
        for _ in 0..<5 {
            if let row = element("한달", in: board, exact: true), row.frame.midY < board.frame.height * 0.95, row.frame.midY > board.frame.height * 0.15 { break }
            scrollDown()
        }
        guard let row = element("한달", in: board, exact: true) else { snap("b.norow"); return }
        shot("b.choose", row.frame)
        press(row)
        sleep(3)
        guard let ours = wait(["바로 적기"], 40) else { note("b: 바로 적기가 안 보여요"); snap("b.nopick"); return }
        sleep(3)
        shot("b.pick", ours.frame)
        press(ours)
        sleep(6)
        for _ in 0..<8 {
            if element("닫기", in: board, exact: true) == nil, element("단축어 검색", in: board, exact: true) == nil { break }
            tapFirst(["바로 적기"], exact: true)
            sleep(4)
        }
        shot("b.done", element("완료", in: board, exact: true)?.frame)
        at(0.5, 0.35).tap()
        sleep(8)
        shot("b.done2", element("완료", in: board, exact: true)?.frame)
        tapFirst(["완료"], exact: true)
        sleep(5)
        shot("b.end", element("사용자화", in: board, exact: true)?.frame)
        at(0.5, 0.45).tap()
        sleep(3)
        wakeLocked()
        sleep(4)
        snap("b.locked")
    }

    func test11Guide() {
        openApp()
        app.terminate()
        wakeLocked()
        sleep(3)
        clearNotice()
        shot("g.lock", nil)
        at(0.5, 0.45).press(forDuration: 2)
        sleep(3)
        guard enterEditor("g") else { return }
        guideWidget()
        // 취소하면 모음 화면으로 돌아온다
        if element("사용자화", in: board, exact: true) == nil, element("완료", in: board, exact: true) == nil {
            wakeLocked()
            at(0.5, 0.45).press(forDuration: 2)
            sleep(3)
        }
        if element("완료", in: board, exact: true) == nil {
            guard enterEditor("h") else { return }
        }
        guideButton()
    }

    /// 맨 아래 버튼 넣기 사진만
    func test14Guide() {
        openApp()
        app.terminate()
        wakeLocked()
        sleep(3)
        clearNotice()
        shot("g.lock", nil)
        at(0.5, 0.45).press(forDuration: 2)
        sleep(3)
        guard enterEditor("g") else { return }
        guideButton()
    }

    // MARK: - 오리 위젯

    /// 바깥에서 도는 프로그램이 이 파일을 보고 화면을 영상으로 찍는다
    private func record(_ name: String?) {
        try? (name ?? "").write(toFile: "/tmp/handal-rec", atomically: true, encoding: .utf8)
        // 찍기 시작했다는(다 저장했다는) 답을 기다린다
        let end = Date().addingTimeInterval(30)
        while Date() < end {
            let now = (try? String(contentsOfFile: "/tmp/handal-rec-now", encoding: .utf8)) ?? ""
            if now.trimmingCharacters(in: .whitespacesAndNewlines) == (name ?? "") { break }
            usleep(200_000)
        }
        note("영상 \(name ?? "끝")")
        sleep(1)
    }

    /// 지금 떠 있는 빠른 입력 창에 적고 저장한다
    private func typeAndSave(_ prefix: String, _ text: String) {
        let box = app.textFields["빠른 입력"].exists ? app.textFields["빠른 입력"] : app.textViews.firstMatch
        guard box.waitForExistence(timeout: 20) || app.textFields.firstMatch.waitForExistence(timeout: 5) else {
            note("\(prefix): 적는 칸이 안 보여요"); snap("\(prefix).nobox", in: app); return
        }
        let target = box.exists ? box : app.textFields.firstMatch
        target.tap()
        target.typeText(text)
        sleep(2)
        snap("\(prefix).typed", in: app)
        for name in ["저장", "모두 저장", "추가"] where app.buttons[name].exists {
            app.buttons[name].firstMatch.tap()
            break
        }
        sleep(2)
        snap("\(prefix).saved", in: app)
    }

    private func openQuickInApp() {
        app.activate()
        sleep(3)
        XCUIDevice.shared.system.open(URL(string: "handal://add/quick")!)
        sleep(2)
        tapFirst(["열기", "Open"], exact: true)
        sleep(3)
    }

    private func addHomeWidget(_ title: String = "오리 예산") -> Bool {
        XCUIDevice.shared.press(.home); sleep(2)
        XCUIDevice.shared.press(.home); sleep(2)
        at(0.5, 0.72).press(forDuration: 2.5)
        sleep(2)
        snap("m.jiggle")
        if element("위젯 추가", in: board, exact: true) == nil { tapFirst(["편집", "Edit"], exact: true); sleep(2); snap("m.menu") }
        guard tapFirst(["위젯 추가", "Add Widget"], exact: true) else { note("m: 위젯 추가가 안 보여요"); return false }
        sleep(8)
        // 목록이 한참 비어 있기도 한다
        for _ in 0..<30 {
            if board.descendants(matching: .any).matching(NSPredicate(format: "label == '한달'")).count > 1 { break }
            sleep(2)
        }
        snap("m.gallery")
        var cell: XCUIElement?
        for _ in 0..<12 {
            cell = element("한달", in: board, exact: true)
            if let found = cell, found.frame.midY < board.frame.height * 0.93, found.frame.midY > board.frame.height * 0.15 { break }
            cell = nil
            scrollDown()
        }
        if cell == nil, let search = element("위젯 검색", in: board) {
            press(search)
            sleep(2)
            board.typeText("한달")
            sleep(6)
            snap("m.search")
            cell = board.descendants(matching: .any).matching(NSPredicate(format: "label == '한달'")).allElementsBoundByIndex
                .last { isOnScreen($0) && $0.frame.minY > 120 && $0.frame.midY < board.frame.height * 0.6 }
        }
        guard let ours = cell else { note("m: 한달이 안 보여요"); snap("m.nolist"); return false }
        press(ours)
        sleep(8)
        for turn in 0..<8 {
            if element(title, in: board, exact: true) != nil { break }
            at(0.85, 0.33).press(forDuration: 0.05, thenDragTo: at(0.12, 0.33))
            sleep(3)
            snap("m.page\(turn)")
        }
        sleep(4)
        snap("m.duck")
        let add = board.buttons.matching(NSPredicate(format: "label CONTAINS '위젯 추가' OR label CONTAINS 'Add Widget'")).allElementsBoundByIndex.filter { isOnScreen($0) }
        note("m: 추가 단추 \(add.map { "\($0.label) \($0.frame)" })")
        if let button = add.last { press(button) } else { at(0.5, 0.9).tap() }
        sleep(4)
        snap("m.added")
        if !tapFirst(["완료", "Done"], exact: true) { XCUIDevice.shared.press(.home) }
        sleep(5)
        snap("m.home")
        return true
    }

    func test12Home() {
        openApp()
        guard addHomeWidget() else { return }
        let texts = [("small", "점심 12000"), ("cross", "운동화 160000"), ("over", "가방 220000")]
        for (index, item) in texts.enumerated() {
            if index == 0 {
                // 위젯의 기록 단추로 연다
                if !tapFirst(["기록하기", "기록"]) { note("m: 기록 단추가 안 보여요"); snap("m.norecord"); openQuickInApp() }
                sleep(5)
                if app.state != .runningForeground { snap("m.notopen"); openQuickInApp() }
            } else {
                openQuickInApp()
            }
            typeAndSave("m\(index)", item.1)
            record("home-\(item.0)")
            note("m\(index): 홈으로")
            XCUIDevice.shared.press(.home)
            sleep(14)
            snap("m\(index).after")
            record(nil)
        }
        // 다른 앱을 보는 동안 장면이 다 지나가면 어떻게 보이는지
        openQuickInApp()
        typeAndSave("m3", "커피 4500")
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.activate()
        sleep(14)
        record("home-late")
        XCUIDevice.shared.press(.home)
        sleep(6)
        record(nil)
    }

    func test15Lab() {
        openApp()
        guard addHomeWidget("시험판") else { return }
        openQuickInApp()
        typeAndSave("m0", "점심 12000")
        record("lab")
        XCUIDevice.shared.press(.home)
        sleep(42)
        snap("m.lab")
        record(nil)
    }

    private func addLockWidgets() {
        guard let box = wait(["위젯 추가"], 20) else { note("w: 위젯 추가가 안 보여요"); snap("w.nobox"); return }
        shot("w.box", box.frame)
        press(box)
        sleep(6)
        for _ in 0..<8 {
            if let found = wait(["한달"], 3), found.frame.midY < board.frame.height * 0.95 { break }
            scrollDown()
        }
        guard let ours = element("한달", in: board, exact: true) else { note("w: 한달이 안 보여요"); snap("w.nolist"); return }
        sleep(4)
        shot("w.list", ours.frame)
        press(ours)
        sleep(8)
        snap("w.first")
        // 이 순서로 한 장씩 넘어간다
        for (page, id) in ["agenda", "duck", "quick"].enumerated() {
            if page > 0 { at(0.85, 0.72).press(forDuration: 0.05, thenDragTo: at(0.15, 0.72)) }
            sleep(8)
            // 고르는 화면에서 위젯은 늘 같은 자리에 있다
            let size = CGSize(width: id == "agenda" ? 160 : 72, height: 72)
            let frame = CGRect(
                x: board.frame.width * 0.5 - size.width / 2,
                y: board.frame.height * 0.712 - size.height / 2,
                width: size.width,
                height: size.height
            )
            shot("w.\(id)", frame)
            at(0.5, 0.71).tap()
            sleep(6)
            snap("w.\(id)added")
        }
        tapFirst(["닫기", "close"], exact: true)
        sleep(3)
        for turn in 0..<3 {
            if let done = element("완료", in: board, exact: true), done.isHittable { break }
            if turn == 0 { at(0.5, 0.48).press(forDuration: 0.05, thenDragTo: at(0.5, 0.99)) } else { at(0.5, 0.43).tap() }
            sleep(3)
            snap("w.closing\(turn)")
        }
        sleep(12)
        shot("w.done", element("완료", in: board, exact: true)?.frame)
        tapFirst(["완료"], exact: true)
        sleep(6)
        snap("w.after")
        tapFirst(["배경화면 쌍으로 설정"])
        sleep(4)
        at(0.5, 0.45).tap()
        sleep(4)
    }

    // MARK: - 시계 아래의 "+ 기록"에서 바로 적기

    /// 이 자리 안에 있는 것들을 모두 적어 둔다 (한 번 찍은 목록에서만 읽는다. 하나씩 물으면 화면이 바뀔 때 시험이 멈춘다)
    private func dump(_ prefix: String, _ area: CGRect) {
        guard let tree = try? board.snapshot() else { note("\(prefix): 목록을 못 읽었어요"); return }
        var count = 0
        func walk(_ item: XCUIElementSnapshot) {
            let frame = item.frame
            if count < 40, frame.width > 0, frame.width < tree.frame.width * 0.95, !(item.label.isEmpty && item.identifier.isEmpty),
               area.contains(CGPoint(x: frame.midX, y: frame.midY)) {
                note("\(prefix) 있음: '\(item.label)' #\(item.identifier) \(frame)")
                count += 1
            }
            for child in item.children { walk(child) }
        }
        walk(tree)
        if count == 0 { note("\(prefix): 아무것도 없어요") }
    }

    private func labelsShow(_ words: [String]) -> Bool {
        let all = labels(board)
        return words.contains { word in all.contains(word) }
    }

    /// 위젯 고르는 창의 목록에서 앱을 찾아 연다
    private func openInGallery(_ prefix: String, _ name: String) -> Bool {
        for turn in 0..<12 {
            if let found = wait([name], 3), found.frame.midY < board.frame.height * 0.95, found.frame.midY > board.frame.height * 0.5 {
                sleep(2)
                snap("\(prefix).list")
                press(found)
                sleep(8)
                snap("\(prefix).first")
                return true
            }
            if turn < 11 { scrollDown() }
        }
        note("\(prefix): 목록에 \(name) 없음")
        snap("\(prefix).nolist")
        return false
    }

    private func pressAt(_ x: CGFloat, _ y: CGFloat) {
        board.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)).tap()
    }

    private func closeGallery(_ prefix: String) {
        tapFirst(["닫기", "close"], exact: true)
        sleep(3)
        for turn in 0..<3 {
            if let done = element("완료", in: board, exact: true), done.isHittable { break }
            if turn == 0 { at(0.5, 0.48).press(forDuration: 0.05, thenDragTo: at(0.5, 0.99)) } else { at(0.5, 0.43).tap() }
            sleep(3)
        }
        snap("\(prefix).closed")
    }

    /// 단축어 위젯을 눌러 한달 > 바로 적기로 맞춘다. 고르는 창이 떠 있으면 위젯 줄은 늘 시계 바로 아래에 있다
    private func chooseForWidget(_ prefix: String, x: CGFloat, open: CGFloat, closed: CGFloat) -> Bool {
        for turn in 0..<4 {
            if turn == 1 { closeGallery(prefix) }
            pressAt(x, turn == 0 || turn == 2 ? open : closed)
            sleep(7)
            snap("\(prefix).tapped\(turn)")
            if labelsShow(["선택", "바로 적기"]) { break }
            dump("\(prefix) 창\(turn)", CGRect(x: 0, y: 0, width: board.frame.width, height: board.frame.height))
        }
        guard tapFirst(["선택", "바로 적기"], exact: true) else { note("\(prefix): '선택'이 안 보여요"); return false }
        sleep(5)
        for _ in 0..<30 {
            if labelsShow(["한달", "바로 적기"]) { break }
            sleep(2)
        }
        snap("\(prefix).choose")
        for turn in 0..<8 {
            if turn > 0, !labelsShow(["닫기", "단축어 검색"]) {
                note("\(prefix): \(turn)번 눌러 골랐어요"); snap("\(prefix).chosen"); return true
            }
            if !tapFirst(["바로 적기", "한달"], exact: true) { scrollDown() }
            sleep(4)
            snap("\(prefix).pick\(turn)")
        }
        return false
    }

    func test16Record() {
        openApp()
        app.terminate()
        wakeLocked()
        sleep(3)
        clearNotice()
        at(0.5, 0.45).press(forDuration: 2)
        sleep(3)
        guard enterEditor("g") else { return }
        guard let box = wait(["위젯 추가"], 20) else { note("w: 위젯 추가가 안 보여요"); snap("w.nobox"); return }
        let row = box.frame
        note("위젯 자리 \(row)")
        press(box)
        sleep(6)
        // 우리 시험 단추 (고르는 화면의 첫 장)
        if openInGallery("o", "한달") {
            at(0.5, 0.71).tap()
            sleep(6)
            snap("o.added")
        }
        // 아이폰의 단축어 위젯
        if !tapFirst(["뒤로", "이전", "Back"], exact: true) || wait(["단축어"], 4) == nil {
            closeGallery("o")
            pressAt(row.maxX - 40, row.midY)
            sleep(6)
        }
        snap("s.sheet")
        var hasShortcut = false
        if openInGallery("s", "단축어") {
            at(0.5, 0.75).tap()
            sleep(6)
            snap("s.added")
            hasShortcut = true
        }
        let isNew = ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26
        let area = CGRect(x: 0, y: row.minY - 10, width: board.frame.width, height: row.height + 20)
        if hasShortcut {
            let chosen = chooseForWidget("c", x: row.minX + 217, open: isNew ? 297 : 255, closed: row.midY)
            note("고르기 \(chosen)")
        }
        // 떠 있는 작은 창을 닫고 '완료'가 보일 때까지
        for turn in 0..<4 {
            if let done = element("완료", in: board, exact: true), done.isHittable { break }
            if turn % 2 == 0 { at(0.5, 0.12).tap() } else { closeGallery("d") }
            sleep(4)
            snap("d.closing\(turn)")
        }
        for turn in 0..<3 {
            tapFirst(["완료"], exact: true)
            sleep(6)
            snap("d.done\(turn)")
            tapFirst(["배경화면 쌍으로 설정"])
            sleep(3)
            if element("사용자화", in: board, exact: true) != nil { break }
        }
        at(0.5, 0.45).tap()
        sleep(4)
        wakeLocked()
        sleep(5)
        snap("x.locked")
        dump("잠금", area)
        // 단축어 위젯
        let places: [(String, String, CGFloat)] = [("p", "바로 적기", 217), ("a", "시험A", 29), ("b", "시험B", 69), ("e", "시험C", 109), ("f", "시험D", 150)]
        for (prefix, name, x) in places {
            wakeLocked()
            sleep(2)
            if let found = element(name, in: board) { note("\(prefix): \(found.label) \(found.frame)"); press(found) } else {
                note("\(prefix): 이름으로 못 찾아 자리로")
                pressAt(row.minX + x, row.midY)
            }
            usleep(1_500_000)
            snap("\(prefix).soon")
            sleep(4)
            snap("\(prefix).asked")
            note("\(prefix): 칸 \(field() != nil) 우리 앱 \(app.state.rawValue) 상태 \(states())")
            if field() != nil || shows("무엇을 적을까요") {
                answer(prefix, "점심 12000")
                sleep(3)
                snap("\(prefix).reply")
                closeReply()
            }
            XCUIDevice.shared.press(.home)
            sleep(2)
            app.terminate()
        }
        wakeLocked()
        snap("z.end")
        showSaved("z.saved")
    }

    // MARK: - 일정·오리 옆에 단축어 위젯을 놓고 바로 적기

    private func frameOf(_ names: [String]) -> CGRect? {
        for name in names { if let found = element(name, in: board, exact: true) { return found.frame } }
        return nil
    }

    /// 빈칸을 눌러 앱 목록을 연다. 다른 위젯을 눌렀으면 닫고 다른 칸을 누른다
    private func openAppList(_ prefix: String, _ spots: [CGPoint]) -> Bool {
        for spot in spots {
            pressAt(spot.x, spot.y)
            sleep(6)
            snap("\(prefix).spot\(Int(spot.x))")
            if labelsShow(["건강"]), labelsShow(["단축어"]) { return true }
            closeGallery(prefix)
        }
        return false
    }

    /// 단축어 앱 안에서 이름으로 찾아 누르고, 무엇을 눌렀는지 적는다
    @discardableResult
    private func pressIn(_ prefix: String, _ names: [String], exact: Bool = true) -> Bool {
        for name in names {
            if let found = element(name, in: shortcuts, exact: exact) {
                note("\(prefix): 누름 '\(found.label)' \(found.frame)")
                press(found)
                sleep(4)
                snap("\(prefix).after", in: shortcuts)
                return true
            }
        }
        note("\(prefix): 못 찾음 \(names)")
        snap("\(prefix).missing", in: shortcuts)
        return false
    }

    private func dumpShortcuts(_ prefix: String) {
        guard let tree = try? shortcuts.snapshot() else { note("\(prefix): 목록을 못 읽었어요"); return }
        var count = 0
        func walk(_ item: XCUIElementSnapshot) {
            let frame = item.frame
            if count < 90, frame.width > 0, frame.width < 300, frame.height < 300, !(item.label.isEmpty && item.identifier.isEmpty) {
                note("\(prefix) 있음: \(item.elementType.rawValue) '\(item.label)' #\(item.identifier) \(Int(frame.minX)) \(Int(frame.minY)) \(Int(frame.width)) \(Int(frame.height))")
                count += 1
            }
            for child in item.children { walk(child) }
        }
        walk(tree)
    }

    private func typeIn(_ prefix: String, _ text: String) {
        let box = shortcuts.searchFields.allElementsBoundByIndex.last(where: { isOnScreen($0) })
            ?? shortcuts.textFields.allElementsBoundByIndex.last(where: { isOnScreen($0) })
        guard let box else { note("\(prefix): 적을 칸이 없어요"); snap("\(prefix).nobox", in: shortcuts); return }
        note("\(prefix): 칸 \(box.frame) '\((box.value as? String) ?? "-")'")
        press(box)
        sleep(3)
        box.typeText(text)
        sleep(5)
        snap("\(prefix).typed", in: shortcuts)
    }

    /// 단축어 앱의 한달 칸에서 '바로 적기'를 길게 눌러 새 단축어 '기록'을 만들고 그림을 고른다
    private func buildMine() {
        var tile: XCUIElement?
        for turn in 0..<14 {
            shortcuts.launch()
            sleep(8)
            for _ in 0..<3 { if !tapFirst(["계속", "Continue"], in: shortcuts, exact: true) { break }; sleep(3) }
            for _ in 0..<3 {
                tile = shortcuts.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '바로 적기'")).allElementsBoundByIndex.last(where: { isOnScreen($0) && $0.frame.midY < board.frame.height * 0.85 })
                if tile != nil { break }
                scrollDown()
            }
            if tile != nil { note("m0: \(turn)번 기다려 찾음 '\(tile!.label)' \(tile!.frame)"); break }
            if turn == 0 { snap("m0.first", in: shortcuts) }
            shortcuts.terminate()
            sleep(12)
        }
        guard let tile else { note("m0: 한달이 목록에 안 떴어요"); snap("m0.none", in: shortcuts); return }
        snap("m0.found", in: shortcuts)
        // 글자가 아니라 그 위의 동그란 그림을 길게 눌러야 메뉴가 뜬다
        let icon = shortcuts.descendants(matching: .any).matching(identifier: "square.and.pencil").allElementsBoundByIndex.first(where: { isOnScreen($0) })
        let frame = icon?.frame ?? tile.frame.offsetBy(dx: 0, dy: -38)
        note("m1: 길게 누를 곳 \(frame)")
        board.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX, dy: frame.midY)).press(forDuration: 1.6)
        sleep(3)
        snap("m1.held", in: shortcuts)
        dumpShortcuts("m1")
        if !pressIn("m2", ["새로운 단축어", "단축어에 추가", "단축어에서 사용", "단축어 생성에"], exact: false) {
            // 메뉴에 없으면 빈 단축어를 만들고 동작을 찾아 넣는다
            shortcuts.terminate()
            sleep(2)
            shortcuts.launch()
            sleep(6)
            guard pressIn("m2b", ["단축어 생성", "생성", "추가"]) else { return }
            typeIn("m2c", "바로 적기")
            sleep(4)
            if !pressIn("m2d", ["바로 적기"], exact: false) {
                for _ in 0..<8 { shortcuts.typeText(XCUIKeyboardKey.delete.rawValue) }
                shortcuts.typeText("한달")
                sleep(6)
                snap("m2e.typed", in: shortcuts)
                dumpShortcuts("m2e")
                guard pressIn("m2f", ["바로 적기"], exact: false) else { return }
            }
        }
        sleep(4)
        snap("m2.made", in: shortcuts)
        dumpShortcuts("m2")
        guard pressIn("m3", ["동작 메뉴"], exact: false) else { return }
        dumpShortcuts("m3")
        if pressIn("m4", ["이름 변경"]) {
            shortcuts.typeText("기록\n")
            sleep(4)
            snap("m4.named", in: shortcuts)
            guard pressIn("m5", ["동작 메뉴"], exact: false) else { return }
        }
        guard pressIn("m6", ["아이콘 선택", "아이콘 변경"]) else { return }
        sleep(3)
        dumpShortcuts("m6")
        typeIn("m7", "더하기")
        dumpShortcuts("m7")
        // 찾은 그림 가운데 첫째. 못 찾으면 사진을 보고 다음에 정한다
        let glyphs = shortcuts.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'plus' OR label CONTAINS '더하기' OR label CONTAINS '추가'")).allElementsBoundByIndex
            .filter { isOnScreen($0) && $0.frame.width < 110 && $0.frame.width > 25 && $0.frame.minY > 120 }
        for glyph in glyphs.prefix(8) { note("m7 그림: '\(glyph.label)' #\(glyph.identifier) \(glyph.frame)") }
        if let glyph = glyphs.first { press(glyph) } else if let cell = shortcuts.cells.allElementsBoundByIndex.first(where: { isOnScreen($0) && $0.frame.width < 110 && $0.frame.minY > 180 }) {
            note("m7 칸: '\(cell.label)' \(cell.frame)")
            press(cell)
        }
        sleep(3)
        snap("m7.chosen", in: shortcuts)
        pressIn("m8", ["완료"])
        sleep(2)
        pressIn("m9", ["완료"])
        XCUIDevice.shared.press(.home)
        sleep(3)
        shortcuts.launch()
        sleep(6)
        snap("m9.list", in: shortcuts)
        shortcuts.terminate()
    }

    func test18Mine() {
        openApp()
        buildMine()
        recordFlow(["기록", "바로 적기", "새로운 단축어"])
    }

    func test17Record() { recordFlow(["한달", "바로 적기"]) }

    private func recordFlow(_ first: [String]) {
        openApp()
        app.terminate()
        wakeLocked()
        sleep(3)
        clearNotice()
        at(0.5, 0.45).press(forDuration: 2)
        sleep(3)
        guard enterEditor("g") else { return }
        guard let box = wait(["위젯 추가"], 20) else { note("w: 위젯 추가가 안 보여요"); snap("w.nobox"); return }
        let row = box.frame
        let isNew = ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26
        // 고르는 창이 떠 있으면 위젯 줄은 늘 시계 바로 아래로 온다
        let open: CGFloat = isNew ? 297 : 255
        note("위젯 자리 \(row)")
        press(box)
        sleep(6)
        guard openInGallery("o", "한달") else { return }
        for page in 0..<2 {
            if page > 0 { at(0.85, 0.72).press(forDuration: 0.05, thenDragTo: at(0.15, 0.72)) }
            sleep(7)
            at(0.5, 0.71).tap()
            sleep(6)
            snap("o.added\(page)")
        }
        closeGallery("o")
        guard openAppList("s", [CGPoint(x: 335, y: row.midY), CGPoint(x: 245, y: row.midY)]) else { note("s: 앱 목록을 못 열었어요"); return }
        shot("s.list", frameOf(["단축어"]))
        guard tapFirst(["단축어"], exact: true) else { return }
        sleep(8)
        shot("s.widget", CGRect(x: 165, y: 610, width: 72, height: 72))
        at(0.5, 0.75).tap()
        sleep(6)
        snap("s.added")

        // 놓인 위젯을 눌러 무엇을 돌릴지 고른다. 단축어 고르는 창이 뜨면 앱 이름순 목록을 내려 한달을 찾는다
        func pickerIsUp() -> Bool { labelsShow(["단축어 검색", "나의 단축어", "시작하기"]) }
        func pickerIsGone() -> Bool { labelsShow(["탭 또는 드래그하여 위젯을 추가하십시오.", "위젯 추가", "시계 위젯"]) }
        shot("c.placed", CGRect(x: 299, y: open - 36, width: 72, height: 72))
        for (turn, x) in [335, 245, 335].enumerated() {
            pressAt(CGFloat(x), open)
            sleep(4)
            snap("c.try\(turn)")
            if pickerIsGone() { continue }
            for _ in 0..<60 {
                if pickerIsUp() { break }
                sleep(2)
            }
            break
        }
        sleep(4)
        snap("c.list")
        var taps = 0
        for turn in 0..<24 {
            if taps > 0, pickerIsGone() { note("c: \(taps)번 눌러 골랐어요"); break }
            // 목록 맨 끝이라 화면 아래쪽에 멈춘다. 앱 줄을 먼저 누르고, 그다음 화면에서 바로 적기를 누른다
            let names = taps == 0 ? first : ["바로 적기", "한달"]
            let target = names.lazy.compactMap { self.element($0, in: self.board, exact: true) }.first
            if let target, target.frame.midY < board.frame.height * (turn < 3 ? 0.9 : 0.97) {
                note("c: 누름 '\(target.label)' \(target.frame)")
                shot("c.pick\(taps)", target.frame)
                press(target)
                taps += 1
                sleep(6)
                snap("c.pressed\(taps)")
                if taps > 5 { break }
            } else {
                scrollDown()
                sleep(2)
                if turn % 4 == 3 { snap("c.scroll\(turn)") }
            }
        }
        snap("c.chosen")
        for turn in 0..<5 {
            if let done = element("완료", in: board, exact: true), done.isHittable, done.frame.midY < 80 { break }
            if turn % 2 == 0 { closeGallery("d") } else { at(0.5, 0.12).tap() }
            sleep(4)
            snap("d.closing\(turn)")
        }
        sleep(6)
        shot("d.done", frameOf(["완료"]))
        for turn in 0..<3 {
            tapFirst(["완료"], exact: true)
            sleep(6)
            snap("d.after\(turn)")
            tapFirst(["배경화면 쌍으로 설정"])
            sleep(3)
            if element("사용자화", in: board, exact: true) != nil { break }
        }
        at(0.5, 0.45).tap()
        sleep(4)
        wakeLocked()
        sleep(5)
        snap("x.locked")
        let area = CGRect(x: 0, y: row.minY - 10, width: board.frame.width, height: row.height + 60)
        dump("잠금", area)

        for (index, text) in ["점심 12000", "커피 4500"].enumerated() {
            let prefix = "p\(index)"
            wakeLocked()
            sleep(2)
            let found = board.descendants(matching: .any).matching(NSPredicate(format: "identifier CONTAINS 'RunShortcutWidget'")).firstMatch
            if found.exists { note("\(prefix): \(found.label) \(found.frame)"); press(found) } else { note("\(prefix): 위젯을 못 찾아 자리로"); pressAt(245, row.midY + 30) }
            sleep(1)
            snap("\(prefix).soon")
            sleep(4)
            snap("\(prefix).asked")
            note("\(prefix): 칸 \(field() != nil) 우리 앱 \(app.state.rawValue) 상태 \(states())")
            guard field() != nil || shows("무엇을") else { continue }
            answer(prefix, text)
            sleep(3)
            closeReply()
            snap("\(prefix).closed")
            sleep(6)
            snap("\(prefix).later")
        }
        XCUIDevice.shared.press(.home)
        sleep(2)
        showSaved("z.saved")
    }

    func test13Lock() {
        openApp()
        app.terminate()
        wakeLocked()
        sleep(3)
        clearNotice()
        shot("g.lock", nil)
        at(0.5, 0.45).press(forDuration: 2)
        sleep(3)
        guard enterEditor("g") else { return }
        addLockWidgets()
        wakeLocked()
        sleep(6)
        snap("x.locked")
        for (index, text) in ["점심 12000", "운동화 160000"].enumerated() {
            XCUIDevice.shared.press(.home); sleep(2)
            openQuickInApp()
            typeAndSave("x\(index)", text)
            record("lock-\(index)")
            // 앱에서 바로 잠갔다가 곧 다시 켠다
            XCUIDevice.shared.perform(lock)
            usleep(700_000)
            XCUIDevice.shared.perform(lock)
            sleep(14)
            snap("x\(index).after")
            record(nil)
        }
        // 잠금 화면에서 앱을 열지 않고 바로 적기
        XCUIDevice.shared.press(.home); sleep(2)
        guard placeInCenter("k0") else { return }
        wakeLocked()
        openControlCenter()
        if tapFirst(["바로 적기", "ShortcutsControl"]) {
            guard waitFor("무엇을 적을까요", seconds: 20) else { snap("y.none"); return }
            typeByKeys("가방 220000")
            sleep(1)
            record("lock-button")
            tapFirst(["완료", "Done"], exact: true)
            sleep(9)
            snap("y.reply")
            closeReply()
            at(0.5, 0.97).press(forDuration: 0.05, thenDragTo: at(0.5, 0.6))
            sleep(12)
            snap("y.after")
            record(nil)
        }
        XCUIDevice.shared.appearance = .dark
        sleep(4)
        snap("z.dark")
    }

    /// 직접 설치한 앱처럼 앱 이름표(번들 이름)를 바꿨을 때도 목록에 나오는지
    func test0Renamed() {
        openApp()
        note("t0: 앱 \(app.state.rawValue) \((try? String(contentsOfFile: "/tmp/handal-bundle.txt", encoding: .utf8)) ?? "")")
        shortcuts.launch()
        sleep(8)
        for _ in 0..<3 where tapFirst(["계속", "나중에", "시작하기", "Continue"], in: shortcuts, exact: true) { sleep(3) }
        for wait in 0..<20 {
            if element("바로 적기", in: shortcuts, exact: true) != nil { note("t0: 단축어 앱에 바로 적기가 보여요 (\(wait)번 기다림)"); break }
            if wait == 19 { note("t0: 단축어 앱에 바로 적기가 안 보여요") }
            sleep(3)
        }
        snap("t0.shortcuts", in: shortcuts)
        XCUIDevice.shared.press(.home)
        sleep(2)
        guard placeInCenter("t1") else { return }
        guard openFromCenter("t2") else { return }
        askAgain("t2", "과자", "4602")
    }

    func test8Leftover() {
        openApp()
        guard placeInCenter("k0") else { return }
        // 답하지 않고 앱을 연다
        if openFromCenter("q1", off: true), writeName("q1", "커피"), lookForLeftover("q1") { finishInApp("q1", "4501") }
        // 다시 열면 또 뜨지 않는다
        lookForLeftover("q2")
        // 바로 답했으면 뜨지 않는다
        if openFromCenter("q3") { askAgain("q3", "과자", "4502") }
        lookForLeftover("q3")
        // 취소하고, 꺼진 앱을 새로 켠다
        if openFromCenter("q4") { askAgain("q4", "택시", "", cancel: true) }
        app.terminate()
        sleep(2)
        if lookForLeftover("q4") { finishInApp("q4", "4504") }
        // 두 개를 적다 말았을 때 (화면을 끄면 묻는 칸이 취소된다)
        if openFromCenter("q7"), writeName("q7", "커피") {
            wakeLocked()
            if openFromCenter("q8"), writeName("q8", "점심") {
                wakeLocked()
                if lookForLeftover("q8") { finishInApp("q8", "4508") }
            }
        }
        if tapInApp(["취소", "닫기"]) { sleep(2); snap("q8.closing", in: app); tapInApp(["변경사항 버리기"]); sleep(2) }
        lookForLeftover("q9")
        // 빠른 입력 창이 떠 있을 때
        if let url = URL(string: "handal://add/quick") { app.open(url) }
        sleep(4)
        snap("q6.open", in: app)
        if openFromCenter("q6"), writeName("q6", "커피"), lookForLeftover("q6") { finishInApp("q6", "4506") }
        XCUIDevice.shared.press(.home)
        sleep(2)
    }

    /// 앱을 보면서 제어 센터에서 적을 때
    func test9OverApp() {
        openApp()
        guard element("바로 적기", in: board) != nil || placeInCenter("r0") else { return }
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        sleep(3)
        openControlCenter()
        guard tapFirst(["바로 적기", "ShortcutsControl"]) else { note("r1: 버튼이 안 보여요"); return }
        guard writeName("r1", "커피") else { return }
        sleep(3)
        snap("r1.over", in: app)
        note("r1: 물어보는 동안 우리 앱 \(app.state.rawValue), 이어 적기 \(app.buttons["이어 적기"].exists)")
        typeByKeys("4601")
        sleep(1)
        tapFirst(["완료", "Done"], exact: true)
        waitSaved("r1")
        snap("r1.end", in: app)
        // 앱을 보면서 적다가 취소하면 바로 알린다
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        sleep(3)
        openControlCenter()
        guard tapFirst(["바로 적기", "ShortcutsControl"]), writeName("r2", "커피") else { return }
        cancelPrompt("r2")
        sleep(2)
        note("r2: 취소한 뒤 이어 적기 \(app.buttons["이어 적기"].exists)")
        snap("r2.cancelled", in: app)
        at(0.5, 0.97).press(forDuration: 0.05, thenDragTo: at(0.5, 0.5))
        sleep(2)
        if lookForLeftover("r3", home: false) { finishInApp("r3", "4603") }
        XCUIDevice.shared.press(.home)
        sleep(2)
    }
}
