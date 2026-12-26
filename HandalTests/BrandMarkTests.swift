import UIKit
import XCTest
@testable import Handal

final class BrandMarkTests: XCTestCase {
    /// 바탕 위에 동그라미 하나를 그린 아이콘
    private func icon(paper: UIColor, dot: UIColor, extra: ((CGContext) -> Void)? = nil) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 180, height: 180), format: format).image { renderer in
            paper.setFill()
            renderer.fill(CGRect(x: 0, y: 0, width: 180, height: 180))
            extra?(renderer.cgContext)
            dot.setFill()
            renderer.cgContext.fillEllipse(in: CGRect(x: 50, y: 50, width: 80, height: 80))
        }
    }

    func testWhiteAndBlackPaperIsRemoved() throws {
        for paper in [UIColor.white, UIColor.black] {
            let mark = try XCTUnwrap(BrandMark(icon: icon(paper: paper, dot: .red)))
            XCTAssertTrue(mark.isCutOut)
            XCTAssertFalse(mark.isBlack)
            // 동그라미만 남는다
            XCTAssertEqual(mark.image.size.width, 80, accuracy: 2)
            XCTAssertEqual(mark.image.size.height, 80, accuracy: 2)
        }
    }

    func testRemovedPaperIsClearAndLogoKeepsItsColor() throws {
        let source = try XCTUnwrap(icon(paper: .white, dot: .red).cgImage)
        let pixels = try XCTUnwrap(BrandMarkMaker.read(source))
        let logo = try XCTUnwrap(BrandMarkMaker.cutOut(pixels, side: BrandMarkMaker.side))
        let corner = (30 * 180 + 30) * 4
        let center = (90 * 180 + 90) * 4
        XCTAssertEqual(logo.pixels[corner + 3], 0)
        XCTAssertEqual(logo.pixels[center + 3], 255)
        XCTAssertGreaterThan(logo.pixels[center], 240)
        XCTAssertLessThan(logo.pixels[center + 1], 60)
        XCTAssertGreaterThan(logo.tint.red, 240)
    }

    func testBlackLogoIsKnown() throws {
        let mark = try XCTUnwrap(BrandMark(icon: icon(paper: .white, dot: .black)))
        XCTAssertTrue(mark.isCutOut)
        XCTAssertTrue(mark.isBlack)
    }

    func testColoredOrMixedPaperIsKept() throws {
        let colored = try XCTUnwrap(BrandMark(icon: icon(paper: .blue, dot: .white)))
        XCTAssertFalse(colored.isCutOut)
        XCTAssertEqual(colored.image.size.width, 180)

        let mixed = icon(paper: .white, dot: .red) { context in
            UIColor.purple.setFill()
            context.fill(CGRect(x: 0, y: 100, width: 180, height: 80))
        }
        XCTAssertEqual(BrandMark(icon: mixed)?.isCutOut, false)
    }
}
