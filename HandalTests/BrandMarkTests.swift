import UIKit
import XCTest
@testable import Handal

final class BrandMarkTests: XCTestCase {
    /// 바탕 위에 동그라미 하나를 그린 아이콘
    private func icon(
        paper: UIColor,
        dot: UIColor,
        in frame: CGRect = CGRect(x: 50, y: 50, width: 80, height: 80),
        extra: ((CGContext) -> Void)? = nil
    ) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 180, height: 180), format: format).image { renderer in
            paper.setFill()
            renderer.fill(CGRect(x: 0, y: 0, width: 180, height: 180))
            dot.setFill()
            renderer.cgContext.fillEllipse(in: frame)
            extra?(renderer.cgContext)
        }
    }

    private func fill(_ color: UIColor, _ rect: CGRect) -> (CGContext) -> Void {
        { context in
            context.setFillColor(color.cgColor)
            context.fill(rect)
        }
    }

    func testWhiteAndBlackPaperIsRemoved() throws {
        for paper in [UIColor.white, UIColor.black] {
            let mark = try XCTUnwrap(BrandMark(icon: icon(paper: paper, dot: .red)))
            XCTAssertEqual(mark.style, .logo)
            XCTAssertFalse(mark.isBlack)
            XCTAssertFalse(mark.needsPaper)
            // 동그라미만 남는다
            XCTAssertEqual(mark.image.size.width, 80, accuracy: 2)
            XCTAssertEqual(mark.image.size.height, 80, accuracy: 2)
        }
    }

    func testRemovedPaperIsClearAndLogoKeepsItsColor() throws {
        let source = try XCTUnwrap(icon(paper: .white, dot: .red).cgImage)
        let pixels = try XCTUnwrap(BrandMarkMaker.read(source))
        let logo = try XCTUnwrap(BrandMarkMaker.cutOut(pixels))
        let corner = (30 * 180 + 30) * 4
        let center = (90 * 180 + 90) * 4
        XCTAssertEqual(logo.pixels[corner + 3], 0)
        XCTAssertEqual(logo.pixels[center + 3], 255)
        XCTAssertGreaterThan(logo.pixels[center], 240)
        XCTAssertLessThan(logo.pixels[center + 1], 60)
        XCTAssertGreaterThan(logo.tint.red, 240)
    }

    /// 모서리의 희미한 점(넷플릭스 아이콘의 테두리 빛) 때문에 로고가 작아지면 안 된다
    func testFaintCornerDotDoesNotStretchTheLogo() throws {
        let speck = fill(UIColor(white: 0.13, alpha: 1), CGRect(x: 14, y: 14, width: 1, height: 1))
        let mark = try XCTUnwrap(BrandMark(icon: icon(paper: .black, dot: .red, extra: speck)))
        XCTAssertEqual(mark.image.size.width, 80, accuracy: 2)
        XCTAssertEqual(mark.image.size.height, 80, accuracy: 2)
    }

    func testBlackLogoIsKnown() throws {
        let mark = try XCTUnwrap(BrandMark(icon: icon(paper: .white, dot: .black)))
        XCTAssertEqual(mark.style, .logo)
        XCTAssertTrue(mark.isBlack)
        XCTAssertFalse(mark.needsPaper)
    }

    /// 검은 바탕의 흰 로고(무신사)는 바탕을 떼면 밝은 화면에서 안 보인다
    func testWhiteLogoKeepsItsBlackPaper() {
        XCTAssertEqual(BrandMark(icon: icon(paper: .black, dot: .white))?.style, .whole)
    }

    /// 색 로고에 검은 글자가 섞이면(맘스터치) 다크 모드에서 원래의 흰 바탕이 있어야 한다
    func testDarkLettersNeedPaper() {
        let text = fill(.black, CGRect(x: 50, y: 135, width: 80, height: 14))
        let mark = BrandMark(icon: icon(paper: .white, dot: .orange, extra: text))
        XCTAssertEqual(mark?.style, .logo)
        XCTAssertEqual(mark?.needsPaper, true)
    }

    func testColoredPaperIsKept() {
        let mark = BrandMark(icon: icon(paper: .blue, dot: .white))
        XCTAssertEqual(mark?.style, .whole)
        XCTAssertEqual(mark?.image.size.width, 180)
    }

    /// 그림이 가장자리에 닿아 있고 나머지는 희면 흰 곳만 비운다
    func testWhiteAroundWidePictureIsRemoved() {
        let picture = fill(.purple, CGRect(x: 0, y: 100, width: 180, height: 80))
        let mark = BrandMark(icon: icon(paper: .white, dot: .red, extra: picture))
        XCTAssertEqual(mark?.style, .wide)
        XCTAssertEqual(mark?.image.size.width, 180)
        XCTAssertEqual(mark?.needsPaper, true)
    }

    /// 홈페이지에서 받은 로고: 투명한 바탕은 희게, 네모로 만든다
    func testWebsiteLogoBecomesASquareIcon() throws {
        let wide = clearPicture(size: CGSize(width: 300, height: 150)) { context in
            context.setFillColor(UIColor.red.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: 300, height: 150))
        }
        let icon = try XCTUnwrap(BrandMarkMaker.squared(wide))
        XCTAssertEqual(icon.size, CGSize(width: 180, height: 180))
        // 양옆 끝까지 찬 글자는 줄여서 놓으니 바탕을 뗀 로고가 된다
        let mark = try XCTUnwrap(BrandMark(icon: icon))
        XCTAssertEqual(mark.style, .logo)
        XCTAssertEqual(mark.image.size.width, 126, accuracy: 3)
    }

    /// 둥근 로고와 색 바탕의 네모 로고는 줄이지 않고 동그라미에 꽉 채운다
    func testRoundAndColoredWebsiteLogosFillTheCircle() throws {
        let round = clearPicture(size: CGSize(width: 200, height: 200)) { context in
            context.setFillColor(UIColor.blue.cgColor)
            context.fillEllipse(in: CGRect(x: 0, y: 0, width: 200, height: 200))
        }
        let colored = clearPicture(size: CGSize(width: 200, height: 200)) { context in
            context.setFillColor(UIColor.orange.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
        }
        for picture in [round, colored] {
            let icon = try XCTUnwrap(BrandMarkMaker.squared(picture))
            XCTAssertEqual(BrandMark(icon: icon)?.style, .whole)
        }
    }

    /// 투명하기만 하거나 흰 로고뿐인 그림은 흰 화면에서 안 보이니 쓰지 않는다
    func testInvisibleWebsitePictureIsNotUsed() {
        XCTAssertNil(BrandMarkMaker.squared(clearPicture(size: CGSize(width: 50, height: 50)) { _ in }))
    }

    private func clearPicture(size: CGSize, draw: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { draw($0.cgContext) }
    }

    func testLogoStaysInsideTheCircle() {
        for size in [CGSize(width: 80, height: 80), CGSize(width: 160, height: 40), CGSize(width: 40, height: 160)] {
            let share = BrandMark.share(of: size)
            XCTAssertLessThan(hypot(share.width, share.height), 0.83)
            XCTAssertLessThanOrEqual(share.height, 0.6001)
            XCTAssertEqual(share.width / share.height, size.width / size.height, accuracy: 0.001)
        }
        XCTAssertEqual(BrandMark.share(of: .zero), .zero)
    }
}
