import XCTest
@testable import Handal

/// App Group 찾기 + App Group 없이 쓰던 파일 옮기기 테스트
/// - Xcode 설치: Info.plist 의 그룹 그대로
/// - SideStore 설치: 그룹 뒤에 팀 ID 가 붙은 이름 (프로필·ALTAppGroups 에서 찾는다)
final class AppGroupResolverTests: XCTestCase {
    private let base = "group.com.example.handal"

    // MARK: - 후보 순서

    func testXcodeInstallTriesDeclaredGroupFirst() {
        let list = AppGroupResolver.candidates(base: base, provisioned: [base], sideloaded: [])
        XCTAssertEqual(list, [base])
    }

    func testSideStoreGroupWithTeamIDComesAfterDeclaredGroup() {
        let list = AppGroupResolver.candidates(
            base: base,
            provisioned: ["\(base).ABCDE12345"],
            sideloaded: ["\(base).ABCDE12345"]
        )
        XCTAssertEqual(list, [base, "\(base).ABCDE12345"])
    }

    func testOnlyGroupsStartingWithDeclaredGroupAndDotAreUsed() {
        let list = AppGroupResolver.candidates(
            base: base,
            provisioned: ["group.com.example.handalpro.ABCDE12345", "group.other.app", "\(base).ABCDE12345"],
            sideloaded: []
        )
        // handalpro 는 이름이 비슷할 뿐 다른 그룹이라 쓰지 않는다
        XCTAssertEqual(list, [base, "\(base).ABCDE12345"])
    }

    func testShorterSuffixedGroupIsTriedFirstAndOrderIsStable() {
        let list = AppGroupResolver.candidates(
            base: base,
            provisioned: ["\(base).ZZZ.extra", "\(base).BBBBB", "\(base).AAAAA"],
            sideloaded: ["\(base).AAAAA"]
        )
        XCTAssertEqual(list, [base, "\(base).AAAAA", "\(base).BBBBB", "\(base).ZZZ.extra"])
        // 앱과 위젯이 같은 그룹을 고르도록, 입력 순서가 달라도 결과는 같다
        let shuffled = AppGroupResolver.candidates(
            base: base,
            provisioned: ["\(base).AAAAA", "\(base).ZZZ.extra"],
            sideloaded: ["\(base).BBBBB"]
        )
        XCTAssertEqual(shuffled, list)
    }

    func testSingleUnrelatedGroupIsLastResort() {
        let list = AppGroupResolver.candidates(base: base, provisioned: ["group.renamed.by.tool"], sideloaded: [])
        XCTAssertEqual(list, [base, "group.renamed.by.tool"])
    }

    func testSeveralUnrelatedGroupsAreNotGuessed() {
        let list = AppGroupResolver.candidates(base: base, provisioned: ["group.a", "group.b"], sideloaded: [])
        XCTAssertEqual(list, [base])
    }

    func testMissingOrPlaceholderDeclaredGroup() {
        XCTAssertNil(AppGroupResolver.normalized("$(APP_GROUP_ID)"))
        XCTAssertNil(AppGroupResolver.normalized("   "))
        XCTAssertEqual(AppGroupResolver.normalized(" \(base)\n"), base)
        XCTAssertEqual(AppGroupResolver.candidates(base: nil, provisioned: ["\(base).ABCDE12345"], sideloaded: []),
                       ["\(base).ABCDE12345"])
        XCTAssertEqual(AppGroupResolver.candidates(base: nil, provisioned: [], sideloaded: []), [])
    }

    // MARK: - 프로필 읽기

    /// 실제 프로필처럼 앞뒤에 서명(이진 데이터)이 붙은 XML plist
    private func makeProfile(groups: [String]?) throws -> Data {
        var entitlements: [String: Any] = [
            "application-identifier": "ABCDE12345.com.example.handal.ABCDE12345",
            "get-task-allow": true,
        ]
        if let groups {
            entitlements[AppGroupResolver.entitlementKey] = groups
        }
        let plist: [String: Any] = [
            "Name": "SideStore com example handal",
            "TeamIdentifier": ["ABCDE12345"],
            "ExpirationDate": Date(timeIntervalSince1970: 0),
            "Entitlements": entitlements,
        ]
        let xml = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        var data = Data([0x30, 0x82, 0x0F, 0x00, 0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x07, 0x02])
        data.append(xml)
        data.append(Data([0xA0, 0x82, 0x0B, 0x00, 0x30, 0x82, 0x03, 0xFF, 0x00, 0x3C]))
        return data
    }

    func testReadsGroupsFromProfileEvenWhenExpired() throws {
        let data = try makeProfile(groups: ["\(base).ABCDE12345"])
        XCTAssertEqual(AppGroupResolver.provisionedGroups(fromProfile: data), ["\(base).ABCDE12345"])
    }

    func testProfileWithoutGroupsOrGarbageGivesEmpty() throws {
        XCTAssertEqual(AppGroupResolver.provisionedGroups(fromProfile: try makeProfile(groups: nil)), [])
        XCTAssertEqual(AppGroupResolver.provisionedGroups(fromProfile: Data("not a profile".utf8)), [])
        XCTAssertEqual(AppGroupResolver.provisionedGroups(fromProfile: Data("<?xml broken".utf8)), [])
        XCTAssertEqual(AppGroupResolver.provisionedGroups(fromProfile: Data()), [])
    }

    func testBundleWithoutProfileGivesEmpty() {
        // 테스트 번들에는 embedded.mobileprovision 이 없다 (시뮬레이터)
        XCTAssertEqual(AppGroupResolver.provisionedGroups(in: Bundle(for: AppGroupResolverTests.self)), [])
    }

    // MARK: - App Group 없이 쓰던 파일 옮기기

    private func makeDirectories() throws -> (legacy: URL, group: URL) {
        let root = TestFactory.makeTemporaryDirectory()
        addTeardownBlock {
            try? FileManager.default.removeItem(at: root)
        }
        let legacy = root.appendingPathComponent("ApplicationSupport/Handal", isDirectory: true)
        let group = root.appendingPathComponent("Group", isDirectory: true)
        try FileManager.default.createDirectory(at: legacy, withIntermediateDirectories: true)
        return (legacy, group)
    }

    func testMovesLegacyFileIntoEmptyGroup() throws {
        let dirs = try makeDirectories()
        let content = Data(#"{"transactions":[]}"#.utf8)
        try content.write(to: dirs.legacy.appendingPathComponent(DataFileStore.fileName))

        let moved = DataFileStore.migrateLegacyFileIfNeeded(from: dirs.legacy, to: dirs.group, now: Date(timeIntervalSince1970: 1_000))
        XCTAssertTrue(moved)
        XCTAssertEqual(try Data(contentsOf: dirs.group.appendingPathComponent(DataFileStore.fileName)), content)
        // 옛 파일은 이름을 바꿔 남기고, 임시 파일은 남지 않는다
        let legacyNames = try FileManager.default.contentsOfDirectory(atPath: dirs.legacy.path)
        XCTAssertEqual(legacyNames, ["handal-data.migrated-1000.json"])
        let groupNames = try FileManager.default.contentsOfDirectory(atPath: dirs.group.path)
        XCTAssertEqual(groupNames, [DataFileStore.fileName])

        // 두 번째 실행에서는 아무것도 하지 않는다
        XCTAssertFalse(DataFileStore.migrateLegacyFileIfNeeded(from: dirs.legacy, to: dirs.group))
    }

    func testNeverOverwritesExistingGroupFile() throws {
        let dirs = try makeDirectories()
        try FileManager.default.createDirectory(at: dirs.group, withIntermediateDirectories: true)
        let legacyContent = Data("old".utf8)
        let groupContent = Data("new".utf8)
        try legacyContent.write(to: dirs.legacy.appendingPathComponent(DataFileStore.fileName))
        try groupContent.write(to: dirs.group.appendingPathComponent(DataFileStore.fileName))

        XCTAssertFalse(DataFileStore.migrateLegacyFileIfNeeded(from: dirs.legacy, to: dirs.group))
        XCTAssertEqual(try Data(contentsOf: dirs.group.appendingPathComponent(DataFileStore.fileName)), groupContent)
        XCTAssertEqual(try Data(contentsOf: dirs.legacy.appendingPathComponent(DataFileStore.fileName)), legacyContent)
    }

    func testNothingToMoveOrSameFolder() throws {
        let dirs = try makeDirectories()
        XCTAssertFalse(DataFileStore.migrateLegacyFileIfNeeded(from: dirs.legacy, to: dirs.group))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dirs.group.path))

        try Data("x".utf8).write(to: dirs.legacy.appendingPathComponent(DataFileStore.fileName))
        XCTAssertFalse(DataFileStore.migrateLegacyFileIfNeeded(from: dirs.legacy, to: dirs.legacy))
        XCTAssertTrue(FileManager.default.fileExists(atPath: dirs.legacy.appendingPathComponent(DataFileStore.fileName).path))
    }

    func testMovedFileLoadsInStore() throws {
        let dirs = try makeDirectories()
        var data = TestFactory.baseData()
        data.transactions = [TestFactory.expense(12_000, on: TestDates.date(2026, 12, 3), title: "점심")]
        try DataFileStore(directory: dirs.legacy).save(data)

        XCTAssertTrue(DataFileStore.migrateLegacyFileIfNeeded(from: dirs.legacy, to: dirs.group))
        let loaded = DataFileStore(directory: dirs.group, usesAppGroup: true, appGroupIdentifier: "\(base).ABCDE12345").loadWithStatus()
        XCTAssertEqual(loaded.status, .loaded)
        XCTAssertEqual(loaded.data.transactions.map(\.title), ["점심"])
    }
}
