import Foundation

/// 이름과 색이 같은 일정이 다음 날에도 있으면 아이폰 캘린더의 여러 날 일정처럼 한 띠로 잇는다 (사용자 요청 2026-12-25).
/// 달력 그림만 잇고, 날짜 창과 저장된 일정은 하나씩 그대로다.
enum CalSpanJoining {
    /// 같은 일정인지 비교하는 값. 이름이 비어 있으면 잇지 않는다.
    struct Key: Hashable {
        let title: String
        let color: PaletteColor

        init?(title: String, color: PaletteColor) {
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            self.title = trimmed
            self.color = color
        }

        init?(_ occurrence: EventOccurrence) {
            self.init(title: occurrence.title, color: occurrence.color)
        }
    }

    /// 한 주 안에서 일정 하나가 차지하는 칸 (0...6)
    struct Span: Equatable {
        var key: Key?
        var startColumn: Int
        var endColumn: Int
    }

    /// 이어지는 칸끼리 묶는다. 결과는 묶음마다 원래 배열의 번호(왼쪽 칸부터)이고, 묶음의 순서는 첫 일정의 순서와 같다.
    ///
    ///     // 월 "시험", 화 "시험", 화 "회의" → [[0, 1], [2]]
    static func groups(_ spans: [Span]) -> [[Int]] {
        var groups: [[Int]] = []
        // 왼쪽부터 보면서, 바로 앞 칸에서 끝난 같은 일정이 있으면 그 뒤에 잇는다
        let order = spans.indices.sorted {
            (spans[$0].startColumn, $0) < (spans[$1].startColumn, $1)
        }
        for index in order {
            let span = spans[index]
            if let key = span.key, let target = groups.firstIndex(where: { group in
                guard let last = group.last else { return false }
                return spans[last].key == key && spans[last].endColumn + 1 == span.startColumn
            }) {
                groups[target].append(index)
            } else {
                groups.append([index])
            }
        }
        return groups.sorted { ($0.first ?? 0) < ($1.first ?? 0) }
    }
}
