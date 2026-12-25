import Foundation

/// 자주 쓰는 내역 템플릿 (편집 화면의 추천 칩: 내용·카테고리·결제수단을 한 번에 채운다).
/// 같은 가게라도 갈 때마다 금액이 다르므로 금액은 담지 않는다.
struct TransactionTemplate: Identifiable, Hashable, Sendable {
    var kind: TransactionKind
    var title: String
    var categoryID: UUID?
    var paymentMethodID: UUID?
    /// 같은 이름으로 기록한 횟수
    var useCount: Int
    /// 마지막으로 기록한 날짜
    var lastUsed: Date

    var id: String {
        kind.rawValue + "|" + title
    }
}

/// 최근 내역에서 추천 템플릿을 만든다.
enum SuggestionEngine {
    /// 살펴볼 최근 내역 수
    static let lookback = 500

    /// kind 의 추천 템플릿. 이름(내용)이 같으면 금액이 달라도 하나로 묶고,
    /// 자주 + 최근에 쓴 것부터. query 가 있으면 내용이 맞는 것만 (앞부분이 같으면 먼저).
    /// 카테고리와 결제수단은 그 이름으로 가장 최근에 쓴 것을 따른다.
    /// 반복 내역에서 자동 기록된 것과 할부는 제외한다.
    static func suggestions(
        kind: TransactionKind,
        matching query: String = "",
        transactions: [TransactionRecord],
        limit: Int = 8,
        now: Date = Date()
    ) -> [TransactionTemplate] {
        guard limit > 0 else { return [] }
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)

        let recent = transactions
            .filter { $0.kind == kind && $0.recurringRuleID == nil && !$0.isInstallment && $0.amount > 0 }
            .sorted { $0.date > $1.date }
            .prefix(lookback)

        var templates: [String: TransactionTemplate] = [:]
        for tx in recent {
            let title = tx.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }
            let template = TransactionTemplate(
                kind: kind,
                title: title,
                categoryID: tx.categoryID,
                paymentMethodID: kind == .expense ? tx.paymentMethodID : nil,
                useCount: 1,
                lastUsed: tx.date
            )
            if var existing = templates[template.id] {
                // 최근 것부터 보므로 이미 있는 값이 더 새것이다. 비어 있을 때만 채운다
                existing.useCount += 1
                existing.categoryID = existing.categoryID ?? template.categoryID
                existing.paymentMethodID = existing.paymentMethodID ?? template.paymentMethodID
                templates[template.id] = existing
            } else {
                templates[template.id] = template
            }
        }

        var list = Array(templates.values)
        if !trimmedQuery.isEmpty {
            list = list.filter { SearchEngine.matches($0.title, query: trimmedQuery) }
        }

        var scores: [String: Double] = [:]
        for template in list {
            scores[template.id] = score(of: template, query: trimmedQuery, now: now)
        }
        list.sort { lhs, rhs in
            let lhsScore = scores[lhs.id] ?? 0
            let rhsScore = scores[rhs.id] ?? 0
            if lhsScore != rhsScore { return lhsScore > rhsScore }
            if lhs.lastUsed != rhs.lastUsed { return lhs.lastUsed > rhs.lastUsed }
            return lhs.id < rhs.id
        }
        return Array(list.prefix(limit))
    }

    /// 점수 = 사용 횟수 + 최근 가산점(30일 안이면 최대 3점) + 검색어로 시작하면 5점
    private static func score(of template: TransactionTemplate, query: String, now: Date) -> Double {
        let daysAgo = max(0, now.timeIntervalSince(template.lastUsed) / 86_400)
        let recencyBonus = max(0, 30 - daysAgo) / 10
        var score = Double(template.useCount) + recencyBonus
        if !query.isEmpty && template.title.lowercased().hasPrefix(query.lowercased()) {
            score += 5
        }
        return score
    }
}
