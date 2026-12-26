/// 달력 한 칸 안에서 하루짜리 일정 칩들의 자리를 정한다 (화면과 상관없는 순수 계산).
/// 아이폰 기본 캘린더처럼 긴 제목은 두 줄까지 쓴다. 자리가 모자라면 위쪽 일정부터 두 줄을 준다.
enum CalChipPacking {
    struct Slot: Equatable {
        /// 칩이 시작하는 줄 (위에서부터 0)
        var lane: Int
        /// 쓰는 줄 수 (1 또는 2)
        var lines: Int
    }

    /// 칩을 위에서부터 순서대로 놓는다. 순서는 바뀌지 않고, 두 줄 칩이 생긴 만큼 아래 칩이 내려간다.
    /// - Parameters:
    ///   - wantsTwoLines: 칩마다 제목이 한 줄에 다 안 들어가는지 (위 칩부터)
    ///   - blocked: 이미 다른 것(공휴일 이름, 여러 날 막대, "+N")이 차지한 줄
    ///   - capacity: 칸에 들어가는 줄 수
    /// - Returns: 칩마다 놓을 자리. 한 줄씩 놓아도 다 안 들어가면 nil.
    static func slots(wantsTwoLines: [Bool], blocked: Set<Int>, capacity: Int) -> [Slot]? {
        var lines = Array(repeating: 1, count: wantsTwoLines.count)
        guard var best = place(lines, blocked: blocked, capacity: capacity) else { return nil }
        for index in wantsTwoLines.indices where wantsTwoLines[index] {
            lines[index] = 2
            if let placed = place(lines, blocked: blocked, capacity: capacity) {
                best = placed
            } else {
                lines[index] = 1
            }
        }
        return best
    }

    /// 칩은 늘 비어 있는 가장 위 줄에서 시작한다. 바로 아래 줄이 막혀 있으면 두 줄로 놓지 않는다
    /// (막대를 건너뛰어 내려가면 위에 빈 줄이 남는다).
    private static func place(_ lines: [Int], blocked: Set<Int>, capacity: Int) -> [Slot]? {
        var result: [Slot] = []
        var lane = 0
        for count in lines {
            while blocked.contains(lane) {
                lane += 1
            }
            for used in lane..<(lane + count) where used >= capacity || blocked.contains(used) {
                return nil
            }
            result.append(Slot(lane: lane, lines: count))
            lane += count
        }
        return result
    }
}
