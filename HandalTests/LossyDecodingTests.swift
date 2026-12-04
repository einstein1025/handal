import XCTest
@testable import Handal

/// 저장 파일의 항목 하나가 깨져도 나머지 데이터가 살아남는지 확인한다.
final class LossyDecodingTests: XCTestCase {
    func testBrokenElementIsSkippedAndOthersSurvive() throws {
        let json = """
        {
          "transactions": [
            { "id": "11111111-1111-1111-1111-111111111111", "kind": "expense", "amount": 4500, "title": "커피", "date": "2026-12-04T03:00:00Z" },
            { "kind": "expense", "amount": 9900, "title": "id 없음", "date": "2026-12-04T03:00:00Z" },
            "문자열은 거래가 아니에요",
            null,
            { "id": "33333333-3333-3333-3333-333333333333", "kind": "income", "amount": 500000, "title": "월급", "date": "2026-12-04T03:00:00Z" }
          ],
          "paymentMethods": [
            { "name": "id 없는 카드", "kind": "credit" },
            { "id": "22222222-2222-2222-2222-222222222222", "name": "국민카드", "kind": "credit" }
          ]
        }
        """
        let decoded = try DataFileStore.decode(Data(json.utf8))

        XCTAssertEqual(decoded.transactions.map(\.title), ["커피", "월급"])
        XCTAssertEqual(decoded.transactions.map(\.amount), [4500, 500_000])
        XCTAssertEqual(decoded.paymentMethods.contains { $0.name == "국민카드" }, true)
        XCTAssertEqual(decoded.paymentMethods.contains { $0.name == "id 없는 카드" }, false)
    }

    func testNonArrayValueBecomesEmpty() throws {
        let json = """
        { "transactions": { "oops": true }, "events": 3 }
        """
        let decoded = try DataFileStore.decode(Data(json.utf8))
        XCTAssertTrue(decoded.transactions.isEmpty)
        XCTAssertTrue(decoded.events.isEmpty)
    }

    func testPartiallyBrokenFileIsPreservedBeforeItCanBeOverwritten() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("LossyDecodingTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }

        let store = DataFileStore(directory: folder)
        let json = """
        { "transactions": [
            { "id": "11111111-1111-1111-1111-111111111111", "amount": 4500, "title": "커피", "date": "2026-12-04T03:00:00Z" },
            { "amount": 1, "title": "id 없음" }
        ] }
        """
        try Data(json.utf8).write(to: store.fileURL)

        let result = store.loadWithStatus()
        XCTAssertEqual(result.status, .loaded)
        XCTAssertEqual(result.data.transactions.map(\.title), ["커피"])

        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        XCTAssertTrue(names.contains { $0.hasPrefix("handal-data.partial-") }, "\(names)")
    }

    func testIntactFileCreatesNoPartialCopy() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("LossyDecodingTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }

        let store = DataFileStore(directory: folder)
        try store.save(DefaultData.makeInitial())
        _ = store.loadWithStatus()

        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        XCTAssertFalse(names.contains { $0.hasPrefix("handal-data.partial-") }, "\(names)")
    }

    func testBackupWhoseItemsAreAllUnreadableIsRejected() {
        let raw = Data(#"{ "transactions": [ { "nope": 1 }, { "nope": 2 } ], "events": [ 3 ] }"#.utf8)
        XCTAssertThrowsError(try DataFileStore.decodeBackup(raw)) { error in
            XCTAssertEqual(error as? DataFileStore.StoreError, .invalidBackup)
        }
    }

    func testDayKeyRejectsImpossibleDates() {
        XCTAssertNil(DayKey(string: "2026-02-29"))
        XCTAssertNil(DayKey(string: "2026-02-31"))
        XCTAssertNil(DayKey(string: "2026-04-31"))
        XCTAssertNil(DayKey(string: "2026-13-01"))
        XCTAssertNil(DayKey(string: "2026-12-00"))
        XCTAssertNotNil(DayKey(string: "2028-02-29"))
        XCTAssertNotNil(DayKey(string: "2000-02-29"))
        XCTAssertNil(DayKey(string: "2100-02-29"))
        XCTAssertEqual(DayKey(string: "2026-12-31"), DayKey(year: 2026, month: 12, day: 31))
    }

    func testLossyArrayDirectly() throws {
        struct Item: Decodable, Equatable { let value: Int }
        struct Box: Decodable {
            enum CodingKeys: String, CodingKey { case items }
            let items: [Item]
            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                items = c.lossyArray(.items, of: Item.self)
            }
        }
        let json = #"{ "items": [ { "value": 1 }, { "value": "two" }, {}, [1, 2], { "value": 3 } ] }"#
        let box = try JSONDecoder().decode(Box.self, from: Data(json.utf8))
        XCTAssertEqual(box.items, [Item(value: 1), Item(value: 3)])

        let missing = try JSONDecoder().decode(Box.self, from: Data("{}".utf8))
        XCTAssertTrue(missing.items.isEmpty)
    }
}
