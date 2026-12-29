import ObjectiveC
import UIKit
import XCTest

/// 임시: 버튼을 실제로 눌러 가며 앱의 움직임을 영상으로 남긴다.
final class MotionUITests: XCTestCase {
    private let app = XCUIApplication()
    private let folder = URL(fileURLWithPath: "/tmp/handal-ui")
    private var clipStart = Date()

    /// 오리처럼 계속 움직이는 것이 있어도 누르기 전에 기다리지 않게 한다
    private static let hurry: Void = {
        guard let kind = NSClassFromString("XCUIApplicationProcess") else { return }
        let one: @convention(block) (AnyObject, Bool) -> Bool = { _, _ in true }
        if let method = class_getInstanceMethod(kind, NSSelectorFromString("waitForQuiescenceIncludingAnimationsIdle:")) {
            method_setImplementation(method, imp_implementationWithBlock(one))
        }
        let two: @convention(block) (AnyObject, Bool, Bool) -> Bool = { _, _, _ in true }
        if let method = class_getInstanceMethod(kind, NSSelectorFromString("waitForQuiescenceIncludingAnimationsIdle:isPreEvent:")) {
            method_setImplementation(method, imp_implementationWithBlock(two))
        }
    }()

    override func setUp() {
        _ = Self.hurry
        continueAfterFailure = true
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func note(_ line: String) {
        let url = folder.appendingPathComponent("result.txt")
        let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (old + String(format: "%.3f %6.2f ", Date().timeIntervalSince1970, Date().timeIntervalSince(clipStart)) + line + "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    private func rest(_ seconds: Double) {
        usleep(useconds_t(seconds * 1_000_000))
    }

    private func film(_ name: String?) {
        try? (name ?? "").write(toFile: "/tmp/handal-rec", atomically: true, encoding: .utf8)
        for _ in 0..<150 {
            let now = ((try? String(contentsOfFile: "/tmp/handal-rec-now", encoding: .utf8)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if now == (name ?? "") { break }
            rest(0.2)
        }
        clipStart = Date()
        note("== " + (name ?? "끝"))
    }

    private func open(_ scene: String) {
        app.terminate()
        app.launchArguments = ["-HandalScreenshot", scene, "-HandalScreenshotPage", "0", "-HandalScreenshotLong", "NO",
                               "-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
        app.launch()
        rest(7)
    }

    private func frame(_ format: String, _ name: String) -> CGRect? {
        let screen = app.frame
        let found = app.descendants(matching: .any).matching(NSPredicate(format: format, name)).allElementsBoundByIndex
        for item in found.reversed() {
            guard let frame = (try? item.snapshot())?.frame else { continue }
            if frame.width > 0, frame.height > 0, frame.midX > 0, frame.midX < screen.width, frame.midY > 0, frame.midY < screen.height { return frame }
        }
        return nil
    }

    private func spot(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
    }

    /// 이름이 꼭 같은 것, 그렇게 시작하는 것, 들어 있는 것 순서로 찾아 누른다
    @discardableResult
    private func tap(_ name: String, wait: Double = 1.6) -> Bool {
        for format in ["label == %@", "label BEGINSWITH %@", "label CONTAINS %@"] {
            if let frame = frame(format, name) {
                spot(frame.midX, frame.midY).tap()
                note("누름 " + name + " (\(Int(frame.midX)), \(Int(frame.midY)))")
                rest(wait)
                return true
            }
        }
        note("못 찾음 " + name)
        return false
    }

    private func swipe(_ from: CGFloat, _ to: CGFloat, y: CGFloat = 0.55) {
        let screen = app.frame
        note("넘기기")
        spot(screen.width * from, screen.height * y).press(forDuration: 0.03, thenDragTo: spot(screen.width * to, screen.height * y), withVelocity: .fast, thenHoldForDuration: 0)
        rest(1.6)
    }

    private func picture(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent(name + ".png"))
    }

    /// 창을 여닫을 때 무엇이 오래 걸리는지. 영상은 찍지 않는다 (찍는 일도 맥을 바쁘게 한다)
    func testSheets() {
        open("ledger")
        rest(5)
        for round in 1...2 {
            note("== round \(round)")
            tap("추가", wait: 1.5)
            tap("지출 입력", wait: 4.5)
            tap("취소", wait: 3)
            tap("추가", wait: 1.5)
            tap("빠른 입력", wait: 4.5)
            tap("취소", wait: 3)
            tap("추가", wait: 1.5)
            tap("일정 추가", wait: 4.5)
            tap("취소", wait: 3)
            tap("빈창", wait: 4.5)
            tap("취소", wait: 3)
        }
        for tab in ["설정", "캘린더"] {
            note("== tab " + tab)
            tap(tab, wait: 5)
            for _ in 1...2 {
                tap("빈창", wait: 4.5)
                tap("취소", wait: 3)
            }
        }
        tap("가계부", wait: 5)
        for round in 3...4 {
            note("== round \(round)")
            tap("추가", wait: 1.5)
            tap("지출 입력", wait: 4.5)
            for key in ["1", "2", "5", "0", "0"] { tap(key, wait: 0.3) }
            rest(1.5)
            tap("다음", wait: 4.5)
            tap("카페", wait: 1.5)
            if !tap("저장", wait: 5) { tap("지출 저장", wait: 5) }
        }
        rest(6)
        note("== done")
    }

    func testMotion() {
        // 요약 → 내역 → 분석
        open("ledger")
        film("m1-tabs")
        rest(0.6)
        tap("내역")
        tap("분석", wait: 2.6)
        picture("m1-analysis")
        tap("식비,", wait: 1.4)
        tap("교통,", wait: 1.4)
        tap("전체 비교", wait: 2.2)
        picture("m1-compare")
        tap("닫기", wait: 1.4)
        tap("요약", wait: 2.6)
        film(nil)

        // 지출 넣기
        open("ledger")
        film("m2-add")
        rest(0.6)
        tap("추가", wait: 1.0)
        tap("지출 입력", wait: 1.8)
        for key in ["1", "2", "5", "0", "0"] { tap(key, wait: 0.25) }
        rest(0.6)
        tap("다음", wait: 1.6)
        tap("식비", wait: 1.0)
        tap("카페", wait: 1.0)
        picture("m2-next")
        if !tap("저장", wait: 4.5) { tap("지출 저장", wait: 4.5) }
        picture("m2-saved")
        film(nil)

        // 달 넘기기
        open("ledger")
        film("m3-months")
        rest(0.6)
        swipe(0.15, 0.9)
        swipe(0.9, 0.12)
        tap("이전 달", wait: 1.4)
        tap("다음 달", wait: 1.4)
        film(nil)

        // 캘린더
        let month = Calendar.current.component(.month, from: Date())
        open("calendar")
        film("m4-calendar")
        rest(0.6)
        tap("\(month)월 8일", wait: 1.4)
        tap("\(month)월 15일", wait: 1.4)
        tap("보기 방식", wait: 1.0)
        tap("스택형", wait: 1.8)
        picture("m4-stack")
        tap("보기 방식", wait: 1.0)
        tap("목록", wait: 1.8)
        picture("m4-list")
        tap("보기 방식", wait: 1.0)
        tap("상세형", wait: 1.8)
        swipe(0.15, 0.9, y: 0.4)
        swipe(0.9, 0.12, y: 0.4)
        film(nil)

        // 여행한 날과 일정 창
        open("calendarDay")
        film("m5-trip")
        rest(0.6)
        picture("m5-day")
        tap("전주 여행", wait: 1.6)
        picture("m5-panel")
        spot(app.frame.width / 2, app.frame.height * 0.86).press(forDuration: 0.03, thenDragTo: spot(app.frame.width / 2, app.frame.height * 0.45))
        rest(1.2)
        picture("m5-scrolled")
        film(nil)

        open("eventDetail")
        film("m6-link")
        rest(0.8)
        tap("지출 연결", wait: 1.8)
        picture("m6-pick")
        let screen = app.frame
        for y in [0.42, 0.5, 0.58] as [CGFloat] {
            spot(screen.width * 0.5, screen.height * y).tap()
            note("고르기")
            rest(0.9)
        }
        picture("m6-picked")
        tap("반영하기", wait: 2.8)
        picture("m6-done")
        film(nil)
    }
}
