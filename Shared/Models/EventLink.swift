import Foundation

/// 지출이 어느 일정에 쓴 돈인지 (여행, 모임 …). 연결을 풀거나 일정을 지워도 지출은 그대로 남는다.
struct EventLink: Hashable, Sendable {
    var eventID: UUID
    /// 반복 일정이면 그 회차가 시작한 날. 반복하지 않는 일정이면 nil
    var day: DayKey? = nil
}

extension EventLink: Codable {
    enum CodingKeys: String, CodingKey {
        case eventID, day
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        eventID = try c.decode(UUID.self, forKey: .eventID)
        day = c.value(.day, default: nil)
    }
}
