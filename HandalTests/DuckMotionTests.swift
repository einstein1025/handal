import UIKit
import XCTest
@testable import Handal

final class DuckMotionTests: XCTestCase {
    func testPicturesExistAndMatchInSize() {
        // 한 모습의 조각은 크기가 같아야 그대로 겹쳐진다
        let looks: [String: [String]] = [
            "DuckCalm": ["Head", "Body", "ArmLeft", "ArmRight", "LegLeft", "LegRight", "Blink"],
            "DuckFull": ["Head", "Body", "Arm", "LegLeft", "LegRight"],
            "DuckTired": ["Head", "Body", "LegLeft", "LegRight"],
            "DuckFaint": ["Head", "Body", "Arm", "Foot", "Leg"],
        ]
        for (look, parts) in looks {
            let sizes = parts.map { UIImage(named: look + $0)?.size }
            XCTAssertFalse(sizes.contains(nil), look)
            XCTAssertEqual(Set(sizes.compactMap { $0.map { [$0.width, $0.height] } }).count, 1, look)
        }
        XCTAssertNotNil(UIImage(named: "DuckSweatBig"))
        XCTAssertNotNil(UIImage(named: "DuckSweatSmall"))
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

    func testLookFollowsTheShareOfTheBudget() {
        XCTAssertEqual(DuckLook(walkedTo: 0), .calm)
        XCTAssertEqual(DuckLook(walkedTo: 0.499), .calm)
        XCTAssertEqual(DuckLook(walkedTo: 0.5), .full)
        XCTAssertEqual(DuckLook(walkedTo: 0.799), .full)
        XCTAssertEqual(DuckLook(walkedTo: 0.8), .tired)
        XCTAssertEqual(DuckLook(walkedTo: 1), .tired)
    }

    func testDuckChangesOnTheWayAndFaintsOnlyWhenOverBudget() {
        let start = Date(timeIntervalSince1970: 1_000)
        func look(_ trip: DuckTrip, _ seconds: Double) -> DuckLook {
            trip.pose(at: start.addingTimeInterval(seconds)).look
        }
        let whole = DuckTrip(from: 0, to: 1, start: start, duration: 3)
        XCTAssertEqual(look(whole, 0.5), .calm)
        XCTAssertEqual(look(whole, 1.9), .full)
        XCTAssertEqual(look(whole, 2.9), .tired)
        // 예산을 딱 맞춰 쓴 것은 넘은 것이 아니다
        XCTAssertEqual(look(whole, 20), .tired)

        var over = whole
        over.isOver = true
        XCTAssertEqual(look(over, 2.9), .tired)
        XCTAssertFalse(over.isFainted(at: over.end))
        XCTAssertEqual(look(over, 3 + DuckMotion.landing + 0.01), .fainted)
        XCTAssertTrue(over.isFainted(at: over.settled))
        XCTAssertFalse(whole.isFainted(at: start.addingTimeInterval(20)))
    }

    func testLookForTheShareSpent() {
        XCTAssertEqual([0, 0.49, 0.5, 0.79, 0.8, 1, 1.01].map { DuckLook(spent: $0) }, [.calm, .calm, .full, .full, .tired, .tired, .fainted])
    }

    func testDuckGetsUpBeforeWalkingBack() {
        let start = Date(timeIntervalSince1970: 1_000)
        let lying = DuckMotion.resting(8, look: .fainted)
        let trip = DuckTrip(from: 1, to: 0.9, start: start, duration: 1, wait: 0.55, before: lying)
        // 넘어진 자리에서 일어나는 동안에는 돌아서지 않는다
        XCTAssertEqual(trip.pose(at: start.addingTimeInterval(-0.55)).fall, 1, accuracy: 0.0001)
        XCTAssertFalse(trip.facesLeft(at: start.addingTimeInterval(-0.1)))
        XCTAssertEqual(trip.pose(at: start.addingTimeInterval(-0.001)).fall, 0, accuracy: 0.001)
        XCTAssertTrue(trip.facesLeft(at: start))
        XCTAssertEqual(trip.pose(at: start.addingTimeInterval(0.5)).look, .tired)
    }

    func testSweatDoesNotJumpWhenTheDuckStops() throws {
        let trip = DuckTrip(from: 0, to: 0.9, start: Date(timeIntervalSinceReferenceDate: 100), duration: 3)
        let before = try XCTUnwrap(trip.pose(at: trip.end.addingTimeInterval(-0.001)).bigSweat)
        let after = try XCTUnwrap(trip.pose(at: trip.end.addingTimeInterval(0.001)).bigSweat)
        XCTAssertEqual(before, after, accuracy: 0.01)
    }

    func testChangesHappenWhereTheLookChanges() {
        let trip = DuckTrip(from: 0, to: 0.9, start: Date(timeIntervalSince1970: 0), duration: 3)
        XCTAssertEqual(trip.changes.count, 2)
        for (change, mark) in zip(trip.changes, DuckLook.marks) {
            XCTAssertEqual(trip.ratio(at: Date(timeIntervalSince1970: change)), mark, accuracy: 0.0001)
        }
        XCTAssertEqual(DuckTrip(from: 0, to: 0.4, start: .now, duration: 2).changes, [])
        XCTAssertEqual(DuckTrip(from: 0.7, to: 0.3, start: .now, duration: 2).changes.count, 1)
        // 바뀌는 순간에 가장 움츠려서 그림이 바뀌는 게 눈에 안 띈다
        XCTAssertLessThan(DuckMotion.changing(0, on: DuckPose()).squash, 0.9)
        XCTAssertEqual(DuckMotion.changing(1, on: DuckPose()), DuckPose())
    }

    func testFallingEndsWhereLyingBegins() {
        let before = DuckMotion.resting(DuckMotion.landing - 0.001, look: .fainted)
        XCTAssertEqual(before.look, .tired)
        XCTAssertEqual(before.fall, 1, accuracy: 0.02)
        XCTAssertEqual(DuckMotion.resting(DuckMotion.landing, look: .fainted).fall, 1)
        XCTAssertEqual(DuckMotion.resting(DuckMotion.fallStart, look: .fainted).fall, 0, accuracy: 0.0001)
    }

    func testOnlyTheTiredDuckSweats() {
        XCTAssertNil(DuckMotion.resting(3, look: .calm).bigSweat)
        XCTAssertNil(DuckMotion.resting(3, look: .full).bigSweat)
        XCTAssertNotNil(DuckMotion.resting(3, look: .tired).bigSweat)
        XCTAssertNil(DuckMotion.resting(3, look: .fainted).bigSweat)
        XCTAssertNotNil(DuckMotion.still(.tired).bigSweat)
        XCTAssertEqual(DuckMotion.still(.calm), DuckPose())
    }

    func testTapHopsLessAsTheBellyFills() {
        let calm = DuckMotion.tapped(0.29, on: DuckMotion.resting(5, look: .calm)).hop
        let full = DuckMotion.tapped(0.29, on: DuckMotion.resting(5, look: .full)).hop
        XCTAssertGreaterThan(calm, full)
        XCTAssertGreaterThan(full, 0)
        XCTAssertEqual(DuckMotion.tapped(0.29, on: DuckMotion.resting(5, look: .tired)).hop, 0)
        XCTAssertEqual(DuckMotion.tapped(0.29, on: DuckMotion.resting(5, look: .fainted)).hop, 0)
        let resting = DuckMotion.resting(5, look: .calm)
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
