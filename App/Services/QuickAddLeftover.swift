import Foundation

/// 앱을 열지 않고 적다 만 글 ("커피"만 적고 얼마인지 답하지 못한 것).
///
/// 글자 칸을 오래 열어 두면 아이폰의 단축어가 답을 앱에 넘겨주지 않을 때가 있다
/// (2026-12-28 가상 아이폰 26.2 제어 센터에서 1분쯤 둔 뒤 답했을 때. 우리 앱이 묻기 전인 첫 칸에서도 그랬다).
/// 앱에서 막을 수 없으므로, 되물을 때 적어 두었다가 앱을 열면 이어서 적게 한다.
struct QuickAddLeftover: Equatable {
    let text: String
    let date: Date

    private static let key = "HandalQuickAddLeftovers"
    /// 며칠 지난 것은 무엇이었는지 기억하기 어렵다
    private static let lifetime: TimeInterval = 3 * 24 * 60 * 60

    init(text: String, date: Date) {
        self.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        self.date = date
    }

    /// 앱을 열었을 때 알리는 말: "커피, 아직 안 적었어요", "커피 외 1건, 아직 안 적었어요"
    static func notice(for leftovers: [QuickAddLeftover]) -> String {
        let name = leftovers.first.flatMap { QuickEntryParser.lines(of: $0.text).first } ?? ""
        let more = leftovers.count > 1 ? " 외 " + String(leftovers.count - 1) + "건" : ""
        return EditorDefaults.shortened(name, limit: 12) + more + ", 아직 안 적었어요"
    }

    /// 단축어에 답할 때마다 부른다. 되물으면 적어 두고, 저장했으면 지운다.
    /// - Parameters:
    ///   - text: 이번에 받은 글
    ///   - question: 되물은 것에 대한 답이면 그 물음
    static func follow(
        _ answer: QuickAddAnswer,
        text: String,
        question: QuickAddQuestion?,
        now: Date = Date(),
        in defaults: UserDefaults = .standard
    ) {
        var kept = load(from: defaults)
        switch answer {
        case .needsMore(let next):
            kept.removeAll { $0.isSame(as: text, question: question) }
            let leftover = QuickAddLeftover(text: next.text, date: now)
            if !leftover.text.isEmpty { kept.append(leftover) }
        case .saved:
            kept.removeAll { $0.isSame(as: text, question: question) }
        case .refused:
            // 저장하지 못했으니 그대로 둔다
            return
        }
        store(kept, in: defaults)
    }

    /// 꺼내면 비운다 (한 번만 알린다)
    static func takeAll(now: Date = Date(), from defaults: UserDefaults = .standard) -> [QuickAddLeftover] {
        let kept = load(from: defaults)
        guard !kept.isEmpty else { return [] }
        store([], in: defaults)
        return kept.filter { now.timeIntervalSince($0.date) < lifetime }
    }

    /// 앱을 열었을 때 알릴 것을 꺼낸다. 글자 칸이 아직 떠 있으면 알림이 그 뒤에 가려지므로, 한 번 더 알리게 남겨 둔다.
    /// - Parameter asking: 답을 기다리고 있는 글
    static func takeToShow(
        asking: String?,
        now: Date = Date(),
        from defaults: UserDefaults = .standard
    ) -> [QuickAddLeftover] {
        let leftovers = takeAll(now: now, from: defaults)
        if let asking, leftovers.contains(where: { $0.text == asking }) {
            putBack(leftovers, in: defaults)
        }
        return leftovers
    }

    /// 꺼냈지만 지금은 이어 적을 수 없을 때 도로 넣는다 (앱을 다시 열면 또 알린다)
    static func putBack(_ leftovers: [QuickAddLeftover], in defaults: UserDefaults = .standard) {
        store(leftovers + load(from: defaults).filter { !leftovers.contains($0) }, in: defaults)
    }

    /// 이어 적기 시작한 것은 다시 알리지 않는다
    static func forget(_ leftovers: [QuickAddLeftover], in defaults: UserDefaults = .standard) {
        store(load(from: defaults).filter { !leftovers.contains($0) }, in: defaults)
    }

    /// 이어서 답했거나 처음부터 다시 적은 것인지. "점심 아빠"를 "점심 12000 아빠카드"로 다시 적기도 하므로 낱말끼리 견준다.
    /// 한 글자는 "책"과 "책상"처럼 다른 말이 많아서 숫자가 붙은 것만 같다고 본다
    private func isSame(as written: String, question: QuickAddQuestion?) -> Bool {
        if let question { return QuickAddLeftover(text: question.text, date: date) == self }
        let words = written.split(whereSeparator: \.isWhitespace)
        return text.split(whereSeparator: \.isWhitespace).allSatisfy { word in
            words.contains { other -> Bool in
                guard other.hasPrefix(word) else { return false }
                return word.count > 1 || other.dropFirst().first?.isNumber ?? true
            }
        }
    }

    private static func load(from defaults: UserDefaults) -> [QuickAddLeftover] {
        (defaults.array(forKey: key) ?? []).compactMap { item in
            guard let saved = item as? [String: Any],
                  let text = saved["text"] as? String,
                  let date = saved["date"] as? Date else { return nil }
            return QuickAddLeftover(text: text, date: date)
        }
    }

    private static func store(_ leftovers: [QuickAddLeftover], in defaults: UserDefaults) {
        guard !leftovers.isEmpty else { return defaults.removeObject(forKey: key) }
        let saved: [[String: Any]] = leftovers.suffix(5).map { ["text": $0.text, "date": $0.date] as [String: Any] }
        defaults.set(saved, forKey: key)
    }
}
