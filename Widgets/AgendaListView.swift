import SwiftUI
import WidgetKit

/// 오늘 일정과 다음 날 일정을 한 목록으로. 잠금 화면 직사각형 위젯과 홈 화면 위젯이 같이 쓴다.
///
///     (오늘) 16:00  팀 회의
///     ─────────────────
///      내일 | 10:00  세미나
///           | 14:00  캡스톤 회의
struct AgendaListView: View {
    let agenda: AgendaList
    let ink: AgendaInk
    let metrics: AgendaMetrics

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            section(agenda.today, isToday: true)
            if let next = agenda.next {
                Rectangle()
                    .fill(ink.divider)
                    .frame(height: 0.8)
                    .padding(.vertical, metrics.sectionGap)
                section(next, isToday: false)
            }
        }
        // 링크 안의 글은 가운데로 모이므로, 잘린 제목이 오른쪽으로 밀리지 않게 한다
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func section(_ section: AgendaList.Section, isToday: Bool) -> some View {
        HStack(alignment: .top, spacing: 0) {
            labels(section, isToday: isToday)
            // 두 줄부터는 세로줄로 한 날의 일정임을 묶는다
            Capsule()
                .fill(ink.rail)
                .frame(width: 1.6, height: max(CGFloat(section.rows.count) * metrics.rowHeight - 3, 1))
                .padding(.top, 1.5)
                .opacity(section.rows.count > 1 ? 1 : 0)
                .padding(.horizontal, metrics.railGap)
            VStack(alignment: .leading, spacing: 0) {
                if section.rows.isEmpty {
                    Text(agenda.next == nil ? "다가오는 일정이 없어요" : "일정이 없어요")
                        .font(.system(size: metrics.timeSize, weight: .medium))
                        .foregroundStyle(ink.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(height: metrics.rowHeight)
                }
                ForEach(section.rows) { row in
                    line(row)
                }
            }
            if section.hiddenCount > 0, !showsCountBelow(section) {
                hiddenMark(section)
                    .fixedSize()
                    .padding(.leading, 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(section))
    }

    /// 자리가 모자라 못 적은 일정 수 "+2" 를 날 이름 아래에 적을 자리가 있는지. 없으면 줄 끝에 적는다
    private func showsCountBelow(_ section: AgendaList.Section) -> Bool {
        section.rows.count > 1 || metrics.hasSpareLine
    }

    private func hiddenMark(_ section: AgendaList.Section) -> some View {
        Text(verbatim: "+" + String(section.hiddenCount))
            .font(.system(size: metrics.labelSize, weight: .medium))
            .foregroundStyle(ink.secondary)
            .lineLimit(1)
            .frame(height: metrics.rowHeight)
    }

    private func labels(_ section: AgendaList.Section, isToday: Bool) -> some View {
        VStack(spacing: 0) {
            Group {
                if isToday {
                    AgendaPill(text: section.label, size: metrics.labelSize, ink: ink)
                } else {
                    Text(verbatim: section.label)
                        .font(.system(size: metrics.labelSize, weight: .semibold))
                        .foregroundStyle(ink.primary)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(height: metrics.rowHeight)
            if section.hiddenCount > 0, showsCountBelow(section) {
                hiddenMark(section)
            }
        }
        .frame(width: metrics.labelWidth)
    }

    private func line(_ row: AgendaList.Row) -> some View {
        HStack(spacing: metrics.timeGap) {
            Text(verbatim: row.time)
                .font(.system(size: metrics.timeSize, weight: .regular))
                .monospacedDigit()
                .foregroundStyle(ink.time)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: metrics.timeWidth, alignment: .leading)
            Text(verbatim: row.title)
                .font(.system(size: metrics.titleSize, weight: .semibold))
                .foregroundStyle(ink.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .truncationMode(.tail)
        }
        .frame(height: metrics.rowHeight)
    }

    private func spoken(_ section: AgendaList.Section) -> String {
        guard !section.rows.isEmpty else { return section.label + " 일정이 없어요" }
        var parts = [section.label]
        parts += section.rows.map { $0.time + " " + $0.title }
        if section.hiddenCount > 0 { parts.append("일정 \(section.hiddenCount)개 더") }
        return parts.joined(separator: ", ")
    }
}

/// "오늘" 알약. 한 가지 색으로 칠해지는 화면에서는 글자 자리를 뚫어서 바탕이 비치게 한다.
private struct AgendaPill: View {
    let text: String
    let size: CGFloat
    let ink: AgendaInk

    var body: some View {
        if let label = ink.pillLabel {
            shape(Text(verbatim: text).foregroundStyle(label))
        } else {
            shape(Text(verbatim: text).blendMode(.destinationOut))
                .compositingGroup()
        }
    }

    private func shape(_ label: some View) -> some View {
        label
            .font(.system(size: size, weight: .bold))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, size * 0.5)
            .padding(.vertical, size * 0.16)
            .background(ink.primary, in: Capsule())
    }
}

/// 일정 목록의 색
struct AgendaInk {
    let primary: Color
    let secondary: Color
    let time: Color
    let divider: Color
    let rail: Color
    /// 알약 안 글자색. nil 이면 뚫는다
    let pillLabel: Color?

    /// 잠금 화면, 홈 화면의 투명·색조 모양
    static let single = AgendaInk(
        primary: .primary,
        secondary: .primary.opacity(0.7),
        time: .primary.opacity(0.85),
        divider: .primary.opacity(0.35),
        rail: .primary.opacity(0.6),
        pillLabel: nil
    )

    /// 어두운 남색 바탕 (홈 화면 오리 위젯)
    static let onSlate = AgendaInk(
        primary: .white,
        secondary: .white.opacity(0.65),
        time: .white.opacity(0.82),
        divider: .white.opacity(0.22),
        rail: .white.opacity(0.45),
        pillLabel: SlatePanel.ink
    )
}

/// 줄 높이와 글자 크기
struct AgendaMetrics {
    let titleSize: CGFloat
    let timeSize: CGFloat
    let labelSize: CGFloat
    let rowHeight: CGFloat
    let sectionGap: CGFloat
    let railGap: CGFloat
    let timeGap: CGFloat
    /// 줄을 다 채워도 한 줄 더 적을 높이가 남는지
    var hasSpareLine = false

    /// "오늘" 알약이 들어가는 폭
    var labelWidth: CGFloat { labelSize * 2.95 }
    /// "16:00"이 들어가는 폭
    var timeWidth: CGFloat { timeSize * 2.72 }

    /// 잠금 화면 직사각형. 가장 낮은 위젯(높이 68)에도 네 줄과 가운데 줄이 들어간다. 줄이 적으면 크게 쓴다.
    static func lock(rows: Int) -> AgendaMetrics {
        switch rows {
        case ...2:
            return AgendaMetrics(titleSize: 15, timeSize: 13.5, labelSize: 12, rowHeight: 22, sectionGap: 4, railGap: 3.5, timeGap: 6)
        case 3:
            return AgendaMetrics(titleSize: 14, timeSize: 12.5, labelSize: 11.5, rowHeight: 18.5, sectionGap: 3.5, railGap: 3.5, timeGap: 5)
        default:
            return AgendaMetrics(titleSize: 12.5, timeSize: 11.5, labelSize: 10.5, rowHeight: 15.4, sectionGap: 2.4, railGap: 3.5, timeGap: 6)
        }
    }

    /// 홈 화면 중간 크기
    static func home(rows: Int) -> AgendaMetrics {
        let isLoose = rows <= 4
        return AgendaMetrics(
            titleSize: isLoose ? 14 : 13,
            timeSize: isLoose ? 12.5 : 12,
            labelSize: 11.5,
            rowHeight: isLoose ? 23 : 19.5,
            sectionGap: isLoose ? 6 : 5,
            railGap: 4,
            timeGap: 7,
            hasSpareLine: true
        )
    }
}

/// 홈 화면 오리 위젯의 바탕: 사용자가 그린 위젯처럼 어두운 남회색
enum SlatePanel {
    static let ink = Color(red: 0.19, green: 0.26, blue: 0.32)

    static let fill = LinearGradient(
        colors: [Color(red: 0.28, green: 0.35, blue: 0.40), Color(red: 0.17, green: 0.23, blue: 0.29)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}
