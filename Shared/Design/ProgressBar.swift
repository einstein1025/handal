import SwiftUI

// MARK: - ProgressBar

/// 가로 진행 막대 (캡슐). 예산 사용률, 카드 실적, 카테고리 비율에 쓴다.
///
/// - `progress`: 0 이상. 1 을 넘으면 꽉 찬 막대 (초과 색은 tint 로 정한다).
/// - `marker`: 0...1 위치에 세로 눈금 (예: 오늘까지 예상 진도 = 경과 일수 / 그 달 일수).
///   눈금은 막대 위아래로 4pt 씩 튀어나오므로 주변에 약간의 여백을 둔다.
/// - `surface`: 막대가 놓인 바탕색. 눈금 양옆을 이 색으로 살짝 끊어서 눈금이 막대와 섞이지 않는다
///   (회색 타일 위에 놓으면 `Theme.elevated`).
/// - VoiceOver: 값("65%, 예상 40%")만 읽으므로 감싸는 쪽에서 `.accessibilityLabel("예산 사용률")`을 붙인다.
///
///     ProgressBar(progress: status.progress,
///                 tint: status.progress > 1 ? Theme.danger : Theme.accent,
///                 marker: status.expectedPace)
///         .accessibilityLabel("예산 사용률")
struct ProgressBar: View {
    private let progress: Double
    private let tint: Color
    private let marker: Double?
    private let height: CGFloat
    private let trackColor: Color
    private let surface: Color

    init(
        progress: Double,
        tint: Color = Theme.accent,
        marker: Double? = nil,
        height: CGFloat = 8,
        trackColor: Color = Theme.track,
        surface: Color = Theme.card
    ) {
        self.progress = progress
        self.tint = tint
        self.marker = marker
        self.height = height
        self.trackColor = trackColor
        self.surface = surface
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(trackColor)
                Capsule()
                    .fill(tint)
                    .frame(width: fillWidth(total: width))
            }
            .overlay(alignment: .leading) {
                if let x = markerPosition(total: width) {
                    Capsule()
                        .fill(Theme.textPrimary.opacity(0.6))
                        .frame(width: 2, height: height + 8)
                        .background {
                            Capsule()
                                .fill(surface)
                                .frame(width: 4, height: height + 10)
                        }
                        .offset(x: x - 1)
                }
            }
        }
        .frame(height: height)
        .animation(Theme.smooth, value: progress)
        .accessibilityElement(children: .ignore)
        .accessibilityValue(accessibilityText)
    }

    private func fillWidth(total: CGFloat) -> CGFloat {
        guard progress.isFinite, progress > 0, total > 0 else { return 0 }
        let clamped = CGFloat(min(progress, 1))
        // 아주 작은 값도 점으로 보이게 최소 높이만큼
        return min(total, max(height, total * clamped))
    }

    private func markerPosition(total: CGFloat) -> CGFloat? {
        guard let marker, marker.isFinite, total > 0 else { return nil }
        let clamped = CGFloat(min(max(marker, 0), 1))
        return total * clamped
    }

    private var accessibilityText: String {
        var text = WonFormat.percent(progress)
        if let marker, marker.isFinite {
            text += ", 예상 " + WonFormat.percent(marker)
        }
        return text
    }
}

// MARK: - RoundStepsBar

/// 칸으로 나뉜 진행 막대 (할부 회차: 3회 중 1회 냈어요 → ■□□).
/// 칸이 많아도(최대 36) 막대 폭 안에 나눠 들어간다.
///
///     RoundStepsBar(total: 3, completed: 1)
struct RoundStepsBar: View {
    private let total: Int
    private let completed: Int
    private let tint: Color
    private let height: CGFloat

    /// - Parameters:
    ///   - total: 전체 칸 수 (회차 수)
    ///   - completed: 채울 칸 수 (이번 달 회차까지 포함하려면 그 회차 번호)
    init(total: Int, completed: Int, tint: Color = Theme.accent, height: CGFloat = 6) {
        self.total = total
        self.completed = completed
        self.tint = tint
        self.height = height
    }

    private var safeTotal: Int { min(max(total, 1), 60) }

    var body: some View {
        HStack(spacing: safeTotal > 12 ? 2 : 3) {
            ForEach(0..<safeTotal, id: \.self) { index in
                Capsule()
                    .fill(index < completed ? tint : Theme.track)
            }
        }
        .frame(height: height)
        .animation(Theme.smooth, value: completed)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        "\(safeTotal)회 중 \(min(max(completed, 0), safeTotal))회"
    }
}
