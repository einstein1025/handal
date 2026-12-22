import Foundation

/// 새 일정에 저절로 붙는 색. 일정마다 색이 달라지도록 가장 오래 안 쓴 색부터 돌아가며 고른다.
/// (모두 파란색으로 시작하면 달력이 한 가지 색으로만 보인다. 사용자 요청 2026-12-23)
enum EventColorRotation {
    /// 이어서 나와도 서로 확실히 달라 보이는 순서.
    /// 빨강은 공휴일과 헷갈리고 회색은 꺼진 것처럼 보여서 뺐다 (직접 고르는 것은 된다).
    static let order: [PaletteColor] = [
        .blue, .orange, .green, .purple, .pink, .teal, .yellow, .indigo, .mint, .brown, .cyan
    ]

    static func next(after events: [CalendarEvent]) -> PaletteColor {
        var lastUsed: [PaletteColor: Date] = [:]
        for event in events {
            lastUsed[event.color] = max(lastUsed[event.color] ?? .distantPast, event.createdAt)
        }
        // 한 번도 안 쓴 색이 먼저, 그다음은 마지막으로 쓴 지 오래된 색. 같으면 order 순서.
        return order.min { lhs, rhs in
            (lastUsed[lhs] ?? .distantPast) < (lastUsed[rhs] ?? .distantPast)
        } ?? .blue
    }
}
