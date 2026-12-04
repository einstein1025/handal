import Foundation

/// 저장되는 일정.
/// - 하루 종일 일정: `start` = 첫날 0시, `end` = 마지막 날 0시 (마지막 날 포함).
/// - 시간 일정: `end` 는 끝나는 시각(미포함). 정확히 0시에 끝나면 그날은 포함하지 않는다.
struct CalendarEvent: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var title: String
    var start: Date
    var end: Date
    var isAllDay: Bool = false
    var color: PaletteColor = .blue
    var location: String = ""
    var note: String = ""
    var repeatRule: EventRepeat = .none
    /// 반복 마지막 날 (이 날 포함). nil 이면 계속 반복.
    var repeatEnd: Date? = nil
    /// 반복 일정 중 빠진 날 ("이 일정만 삭제")
    var excludedDays: Set<DayKey> = []
    var alert: EventAlert = .none
    var createdAt: Date = Date()

    var isRepeating: Bool { repeatRule != .none }

    var firstDay: DayKey { DayKey(date: start) }

    var lastDay: DayKey {
        if isAllDay {
            return DayKey(date: max(start, end))
        }
        return DayKey(date: max(start, end.addingTimeInterval(-1)))
    }

    var spansMultipleDays: Bool { firstDay != lastDay }

    /// 시작부터 끝까지 길이(초). 반복 회차를 만들 때 그대로 옮긴다.
    var duration: TimeInterval { max(0, end.timeIntervalSince(start)) }
}

extension CalendarEvent: Codable {
    enum CodingKeys: String, CodingKey {
        case id, title, start, end, isAllDay, color, location, note
        case repeatRule, repeatEnd, excludedDays, alert, createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        title = c.value(.title, default: "")
        let decodedStart: Date = c.value(.start, default: Date())
        start = decodedStart
        end = c.value(.end, default: decodedStart)
        isAllDay = c.value(.isAllDay, default: false)
        color = c.value(.color, default: PaletteColor.blue)
        location = c.value(.location, default: "")
        note = c.value(.note, default: "")
        repeatRule = c.value(.repeatRule, default: EventRepeat.none)
        repeatEnd = c.value(.repeatEnd, default: nil)
        excludedDays = c.value(.excludedDays, default: [])
        alert = c.value(.alert, default: EventAlert.none)
        createdAt = c.value(.createdAt, default: Date())
    }
}

/// 반복을 펼친 실제 일정 한 회차 (계산 결과, 저장하지 않음).
struct EventOccurrence: Identifiable, Hashable, Sendable {
    var eventID: UUID
    var title: String
    var start: Date
    var end: Date
    var isAllDay: Bool
    var color: PaletteColor
    var location: String
    var isRepeating: Bool

    var id: String { "\(eventID.uuidString)-\(Int(start.timeIntervalSince1970))" }

    var firstDay: DayKey { DayKey(date: start) }

    var lastDay: DayKey {
        if isAllDay {
            return DayKey(date: max(start, end))
        }
        return DayKey(date: max(start, end.addingTimeInterval(-1)))
    }

    var spansMultipleDays: Bool { firstDay != lastDay }

    func covers(_ day: DayKey) -> Bool {
        firstDay <= day && day <= lastDay
    }
}
