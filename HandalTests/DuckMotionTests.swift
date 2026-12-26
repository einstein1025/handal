import UIKit
import XCTest
@testable import Handal

final class DuckMotionTests: XCTestCase {
    func testPicturesExistAndMatchInSize() {
        let names = ["DuckHead", "DuckBody", "DuckBodyFull", "DuckLegLeft", "DuckLegRight", "DuckEyesSmile", "DuckEyesTired"]
        let sizes = names.map { UIImage(named: $0)?.size }
        XCTAssertFalse(sizes.contains(nil))
        XCTAssertEqual(Set(sizes.compactMap { $0.map { [$0.width, $0.height] } }).count, 1)
    }

    func testTravelStartsAndEndsGentlyAndNeverGoesBack() {
        XCTAssertEqual(DuckMotion.travel(-1), 0)
        XCTAssertEqual(DuckMotion.travel(0), 0)
        XCTAssertEqual(DuckMotion.travel(1), 1, accuracy: 0.0001)
        XCTAssertEqual(DuckMotion.travel(2), 1, accuracy: 0.0001)
        var last = 0.0
        for step in 1...100 {
            let now = DuckMotion.travel(Double(step) / 100)
            XCTAssertGreaterThanOrEqual(now, last)
            // 한 번에 훌쩍 건너뛰지 않는다
            XCTAssertLessThan(now - last, 0.02)
            last = now
        }
    }

    func testWalkingLiftsOneFootAtATime() {
        var sawLeft = false
        var sawRight = false
        for step in 0...120 {
            let pose = DuckMotion.walking(elapsed: Double(step) / 60, duration: 2)
            XCTAssertTrue(pose.leftFoot == 0 || pose.rightFoot == 0)
            sawLeft = sawLeft || pose.leftFoot > 0.5
            sawRight = sawRight || pose.rightFoot > 0.5
        }
        XCTAssertTrue(sawLeft && sawRight)
        XCTAssertEqual(DuckMotion.walking(elapsed: 0, duration: 2), DuckPose())
        XCTAssertEqual(DuckMotion.walking(elapsed: 2, duration: 2), DuckPose())
    }

    func testBellyFillsUpOnlyWhenOverBudget() {
        XCTAssertEqual(DuckMotion.resting(5).fullness, 0)
        XCTAssertEqual(DuckMotion.stuffed(0).fullness, 0)
        XCTAssertEqual(DuckMotion.stuffed(3).fullness, 1)
        XCTAssertEqual(DuckMotion.stuffed(3).eyes, .tired)
        XCTAssertNotNil(DuckMotion.stuffed(3).sweatRight)
        XCTAssertEqual(DuckMotion.stuffedStill.fullness, 1)
    }

    func testTapHopsButAFullDuckStaysOnTheGround() {
        XCTAssertGreaterThan(DuckMotion.tapped(0.29, on: DuckPose()).hop, 0.2)
        XCTAssertEqual(DuckMotion.tapped(0.29, on: DuckMotion.stuffed(3)).hop, 0)
        let resting = DuckMotion.resting(5)
        XCTAssertEqual(DuckMotion.tapped(2, on: resting), resting)
    }

    func testTripMovesFromStartToGoal() {
        let start = Date(timeIntervalSince1970: 1_000)
        let trip = DuckTrip(from: 0.2, to: 0.7, start: start, duration: 2)
        XCTAssertEqual(trip.ratio(at: start.addingTimeInterval(-1)), 0.2, accuracy: 0.0001)
        XCTAssertEqual(trip.ratio(at: trip.end), 0.7, accuracy: 0.0001)
        let still = DuckTrip(from: 0.7, to: 0.7, start: start, duration: 0)
        XCTAssertEqual(still.ratio(at: start), 0.7)
    }
}
