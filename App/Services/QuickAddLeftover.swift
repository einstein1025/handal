import Foundation

/// 앱을 열지 않고 적다 만 글 ("커피"만 적고 얼마인지 답하지 못한 것).
///
/// 글자 칸을 오래 열어 두면 아이폰의 단축어가 답을 앱에 넘겨주지 않을 때가 있다
/// (2026-12-28 가상 아이폰 26.2 제어 센터에서 1분쯤 둔 뒤 답했을 때. 우리 앱이 묻기 전인 첫 칸에서도 그랬다).
/// 앱에서 막을 수 없으므로, 되물을 때 적어 두었다가 앱을 열면 이어서 적게 한다.
struct QuickAddLeftover: Equatable {
    let text: String
    let date: Date

    /// 앱을 열었을 때 알리는 말: "커피, 아직 안 적었어요"
    var notice: String {
        let line = QuickEntryParser.lines(of: text).first ?? text
        return EditorDefaults.shortened(line, limit: 12) + ", 아직 안 적었어요"
    }

    private static let key = "HandalQuickAddLeftover"
    /// 며칠 지난 것은 무엇이었는지 기억하기 어렵다
    private static let lifetime: TimeInterval = 3 * 24 * 60 * 60

    /// 단축어에 답할 때마다 부른다. 되물으면 적어 두고, 답을 받았으면 지운다.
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
        switch answer {
        case .needsMore(let next):
            let written = next.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !written.isEmpty else { return }
            defaults.set(["text": written, "date": now] as [String: Any], forKey: key)
        case .saved, .refused:
            // 이어서 답했거나 처음부터 다시 적었으면 끝난 것이다. 다른 것을 적었으면 남겨 둔다
            guard let kept = load(from: defaults), question != nil || text.contains(kept.text) else { return }
            defaults.removeObject(forKey: key)
        }
    }

    /// 꺼내면 비운다 (한 번만 알린다)
    static func take(now: Date = Date(), from defaults: UserDefaults = .standard) -> QuickAddLeftover? {
        guard let kept = load(from: defaults) else { return nil }
        defaults.removeObject(forKey: key)
        return now.timeIntervalSince(kept.date) < lifetime ? kept : nil
    }

    private static func load(from defaults: UserDefaults) -> QuickAddLeftover? {
        guard let saved = defaults.dictionary(forKey: key),
              let text = saved["text"] as? String,
              let date = saved["date"] as? Date else { return nil }
        return QuickAddLeftover(text: text, date: date)
    }
}
