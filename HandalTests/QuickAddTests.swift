import XCTest
@testable import Handal

/// 앱을 열지 않고 적기(단축어 "바로 적기"): 저장, 되묻기, 거절
@MainActor
final class QuickAddTests: XCTestCase {
    private func makeDirectory() -> URL {
        let directory = TestFactory.makeTemporaryDirectory()
        addTeardownBlock {
            try? FileManager.default.removeItem(at: directory)
        }
        return directory
    }

    /// 기준 시각: 2026-12-10 12:00, 결제수단은 현금과 아빠카드
    private func makeStore(in directory: URL) -> AppStore {
        let store = AppStore(
            fileStore: DataFileStore(directory: directory),
            now: TestDates.date(2026, 12, 10, 12),
            sideEffectsEnabled: false
        )
        store.updateSettings { $0.hasCompletedOnboarding = true }
        if !store.data.paymentMethods.contains(where: { $0.name == "아빠카드" }) {
            store.save(PaymentMethod(name: "아빠카드", kind: .credit, createdAt: TestDates.fixedCreatedAt))
        }
        return store
    }

    private func add(_ text: String, to store: AppStore) -> QuickAddAnswer {
        QuickEntrySaver(store: store).add(text)
    }

    func testSavesAndTellsWhatItUnderstood() throws {
        let directory = makeDirectory()
        let store = makeStore(in: directory)
        XCTAssertEqual(add("지에스이십오 6000원 아빠", to: store), .saved("GS25 6,000원\n오늘 · 식비 · 아빠카드"))
        let record = try XCTUnwrap(store.data.transactions.first)
        XCTAssertEqual(store.data.transactions.count, 1)
        XCTAssertEqual(record.title, "GS25")
        XCTAssertEqual(record.amount, 6_000)
        XCTAssertEqual(store.paymentMethod(record.paymentMethodID)?.name, "아빠카드")
        // 파일에 남아 있고, 이어서 앱에서 바꿔도 사라지지 않는다
        store.setDefaultBudget(500_000)
        XCTAssertEqual(makeStore(in: directory).data.transactions.map(\.title), ["GS25"])
        // 곧바로 앱을 열면 되돌릴 수 있다
        XCTAssertTrue(try XCTUnwrap(store.toast).hasUndo)
    }

    func testAsksWhatIsMissingAndSavesNothing() {
        let store = makeStore(in: makeDirectory())
        XCTAssertEqual(add("점심", to: store), .needsMore("점심, 얼마였나요?"))
        XCTAssertEqual(add("아빠카드", to: store), .needsMore("얼마였나요?"))
        XCTAssertEqual(add("  ", to: store), .needsMore("무엇을 적을까요?"))
        XCTAssertTrue(store.data.transactions.isEmpty)
    }

    func testJoinsTheAnswerToTheFirstText() {
        XCTAssertEqual(QuickAddDesk.joined("점심 ", " 12000"), "점심 12000")
        XCTAssertEqual(QuickAddDesk.joined("점심", "점심 12000"), "점심 12000")
        XCTAssertEqual(QuickAddDesk.joined("", "점심 12000"), "점심 12000")
    }

    func testSavesEventsAndFixedCosts() {
        let store = makeStore(in: makeDirectory())
        XCTAssertEqual(add("내일 3시 치과", to: store), .saved("치과\n12월 11일 금요일 · 오후 3:00 – 4:00"))
        XCTAssertEqual(store.data.events.map(\.title), ["치과"])
        XCTAssertEqual(add("매달 20일 넷플릭스 17000 아빠카드", to: store), .saved("넷플릭스 17,000원\n고정 지출 · 매달 20일 · 아빠카드"))
        XCTAssertEqual(store.data.recurringRules.map(\.title), ["넷플릭스"])
        // 같은 것을 또 적으면 두 번 나가게 두지 않는다
        XCTAssertEqual(
            add("매달 20일 넷플릭스 17000", to: store),
            .refused("같은 이름의 고정 지출이 이미 있어요. 한달을 열어 확인해 주세요")
        )
        XCTAssertEqual(store.data.recurringRules.count, 1)
    }

    func testTellsWhenTheBudgetIsNearlyUsed() {
        let store = makeStore(in: makeDirectory())
        store.setDefaultBudget(10_000)
        XCTAssertEqual(add("점심 9000 아빠", to: store), .saved("점심 9,000원\n오늘 · 식비 · 아빠카드\n이번 달 예산의 80%를 썼어요"))
    }

    /// 잠금 화면에서도 보이므로, 숨기기로 한 사람에게는 내용을 말하지 않는다
    func testKeepsQuietWhenAmountsAreHidden() {
        let store = makeStore(in: makeDirectory())
        store.updateSettings { $0.hideAmountsInWidgets = true }
        XCTAssertEqual(add("점심 9000", to: store), .saved("적었어요"))
        store.updateSettings { $0.hideAmountsInWidgets = false; $0.appLockEnabled = true }
        XCTAssertEqual(add("커피 4500", to: store), .saved("적었어요"))
        XCTAssertEqual(store.data.transactions.count, 2)
    }

    func testRefusesBeforeTheFirstGuideIsDone() {
        let store = makeStore(in: makeDirectory())
        store.updateSettings { $0.hasCompletedOnboarding = false }
        guard case .refused = add("점심 12000", to: store) else { return XCTFail("저장하면 안 된다") }
        XCTAssertTrue(store.data.transactions.isEmpty)
    }

    /// 재시동 뒤 잠금을 풀기 전처럼 파일을 읽을 수 없으면 저장하지 않는다
    func testRefusesWhenTheFileCannotBeRead() throws {
        let directory = makeDirectory()
        // 파일 자리에 폴더가 있으면 '있는데 읽을 수 없는' 상태가 된다
        try FileManager.default.createDirectory(
            at: DataFileStore(directory: directory).fileURL,
            withIntermediateDirectories: true
        )
        let store = AppStore(
            fileStore: DataFileStore(directory: directory),
            now: TestDates.date(2026, 12, 10, 12),
            sideEffectsEnabled: false
        )
        XCTAssertFalse(store.canSaveToDisk)
        guard case .refused = add("점심 12000", to: store) else { return XCTFail("저장하면 안 된다") }
        XCTAssertTrue(store.data.transactions.isEmpty)
    }

    /// 파일에 적지 못했으면 저장했다고 하지 않고, 다시 적었을 때 두 번 들어가지 않게 화면에서도 지운다
    func testKeepsNothingWhenWritingFails() throws {
        let place = URL(fileURLWithPath: makeDirectory().path)
        // 폴더 자리에 파일이 있으면 그 안에 저장할 수 없다
        try Data().write(to: place)
        let store = AppStore(
            fileStore: DataFileStore(directory: place),
            now: TestDates.date(2026, 12, 10, 12),
            sideEffectsEnabled: false
        )
        store.updateSettings { $0.hasCompletedOnboarding = true }
        XCTAssertTrue(store.canSaveToDisk)
        guard case .refused = add("점심 12000", to: store) else { return XCTFail("저장했다고 하면 안 된다") }
        XCTAssertTrue(store.data.transactions.isEmpty)
        XCTAssertNil(store.toast)
    }
}
