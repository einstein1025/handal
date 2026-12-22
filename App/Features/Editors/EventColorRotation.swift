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

    /// 예전 버전에서는 새 일정이 늘 파란색으로 시작했다. 그렇게 쌓인 파란 일정에 색을 골고루 나눠 준다.
    /// - 제목이 같은 일정은 같은 색으로 둔다. 먼저 만든 제목부터 색을 받는다.
    /// - 파란색이 아닌 일정은 직접 고른 색이라 건드리지 않는다.
    /// - Returns: 색이 바뀐 일정의 id
    static func spreadBlue(in events: inout [CalendarEvent]) -> Set<UUID> {
        var useCount: [PaletteColor: Int] = [:]
        for event in events where event.color != .blue {
            useCount[event.color, default: 0] += 1
        }
        let blueIndices = events.indices
            .filter { events[$0].color == .blue }
            .sorted { events[$0].createdAt < events[$1].createdAt }
        var colorByTitle: [String: PaletteColor] = [:]
        var changed: Set<UUID> = []
        for index in blueIndices {
            let title = events[index].title.trimmingCharacters(in: .whitespacesAndNewlines)
            let color: PaletteColor
            if let known = colorByTitle[title] {
                color = known
            } else {
                // 지금까지 가장 적게 쓴 색. 같으면 order 순서 (처음은 파랑).
                color = order.min { (useCount[$0] ?? 0) < (useCount[$1] ?? 0) } ?? .blue
                colorByTitle[title] = color
                useCount[color, default: 0] += 1
            }
            if color != .blue {
                events[index].color = color
                changed.insert(events[index].id)
            }
        }
        return changed
    }
}
