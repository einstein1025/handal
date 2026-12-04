import XCTest
@testable import Handal

final class DataFileStoreTests: XCTestCase {
    private var directories: [URL] = []

    override func tearDown() {
        for directory in directories {
            try? FileManager.default.removeItem(at: directory)
        }
        directories.removeAll()
        super.tearDown()
    }

    private func makeStore(readOnly: Bool = false) -> DataFileStore {
        let directory = TestFactory.makeTemporaryDirectory()
        directories.append(directory)
        return DataFileStore(directory: directory, isReadOnly: readOnly)
    }

    private func sampleData() -> AppData {
        var data = TestFactory.baseData()
        data.settings.defaultMonthlyBudget = 700_000
        data.settings.hasCompletedOnboarding = true
        data.transactions = [
            TestFactory.expense(12_000, on: TestDates.date(2026, 12, 3), title: "점심", payment: PaymentMethod.cashID),
            TestFactory.income(3_000_000, on: TestDates.date(2026, 12, 25, 9), title: "월급"),
        ]
        data.events = [
            TestFactory.event("스터디", start: TestDates.date(2026, 12, 1, 20), end: TestDates.date(2026, 12, 1, 22), repeatRule: .weekly),
        ]
        data.recurringRules = [
            TestFactory.rule(title: "넷플릭스", amount: 17_000, day: 5, start: TestDates.month(2026, 11)),
        ]
        return data
    }

    // MARK: - Load / Save

    func testMissingFileReturnsDefaults() {
        let store = makeStore()
        XCTAssertFalse(store.fileExists)

        let result = store.loadWithStatus()
        XCTAssertEqual(result.status, .missing)
        XCTAssertTrue(result.data.paymentMethods.contains { $0.id == PaymentMethod.cashID })
        XCTAssertTrue(result.data.categories.contains { $0.kind == .expense })
        XCTAssertTrue(result.data.categories.contains { $0.kind == .income })
        XCTAssertTrue(result.data.transactions.isEmpty)
        XCTAssertFalse(result.data.settings.hasCompletedOnboarding)
        // 불러오기만으로는 파일을 만들지 않는다
        XCTAssertFalse(store.fileExists)
    }

    func testSaveThenLoad() throws {
        let store = makeStore()
        let data = sampleData()
        try store.save(data)
        XCTAssertTrue(store.fileExists)
        XCTAssertEqual(store.fileURL.lastPathComponent, DataFileStore.fileName)

        let result = store.loadWithStatus()
        XCTAssertEqual(result.status, .loaded)
        XCTAssertEqual(result.data, data)

        // 다른 인스턴스(위젯처럼 읽기 전용)도 같은 파일을 읽는다
        let reader = DataFileStore(directory: store.directoryURL, isReadOnly: true)
        XCTAssertEqual(reader.load(), data)
    }

    func testSaveOverwritesPreviousFile() throws {
        let store = makeStore()
        var data = sampleData()
        try store.save(data)
        data.transactions.removeAll()
        data.settings.defaultMonthlyBudget = 0
        try store.save(data)

        let loaded = store.load()
        XCTAssertTrue(loaded.transactions.isEmpty)
        XCTAssertEqual(loaded.settings.defaultMonthlyBudget, 0)
    }

    func testLoadFillsMissingEssentials() throws {
        let store = makeStore()
        var data = AppData()
        data.settings.defaultMonthlyBudget = 123_000
        try store.save(data)

        let loaded = store.load()
        XCTAssertTrue(loaded.paymentMethods.contains { $0.id == PaymentMethod.cashID })
        XCTAssertFalse(loaded.categories.isEmpty)
        XCTAssertEqual(loaded.settings.defaultMonthlyBudget, 123_000)
    }

    func testCorruptFileIsPreservedAndDefaultsReturned() throws {
        let store = makeStore()
        try FileManager.default.createDirectory(at: store.directoryURL, withIntermediateDirectories: true)
        let garbage = Data("{ 이건 JSON 이 아니에요".utf8)
        try garbage.write(to: store.fileURL)

        let result = store.loadWithStatus()
        guard case .recoveredFromCorruption(let backupURL) = result.status else {
            XCTFail("손상 파일 상태가 아님: \(result.status)")
            return
        }
        let backup = try XCTUnwrap(backupURL)
        XCTAssertTrue(backup.lastPathComponent.hasPrefix("handal-data.corrupt-"))
        XCTAssertEqual(try Data(contentsOf: backup), garbage)
        // 원래 파일은 그대로 (복사만 한다)
        XCTAssertEqual(try Data(contentsOf: store.fileURL), garbage)

        XCTAssertTrue(result.data.paymentMethods.contains { $0.id == PaymentMethod.cashID })
        XCTAssertTrue(result.data.transactions.isEmpty)
    }

    func testWrongShapeJSONIsTreatedAsCorrupt() throws {
        let store = makeStore()
        try FileManager.default.createDirectory(at: store.directoryURL, withIntermediateDirectories: true)
        try Data("[1, 2, 3]".utf8).write(to: store.fileURL)

        let result = store.loadWithStatus()
        guard case .recoveredFromCorruption = result.status else {
            XCTFail("손상 파일 상태가 아님: \(result.status)")
            return
        }
    }

    func testReadOnlyStoreDoesNotCopyCorruptFile() throws {
        let store = makeStore(readOnly: true)
        try FileManager.default.createDirectory(at: store.directoryURL, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.fileURL)

        let result = store.loadWithStatus()
        XCTAssertEqual(result.status, .recoveredFromCorruption(backupURL: nil))

        let contents = try FileManager.default.contentsOfDirectory(atPath: store.directoryURL.path)
        XCTAssertEqual(contents, [DataFileStore.fileName])
    }

    // MARK: - Backup

    func testBackupFileName() {
        XCTAssertEqual(DataFileStore.backupFileName(now: TestDates.date(2026, 12, 4, 15)), "한달-백업-2026-12-04.json")
        XCTAssertEqual(DataFileStore.backupFileName(now: TestDates.date(2027, 1, 9, 0, 5)), "한달-백업-2027-01-09.json")
    }

    func testExportAndImportBackupRoundTrip() throws {
        let store = makeStore()
        let data = sampleData()
        let url = try store.exportBackup(data, now: TestDates.date(2026, 12, 4, 15))
        defer { try? FileManager.default.removeItem(at: url) }

        XCTAssertEqual(url.lastPathComponent, "한달-백업-2026-12-04.json")
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))

        let imported = try store.importBackup(from: url)
        XCTAssertEqual(imported, data)
    }

    func testDecodeBackupAcceptsPartialBackup() throws {
        let raw = Data("{\"settings\": {\"defaultMonthlyBudget\": 300000}}".utf8)
        let decoded = try DataFileStore.decodeBackup(raw)
        XCTAssertEqual(decoded.settings.defaultMonthlyBudget, 300_000)
        // 필수 데이터는 채워진다
        XCTAssertTrue(decoded.paymentMethods.contains { $0.id == PaymentMethod.cashID })
        XCTAssertFalse(decoded.categories.isEmpty)
    }

    func testDecodeBackupRejectsUnrelatedJSON() {
        let samples = [
            "{\"foo\": 1}",
            "{}",
            "[1, 2, 3]",
            "\"hello\"",
            "이건 백업이 아니에요",
            "",
        ]
        for sample in samples {
            XCTAssertThrowsError(try DataFileStore.decodeBackup(Data(sample.utf8)), sample) { error in
                XCTAssertEqual(error as? DataFileStore.StoreError, .invalidBackup)
            }
        }
    }

    func testDecodeBackupRejectsBrokenKnownKeys() {
        // 알려진 키가 있어도 전체가 JSON 객체로 읽히지 않으면 거절
        let raw = Data("{\"transactions\": [".utf8)
        XCTAssertThrowsError(try DataFileStore.decodeBackup(raw)) { error in
            XCTAssertEqual(error as? DataFileStore.StoreError, .invalidBackup)
        }
    }

    func testImportFromMissingFileThrowsUnreadable() {
        let store = makeStore()
        let missing = store.directoryURL.appendingPathComponent("없는-파일.json")
        XCTAssertThrowsError(try store.importBackup(from: missing)) { error in
            XCTAssertEqual(error as? DataFileStore.StoreError, .unreadableFile)
        }
    }

    func testImportRejectsNonBackupFile() throws {
        let store = makeStore()
        try FileManager.default.createDirectory(at: store.directoryURL, withIntermediateDirectories: true)
        let url = store.directoryURL.appendingPathComponent("다른-앱.json")
        try Data("{\"foo\": 1}".utf8).write(to: url)
        XCTAssertThrowsError(try store.importBackup(from: url)) { error in
            XCTAssertEqual(error as? DataFileStore.StoreError, .invalidBackup)
        }
    }
}
