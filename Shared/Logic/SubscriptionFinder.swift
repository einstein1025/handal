import Foundation

/// 매달 나가는 돈 가운데 "구독"을 가려낸다 (구독 달력, 빠른 입력).
/// 카테고리 이름에 "구독"이 있거나, 내용에 알려진 구독 서비스 이름이 있으면 구독으로 본다.
enum SubscriptionFinder {
    /// 이 말이 들어 있으면 구독 (소문자, 띄어쓰기 없이)
    static let names: [String] = [
        "구독", "멤버십", "멤버쉽", "프리미엄", "월정액",
        "넷플릭스", "넷플", "netflix", "유튜브", "유투브", "youtube", "스포티파이", "spotify", "디즈니", "disney",
        "티빙", "tving", "웨이브", "wavve", "왓챠", "watcha", "쿠팡플레이", "라프텔", "로켓와우", "네이버플러스",
        "챗gpt", "챗지피티", "chatgpt", "openai", "클로드", "claude", "제미나이", "gemini", "퍼플렉시티", "코파일럿",
        "멜론", "melon", "지니뮤직", "애플뮤직", "applemusic", "애플원", "애플tv", "벅스뮤직", "플로뮤직",
        "아이클라우드", "icloud", "구글원", "googleone", "드롭박스", "노션", "notion", "어도비", "adobe", "캔바", "canva",
        "피그마", "figma", "듀오링고", "밀리의서재", "리디셀렉트", "윌라", "크런치롤", "플레이스테이션플러스", "닌텐도온라인",
    ]

    static func isSubscription(title: String, categoryName: String?) -> Bool {
        if let categoryName, categoryName.contains("구독") { return true }
        return hasSubscriptionName(title)
    }

    static func hasSubscriptionName(_ title: String) -> Bool {
        let text = title.precomposedStringWithCanonicalMapping.lowercased().filter { !$0.isWhitespace }
        return names.contains { text.contains($0) }
    }
}
