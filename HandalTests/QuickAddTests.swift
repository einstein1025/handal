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
        XCTAssertEqual(said(add("지에스이십오 6000원 아빠", to: store)), "적었어요. GS25 6,000원 (오늘 · 식비 · 아빠카드)")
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

    /// 저장한 뒤 들려준 말 (저장하지 않았으면 nil)
    private func said(_ answer: QuickAddAnswer) -> String? {
        guard case .saved(let reply) = answer else { return nil }
        return reply.message
    }

    /// 저장한 뒤 보여 준 영수증 (저장하지 않았으면 nil)
    private func receipt(_ answer: QuickAddAnswer) -> QuickAddReceipt? {
        guard case .saved(let reply) = answer else { return nil }
        return reply.receipt
    }

    /// 되물은 말 (되묻지 않았으면 nil)
    private func asked(_ answer: QuickAddAnswer) -> String? {
        guard case .needsMore(let question) = answer else { return nil }
        return question.ask
    }

    /// 처음 글을 적고, 되물을 때마다 차례로 답한다
    private func talk(_ lines: [String], in store: AppStore) -> QuickAddAnswer {
        let saver = QuickEntrySaver(store: store)
        var answer = saver.add(lines[0])
        for line in lines.dropFirst() {
            guard case .needsMore(let question) = answer else { break }
            answer = saver.add(answer: line, to: question)
        }
        return answer
    }

    func testAsksWhatIsMissingAndSavesNothing() {
        let store = makeStore(in: makeDirectory())
        XCTAssertEqual(asked(add("점심", to: store)), "점심, 얼마였나요?")
        XCTAssertEqual(asked(add("아빠카드", to: store)), "얼마였나요?")
        XCTAssertEqual(asked(add("  ", to: store)), "무엇을 적을까요?")
        XCTAssertEqual(asked(add("내일 3시", to: store)), "무슨 일정인가요?")
        // 날짜도 금액도 없으면 일정인지 지출인지 모른다
        XCTAssertEqual(asked(add("회식", to: store)), "회식, 언제인가요? 쓴 돈이면 금액을 적어 주세요")
        XCTAssertEqual(asked(add("헬스장 매달", to: store)), "헬스장, 언제인가요? 쓴 돈이면 금액을 적어 주세요")
        XCTAssertTrue(store.data.transactions.isEmpty)
        XCTAssertTrue(store.data.events.isEmpty)
    }

    func testAnswersCompleteTheFirstText() {
        let cases: [(lines: [String], title: String, amount: Won, method: String?)] = [
            (["점심", "12000"], "점심", 12_000, nil),
            (["점심", "점심 12000"], "점심", 12_000, nil),
            // 되묻는 말에 보인 이름을 답에 또 적어도 한 번만, 처음에 적은 카드는 그대로
            (["점심 아빠", "점심 12000"], "점심", 12_000, "아빠카드"),
            (["지에스25 아빠", "GS25 6000"], "GS25", 6_000, "아빠카드"),
            (["아빠카드", "점심", "12000"], "점심", 12_000, "아빠카드"),
            // 말하듯 답해도 이름에 섞이지 않는다
            (["점심", "12000원이요"], "점심", 12_000, nil),
            (["점심", "만이천원이었어요"], "점심", 12_000, nil),
            (["점심", "오천"], "점심", 5_000, nil),
            // 알아듣지 못한 답은 버린다
            (["점심", "글쎄", "몰라", "12000"], "점심", 12_000, nil),
            (["월세", "50", "50만"], "월세", 500_000, nil),
            (["회식", "3만"], "회식", 30_000, nil),
        ]
        for item in cases {
            let store = makeStore(in: makeDirectory())
            guard case .saved = talk(item.lines, in: store) else {
                XCTFail("저장되지 않음: \(item.lines)")
                continue
            }
            XCTAssertEqual(store.data.transactions.map(\.title), [item.title], "\(item.lines)")
            XCTAssertEqual(store.data.transactions.map(\.amount), [item.amount], "\(item.lines)")
            if let method = item.method {
                XCTAssertEqual(store.paymentMethod(store.data.transactions.first?.paymentMethodID)?.name, method, "\(item.lines)")
            }
        }
    }

    func testAnswersCompleteEvents() throws {
        let store = makeStore(in: makeDirectory())
        XCTAssertEqual(said(talk(["내일 3시", "치과"], in: store)), "적었어요. 치과 (12월 11일 금요일 · 오후 3:00 – 4:00)")
        XCTAssertEqual(said(talk(["회식", "모르겠어", "내일"], in: store)), "적었어요. 회식 (12월 11일 금요일 · 하루 종일)")
        XCTAssertEqual(store.data.events.map(\.title), ["치과", "회식"])
        XCTAssertTrue(store.data.transactions.isEmpty)
    }

    /// 여러 줄이면 모자란 줄에 답을 잇는다
    func testAnswersGoToTheRightLine() {
        let store = makeStore(in: makeDirectory())
        XCTAssertEqual(said(talk(["점심\n커피 4500", "12000"], in: store)), "2건을 저장했어요")
        XCTAssertEqual(store.data.transactions.map(\.title), ["점심", "커피"])
        XCTAssertEqual(store.data.transactions.map(\.amount), [12_000, 4_500])
        let other = makeStore(in: makeDirectory())
        XCTAssertEqual(said(talk(["점심\n커피", "오천", "4500"], in: other)), "2건을 저장했어요")
        XCTAssertEqual(other.data.transactions.map(\.title), ["점심", "커피"])
        XCTAssertEqual(other.data.transactions.map(\.amount), [5_000, 4_500])
    }

    func testSavesEventsAndFixedCosts() {
        let store = makeStore(in: makeDirectory())
        XCTAssertEqual(said(add("내일 3시 치과", to: store)), "적었어요. 치과 (12월 11일 금요일 · 오후 3:00 – 4:00)")
        XCTAssertEqual(store.data.events.map(\.title), ["치과"])
        XCTAssertEqual(said(add("매달 20일 넷플릭스 17000 아빠카드", to: store)), "적었어요. 넷플릭스 17,000원 (고정 지출 · 매달 20일 · 아빠카드)")
        XCTAssertEqual(store.data.recurringRules.map(\.title), ["넷플릭스"])
        // 같은 것을 또 적으면 두 번 나가게 두지 않는다
        XCTAssertEqual(
            add("매달 20일 넷플릭스 17000", to: store),
            .refused("같은 이름의 고정 지출이 이미 있어요. 한달을 열어 확인해 주세요")
        )
        // 금액을 물어 놓고 거절하지 않는다
        XCTAssertEqual(
            add("매달 20일 넷플릭스", to: store),
            .refused("같은 이름의 고정 지출이 이미 있어요. 한달을 열어 확인해 주세요")
        )
        XCTAssertEqual(store.data.recurringRules.count, 1)
    }

    /// 창에서는 저장하기 전에 보여 주는 안내를 저장한 뒤에라도 들려준다
    func testTellsWhatWasSavedDifferently() {
        let store = makeStore(in: makeDirectory())
        XCTAssertEqual(
            said(add("매달 5일 월세 50만원 아빠카드", to: store)),
            "적었어요. 월세 500,000원 (고정 지출 · 매달 5일 · 아빠카드). 이번 달 5일 것도 적었어요"
        )
        XCTAssertEqual(store.data.transactions.map(\.title), ["월세"])
        XCTAssertEqual(
            said(add("노트북 120만원 12개월 할부 현금", to: store)),
            "적었어요. 노트북 1,200,000원 (오늘 · 쇼핑 · 현금). 할부는 신용카드로 쓸 때만 나눠 적어요"
        )
    }

    func testTellsWhenTheBudgetIsNearlyUsed() {
        let store = makeStore(in: makeDirectory())
        store.setDefaultBudget(10_000)
        XCTAssertEqual(said(add("점심 9000 아빠", to: store)), "적었어요. 점심 9,000원 (오늘 · 식비 · 아빠카드). 이번 달 예산의 80%를 썼어요")
    }

    /// 답하는 창에는 글 대신 영수증을 띄운다
    func testShowsAReceipt() throws {
        let store = makeStore(in: makeDirectory())
        let spent = try XCTUnwrap(receipt(add("지에스이십오 6000원 아빠", to: store)))
        XCTAssertEqual(spent.headline, "지출을 적었어요")
        XCTAssertEqual(spent.lines.map(\.title), ["GS25"])
        XCTAssertEqual(spent.lines.map(\.amount), [6_000])
        XCTAssertEqual(spent.lines.map(\.detail), ["오늘 · 식비 · 아빠카드"])
        XCTAssertEqual(spent.lines.map(\.icon), [.ledger(store.category(store.data.transactions.first?.categoryID))])
        XCTAssertEqual(spent.more, 0)
        XCTAssertEqual(spent.notes, [])

        let rule = try XCTUnwrap(receipt(add("매달 5일 월세 50만원 아빠카드", to: store)))
        XCTAssertEqual(rule.headline, "고정 지출을 적었어요")
        XCTAssertEqual(rule.lines.map(\.detail), ["매달 5일 · 아빠카드"])
        XCTAssertEqual(rule.notes, ["이번 달 5일 것도 적었어요"])

        // 일정은 금액이 없고, 달력에 칠해지는 색과 같다
        let event = try XCTUnwrap(receipt(add("내일 3시 치과", to: store)))
        XCTAssertEqual(event.headline, "일정을 적었어요")
        XCTAssertEqual(event.lines.map(\.amount), [nil])
        let saved = try XCTUnwrap(store.data.events.first)
        XCTAssertEqual(event.lines.map(\.icon), [.event(saved.color)])
    }

    /// 여러 줄을 적으면 세 줄까지만 그리고 나머지는 몇 건인지만 적는다
    func testReceiptStaysShort() throws {
        let store = makeStore(in: makeDirectory())
        let many = try XCTUnwrap(receipt(add("점심 9000\n커피 4500\n택시 8000\n간식 2000\n빵 3000", to: store)))
        XCTAssertEqual(many.headline, "5건을 적었어요")
        XCTAssertEqual(many.lines.map(\.title), ["점심", "커피", "택시"])
        XCTAssertEqual(many.more, 2)
        // 그리지 않은 줄의 안내는 무슨 말인지 알 수 없어서 뺀다
        let hidden = try XCTUnwrap(receipt(add("점심 9000\n커피 4500\n택시 8000\n매달 5일 월세 50만원", to: store)))
        XCTAssertEqual(hidden.more, 1)
        XCTAssertEqual(hidden.notes, [])
    }

    /// 적지 않았으면 적었다는 말 대신 까닭을 보여 준다
    func testReplySaysWhyNothingWasSaved() {
        let reply = QuickAddReply.refused("같은 이름의 고정 지출이 이미 있어요")
        XCTAssertEqual(reply.message, "같은 이름의 고정 지출이 이미 있어요")
        XCTAssertEqual(reply.receipt.headline, "아직 적지 않았어요")
        XCTAssertEqual(reply.receipt.lines, [])
        XCTAssertEqual(reply.receipt.notes, ["같은 이름의 고정 지출이 이미 있어요"])
    }

    /// 금액만 적으면 가계부에서처럼 카테고리 이름으로 보인다
    func testReceiptWithoutAName() throws {
        let store = makeStore(in: makeDirectory())
        let line = try XCTUnwrap(receipt(add("6000원 아빠카드", to: store))?.lines.first)
        XCTAssertEqual(line.title, "기타")
        XCTAssertEqual(line.detail, "오늘 · 아빠카드")
    }

    /// 숨기기로 한 사람에게는 내용을 소리 내어 말하지 않는다. 방금 이 화면에서 적은 것이라 영수증에는 그대로 나온다
    func testKeepsQuietWhenAmountsAreHidden() {
        let store = makeStore(in: makeDirectory())
        store.updateSettings { $0.hideAmountsInWidgets = true }
        XCTAssertEqual(said(add("점심 9000", to: store)), "적었어요")
        store.updateSettings { $0.hideAmountsInWidgets = false; $0.appLockEnabled = true }
        let answer = add("커피 4500", to: store)
        XCTAssertEqual(said(answer), "적었어요")
        XCTAssertEqual(receipt(answer)?.lines.map(\.amount), [4_500])
        // 적지 않은 카드 이름은 전에 쓴 내역에서 온 것이라 보여 주지 않는다
        XCTAssertEqual(receipt(add("간식 1500 아빠", to: store))?.lines.map(\.detail), ["오늘 · 식비 · 아빠카드"])
        XCTAssertEqual(receipt(add("커피 1000", to: store))?.lines.map(\.detail), ["오늘 · 카페"])
        XCTAssertEqual(store.data.transactions.count, 4)
        // 예산 안내는 한 달에 한 번뿐이라 이때도 들려준다 (금액은 없다)
        store.setDefaultBudget(21_000)
        XCTAssertEqual(said(add("간식 1000", to: store)), "적었어요. 이번 달 예산의 80%를 썼어요")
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

    // MARK: - 적다 만 글

    private func makeDefaults() throws -> UserDefaults {
        let name = "QuickAddTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return defaults
    }

    private let noon = TestDates.date(2026, 12, 10, 12)

    /// 되묻고 답을 못 받으면 적은 데까지 남고, 한 번 꺼내면 비워진다
    func testKeepsWhatWasWrittenUntilTheAnswerComes() throws {
        let store = makeStore(in: makeDirectory())
        let defaults = try makeDefaults()
        QuickAddLeftover.follow(add("커피", to: store), text: "커피", question: nil, now: noon, in: defaults)
        let leftovers = QuickAddLeftover.takeAll(now: noon.addingTimeInterval(600), from: defaults)
        XCTAssertEqual(leftovers, [QuickAddLeftover(text: "커피", date: noon)])
        XCTAssertEqual(QuickAddLeftover.notice(for: leftovers), "커피, 아직 안 적었어요")
        XCTAssertEqual(QuickAddLeftover.takeAll(now: noon, from: defaults), [])

        // 이어 적을 수 없어서 도로 넣으면 다음에 또 알린다
        QuickAddLeftover.putBack(leftovers, in: defaults)
        XCTAssertEqual(QuickAddLeftover.takeAll(now: noon, from: defaults), leftovers)
    }

    /// 되묻는 칸이 아직 떠 있으면 알림이 가려지므로 한 번 더 알린다
    func testTellsAgainWhenThePromptWasStillOpen() throws {
        let defaults = try makeDefaults()
        for name in ["커피", "점심"] {
            let asked = QuickAddAnswer.needsMore(QuickAddQuestion(ask: name + ", 얼마였나요?", text: name))
            QuickAddLeftover.follow(asked, text: name, question: nil, now: noon, in: defaults)
        }
        let first = QuickAddLeftover.takeToShow(asking: "점심", now: noon, from: defaults)
        XCTAssertEqual(first.map(\.text), ["커피", "점심"])
        XCTAssertEqual(QuickAddLeftover.takeToShow(asking: nil, now: noon, from: defaults), first)
        XCTAssertEqual(QuickAddLeftover.takeToShow(asking: nil, now: noon, from: defaults), [])

        // 가려지지 않아서 바로 이어 적었으면 끝이다. 두 번 도로 넣어도 하나다
        QuickAddLeftover.putBack(first, in: defaults)
        QuickAddLeftover.putBack(first, in: defaults)
        QuickAddLeftover.forget([first[1]], in: defaults)
        XCTAssertEqual(QuickAddLeftover.takeAll(now: noon, from: defaults).map(\.text), ["커피"])
    }

    func testForgetsOnlyWhatWasFinished() throws {
        let store = makeStore(in: makeDirectory())
        let defaults = try makeDefaults()
        let asked = add("커피", to: store)
        QuickAddLeftover.follow(asked, text: "커피", question: nil, now: noon, in: defaults)

        // 다른 것을 되물었다가 답을 받아도 "커피"는 남는다
        let lunch = add("점심", to: store)
        QuickAddLeftover.follow(lunch, text: "점심", question: nil, now: noon, in: defaults)
        guard case .needsMore(let question) = lunch else { return XCTFail("금액을 물어야 한다") }
        let both = QuickAddLeftover.takeAll(now: noon, from: defaults)
        XCTAssertEqual(both.map(\.text), ["커피", "점심"])
        XCTAssertEqual(QuickAddLeftover.notice(for: both), "커피 외 1건, 아직 안 적었어요")
        QuickAddLeftover.putBack(both, in: defaults)
        let answered = QuickEntrySaver(store: store).add(answer: "9000", to: question)
        QuickAddLeftover.follow(answered, text: "9000", question: question, now: noon, in: defaults)
        QuickAddLeftover.follow(add("붕어빵 3000", to: store), text: "붕어빵 3000", question: nil, now: noon, in: defaults)

        // 저장하지 못했으면 그대로 둔다
        QuickAddLeftover.follow(.refused("저장하지 못했어요"), text: "커피 4500", question: nil, now: noon, in: defaults)
        let kept = QuickAddLeftover.takeAll(now: noon, from: defaults)
        XCTAssertEqual(kept.map(\.text), ["커피"])

        // 처음부터 다시 적으면 지운다
        QuickAddLeftover.putBack(kept, in: defaults)
        QuickAddLeftover.follow(add("커피 4500", to: store), text: "커피 4500", question: nil, now: noon, in: defaults)
        XCTAssertEqual(QuickAddLeftover.takeAll(now: noon, from: defaults), [])
    }

    /// 금액을 가운데에 넣어 다시 적어도 같은 것으로 본다
    func testForgetsWhenWrittenAgainWithTheAmountInTheMiddle() throws {
        let store = makeStore(in: makeDirectory())
        let defaults = try makeDefaults()
        QuickAddLeftover.follow(add("점심 아빠", to: store), text: "점심 아빠", question: nil, now: noon, in: defaults)
        XCTAssertEqual(QuickAddLeftover.takeAll(now: noon, from: defaults).map(\.text), ["점심 아빠"])
        QuickAddLeftover.follow(add("점심 아빠", to: store), text: "점심 아빠", question: nil, now: noon, in: defaults)
        QuickAddLeftover.follow(add("점심 12000 아빠", to: store), text: "점심 12000 아빠", question: nil, now: noon, in: defaults)
        XCTAssertEqual(QuickAddLeftover.takeAll(now: noon, from: defaults), [])
    }

    /// "책"과 "책상"은 다른 것이다
    func testKeepsAnotherThingThatStartsWithTheSameLetter() throws {
        let store = makeStore(in: makeDirectory())
        let defaults = try makeDefaults()
        let asked = QuickAddAnswer.needsMore(QuickAddQuestion(ask: "책, 얼마였나요?", text: "책"))
        QuickAddLeftover.follow(asked, text: "책", question: nil, now: noon, in: defaults)
        QuickAddLeftover.follow(add("책상 50000", to: store), text: "책상 50000", question: nil, now: noon, in: defaults)
        let kept = QuickAddLeftover.takeAll(now: noon, from: defaults)
        XCTAssertEqual(kept.map(\.text), ["책"])
        QuickAddLeftover.putBack(kept, in: defaults)
        QuickAddLeftover.follow(add("책12000", to: store), text: "책12000", question: nil, now: noon, in: defaults)
        XCTAssertEqual(QuickAddLeftover.takeAll(now: noon, from: defaults), [])
    }

    func testDropsOldLeftoverAndEmptyText() throws {
        let defaults = try makeDefaults()
        let empty = QuickAddAnswer.needsMore(QuickAddQuestion(ask: "무엇을 적을까요?"))
        QuickAddLeftover.follow(empty, text: " ", question: nil, now: noon, in: defaults)
        XCTAssertEqual(QuickAddLeftover.takeAll(now: noon, from: defaults), [])
        let asked = QuickAddAnswer.needsMore(QuickAddQuestion(ask: "커피, 얼마였나요?", text: "커피"))
        QuickAddLeftover.follow(asked, text: "커피", question: nil, now: noon, in: defaults)
        XCTAssertEqual(QuickAddLeftover.takeAll(now: noon.addingTimeInterval(4 * 24 * 60 * 60), from: defaults), [])
    }

    /// 어제 적다 만 줄은 어제 적은 대로 읽고, 함께 적는 다른 줄은 그대로 읽는다
    func testResumedLineIsReadAsOnTheDayItWasWritten() throws {
        let store = makeStore(in: makeDirectory())
        let yesterday = TestDates.date(2026, 12, 9, 22)
        let drafts = ["내일 3시", "어제 택시", "병원"].map { QuickAddLeftover(text: $0, date: yesterday) }
        let resumed = QuickEntryFix.resuming(drafts, text: "빵 3000\n", fixes: [:], calendar: store.calendar)
        XCTAssertEqual(resumed.text, "빵 3000\n내일 3시\n어제 택시\n병원 ")
        XCTAssertNil(resumed.fixes[0])

        let context = QuickEntrySaver(store: store).context(defaultDay: store.today, memory: QuickEntryMemory(), prefersEvents: true)
        let lines = ["빵 3000", "내일 3시 치과", "어제 택시 18000", "병원"]
        let items = try lines.enumerated().map { index, line in
            try XCTUnwrap((resumed.fixes[index] ?? QuickEntryFix()).read(line, at: index, context: context))
        }
        XCTAssertEqual(items.map(\.day), [
            DayKey(year: 2026, month: 12, day: 10),
            DayKey(year: 2026, month: 12, day: 10),
            DayKey(year: 2026, month: 12, day: 8),
            DayKey(year: 2026, month: 12, day: 9),
        ])
        // 단축어가 금액을 물었던 것은 캘린더에서 열어도 지출이다
        XCTAssertEqual(items.map(\.form), [.transaction, .event, .transaction, .transaction])

        // 줄이 밀려도 따라가고, 다 지우고 새로 적으면 오늘 것이다
        let fix = try XCTUnwrap(resumed.fixes[3])
        XCTAssertEqual(QuickEntryFix.carried([0: fix], from: ["병원"], to: ["", "병원"]), [1: fix])
        XCTAssertEqual(QuickEntryFix.carried([0: fix], from: ["병원"], to: [""]), [0: QuickEntryFix()])
    }

    /// 이어 적으면서 새로 붙인 날짜는 지금 적는 것이다
    func testWordsAddedLaterAreReadAsToday() throws {
        let store = makeStore(in: makeDirectory())
        let context = QuickEntrySaver(store: store).context(defaultDay: store.today, memory: QuickEntryMemory(), prefersEvents: false)
        let yesterday = DayKey(year: 2026, month: 12, day: 9)
        func day(_ written: String, _ completed: String) throws -> DayKey {
            let resumed = QuickEntryFix.Resumed(line: written, writtenOn: yesterday, calendar: store.calendar)
            return try XCTUnwrap(QuickEntryFix(resumed: resumed).read(completed, at: 0, context: context)).day
        }
        XCTAssertEqual(try day("회식", "회식 내일 7시"), DayKey(year: 2026, month: 12, day: 11))
        XCTAssertEqual(try day("회식", "회식 7시"), store.today)
        XCTAssertEqual(try day("커피", "커피 4500"), yesterday)
        XCTAssertEqual(try day("커피", "커피 오늘 4500"), store.today)
        XCTAssertEqual(try day("이틀 전 택시", "이틀 전 택시 18000"), DayKey(year: 2026, month: 12, day: 7))
    }
}
