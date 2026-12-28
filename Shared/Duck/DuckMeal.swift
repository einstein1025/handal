import Foundation

// 지출을 적으면 위젯의 오리가 영수증을 한 번 받아먹는다 (사용자 요청 2026-12-28).
// 앱이 "적기 전 지출"을 남겨 두고, 앱을 닫아 위젯이 보이게 되면 위젯이 그 값에서 시작해 장면을 넘긴다.
// 위젯은 스스로 움직이지 못한다. 정해 둔 시각마다 다음 장면으로 바뀌고, 아이폰이 그 사이를 2초 안에서 이어 그린다.

// MARK: - Steps

/// 위젯이 넘기는 장면. 사용자가 준 움직이는 그림을 그대로 따른다 (2026-12-28).
/// 하나쯤 건너뛰어도 이상하지 않게, 어느 장면이든 그것만으로 말이 되는 모습이다.
enum DuckMealStep: Int, CaseIterable, Sendable {
    /// 적기 전 모습 그대로
    case waiting
    /// 기록 버튼에서 나온 영수증이 둥글게 날아와 부리에 닿자마자 쏙 빨려 들어간다.
    /// 그동안 고리가 늘고, 단계를 넘었으면 다른 오리로 바뀐다. 안에서의 차례는 `DuckMealBeat`
    case eating
    /// 다 먹고 살짝 폴짝한다
    case cheering
    /// 지금 모습
    case done

    /// 먹기 시작한 뒤 몇 초에 넘어가는지. 위젯은 장면이 1초보다 촘촘하면 건너뛰기도 해서 그만큼 띄운다.
    /// 다 먹는 때(1.35초) 바로 뒤에 폴짝한다. 앞 장면이 늦게 떠서 덜 먹었으면 남은 만큼을 얼른 삼킨다.
    var delay: TimeInterval {
        switch self {
        case .waiting, .eating: return 0
        case .cheering: return 1.4
        case .done: return 2.45
        }
    }

    /// 고리와 오리가 아직 적기 전인지
    var isBeforeEating: Bool { rawValue < DuckMealStep.eating.rawValue }
}

/// 먹는 장면 안에서의 차례 (장면이 시작되고 몇 초). 장면을 나누면 그 사이에 1초씩 멈추므로,
/// 날아오는 것과 먹는 것은 한 장면에 담고 늦게 시작할 것만 기다리게 한다. 준 그림에서 잰 시각이다.
enum DuckMealBeat {
    /// 버튼에서 동그라미가 퍼지고 나서 영수증이 나온다
    static let pop: TimeInterval = 0.1
    /// 영수증이 부리에 닿아 빨려 들어가기 시작한다
    static let bite: TimeInterval = 0.75
}

// MARK: - Meal

/// 오리가 아직 못 먹은 영수증
struct DuckMeal: Codable, Equatable, Sendable {
    var id = UUID()
    var month: MonthKey
    /// 적기 전의 그달 지출
    var before: Won
    /// 적은 때
    var recorded: Date
    /// 위젯이 보이기 시작한 때. 앱이 앞에 있는 동안은 nil
    var served: Date? = nil
    /// 잠금 화면 위젯에만 내보냈는지. 앱 화면이 가려지기만 했을 때는 홈 화면이 아직 보이지 않는다
    var isForLockOnly: Bool? = nil
    /// 앱을 열지 않고 적어서("바로 적기") 답장 카드가 위젯을 덮고 있는지
    var isBehindCard: Bool? = nil

    /// 위젯이 늦게 새로 고쳐져도 이 시간 안이면 보여 준다
    static let patience: TimeInterval = 120
    /// 홈 화면 위젯이 새 그림을 띄우고 나서 영수증이 나오기까지
    static let lead: TimeInterval = 1.6
    /// 잠금 화면은 켜지면서 위젯이 두세 번 잇달아 새로 그려진다. 짧으면 그 사이에 먹는 모습이 지나가 버린다
    static let lockLead: TimeInterval = 2.6
    /// 답장 카드가 떠서, 읽고 닫을 때까지. 카드를 닫을 때는 아이폰이 앱에도 위젯에도 알려 주지 않는다
    static let cardLead: TimeInterval = 4.5
    /// 적고 나서 앱을 닫을 때까지 기다리는 시간. 넘으면 위젯은 지금 모습으로 바뀌고, 그 영수증은 먹지 않는다
    static let longestWait: TimeInterval = 600

    /// 이 위젯이 새로 그려지고 나서 영수증이 나오기까지
    func lead(for widget: String) -> TimeInterval {
        if isBehindCard == true { return DuckMeal.cardLead }
        return widget == DuckMealStore.lock ? DuckMeal.lockLead : DuckMeal.lead
    }

    /// 지출이 바뀐 뒤 남길 영수증. 여러 번 이어 적으면 맨 처음 모습에서 시작하고,
    /// 지우거나 되돌려서 그만큼 줄면 영수증도 없앤다.
    static func following(_ meal: DuckMeal?, month: MonthKey, before: Won, after: Won, at now: Date = Date()) -> DuckMeal? {
        if var meal, meal.month == month, meal.served == nil {
            guard after > meal.before else { return nil }
            if after > before { meal.recorded = now }
            return meal
        }
        // 잠금 화면 오리만 먹은 영수증은 홈 화면 오리가 아직 기다린다
        if let meal, meal.month == month, meal.isForLockOnly == true, after <= before {
            return after > meal.before ? meal : nil
        }
        return after > before ? DuckMeal(month: month, before: before, recorded: now) : nil
    }

    /// 위젯이 넘길 장면과 시각. 다 먹었거나 너무 늦었으면 비어 있다.
    /// - Parameter start: 이 위젯이 영수증을 내보내기로 한 때 (`DuckMealStore.start`)
    func plan(at now: Date, start: Date?) -> [(date: Date, step: DuckMealStep)] {
        guard served != nil else {
            let limit = recorded.addingTimeInterval(DuckMeal.longestWait)
            return now < limit ? [(now, .waiting), (limit, .done)] : []
        }
        guard let start, now < start.addingTimeInterval(DuckMealStep.done.delay) else { return [] }
        let steps: [DuckMealStep] = [.eating, .cheering, .done]
        let current = steps.last { start.addingTimeInterval($0.delay) <= now } ?? .waiting
        let later = steps.filter { start.addingTimeInterval($0.delay) > now }
        return [(now, current)] + later.map { (start.addingTimeInterval($0.delay), $0) }
    }
}

// MARK: - Store

/// 영수증을 앱과 위젯이 함께 쓰는 폴더에 적어 둔다.
struct DuckMealStore {
    /// 오리 위젯이 놓이는 곳
    static let home = "home"
    static let lock = "lock"
    static let widgetNames = [home, lock]
    /// 오리 위젯의 종류 이름 (앱이 새로 고칠 때도 쓴다)
    static let widgetKind = "HandalDuckWidget"

    let directory: URL

    init(directory: URL = DataFileStore.shared.directoryURL) {
        self.directory = directory
    }

    private var mealURL: URL { directory.appendingPathComponent("duck-meal.json") }

    func load() -> DuckMeal? {
        guard let data = try? Data(contentsOf: mealURL) else { return nil }
        return try? JSONDecoder().decode(DuckMeal.self, from: data)
    }

    /// 이 위젯이 볼 영수증. 잠금 화면에만 내보낸 것은 홈 화면에서는 아직 기다리는 중이다
    func load(for widget: String) -> DuckMeal? {
        guard var meal = load() else { return nil }
        if widget == DuckMealStore.home, meal.isForLockOnly == true { meal.served = nil }
        return meal
    }

    func save(_ meal: DuckMeal?) {
        guard let meal, let data = try? JSONEncoder().encode(meal) else {
            try? FileManager.default.removeItem(at: mealURL)
            return
        }
        try? data.write(to: mealURL, options: .atomic)
    }

    /// 위젯이 보이기 시작했다. 위젯이 받아 갈 영수증이 있으면 true.
    /// 잇달아 불려도, 아무도 받아 가지 않았으면 그때부터 다시 기다린다.
    /// - Parameters:
    ///   - onlyLock: 앱 화면이 가려지기만 했다. 잠금 화면 위젯에만 내보내고, 앱이 뒤로 가면 홈 화면에도 내보낸다.
    ///   - behindCard: 답장 카드가 위젯을 덮고 있다. 카드를 닫을 만큼 더 기다렸다가 먹는다.
    @discardableResult
    func serve(onlyLock: Bool = false, behindCard: Bool = false, at now: Date = Date()) -> Bool {
        guard var meal = load() else { return false }
        if let served = meal.served {
            let wasOnlyLock = meal.isForLockOnly == true
            if onlyLock == wasOnlyLock {
                guard now.timeIntervalSince(served) < DuckMeal.patience, !hasStarted(meal) else { return false }
            } else if onlyLock {
                return false
            }
        }
        // 위젯이 벌써 지금 모습으로 바뀌었으면 옛 모습으로 되돌리지 않는다
        guard now < meal.recorded.addingTimeInterval(DuckMeal.longestWait) else {
            save(nil)
            return false
        }
        meal.served = now
        meal.isForLockOnly = onlyLock ? true : nil
        meal.isBehindCard = behindCard ? true : nil
        save(meal)
        return true
    }

    /// 위젯이 다시 가려졌다. 아직 받아 가지 않은 영수증은 다음에 내보낸다
    func takeBack(at now: Date = Date()) {
        guard var meal = load(), let served = meal.served,
              now.timeIntervalSince(served) < DuckMeal.patience, !hasStarted(meal) else { return }
        meal.served = nil
        meal.isForLockOnly = nil
        meal.isBehindCard = nil
        save(meal)
    }

    // MARK: Starts

    private struct Start: Codable {
        let meal: UUID
        let date: Date
    }

    /// 이름마다 시작한 때를 적는 파일
    private func startURL(_ widget: String) -> URL {
        directory.appendingPathComponent("duck-meal-\(widget).json")
    }

    private func savedStart(of meal: DuckMeal, for widget: String) -> Date? {
        guard let data = try? Data(contentsOf: startURL(widget)),
              let saved = try? JSONDecoder().decode(Start.self, from: data),
              saved.meal == meal.id else { return nil }
        return saved.date
    }

    /// 오리 위젯이 이 영수증을 받아 갔는지 (잠금 화면이든 홈 화면이든)
    func hasStarted(_ meal: DuckMeal) -> Bool {
        DuckMealStore.widgetNames.contains { savedStart(of: meal, for: $0) != nil }
    }

    /// 이 위젯이 영수증을 내보낼 때. 처음 물었을 때 정해서 적어 두어, 아이폰이 두 번 물어도 처음부터 다시 하지 않는다.
    func start(of meal: DuckMeal, for widget: String, at now: Date) -> Date? {
        guard let served = meal.served else { return nil }
        if let saved = savedStart(of: meal, for: widget) { return saved }
        guard now.timeIntervalSince(served) < DuckMeal.patience else { return nil }
        let start = max(now, served).addingTimeInterval(meal.lead(for: widget))
        if let data = try? JSONEncoder().encode(Start(meal: meal.id, date: start)) {
            try? data.write(to: startURL(widget), options: .atomic)
        }
        return start
    }
}
