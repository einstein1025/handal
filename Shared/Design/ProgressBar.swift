import SwiftUI

// MARK: - ProgressBar

/// 가로 진행 막대 (캡슐). 예산 사용률, 카드 실적, 카테고리 비율에 쓴다.
///
/// - `progress`: 0 이상. 1 을 넘으면 꽉 찬 막대 (초과 색은 tint 로 정한다).
/// - VoiceOver: 값("65%")만 읽으므로 감싸는 쪽에서 `.accessibilityLabel("예산 사용률")`을 붙인다.
///
///     ProgressBar(progress: status.progress,
///                 tint: status.progress > 1 ? Theme.danger : Theme.accentStrong)
///         .accessibilityLabel("예산 사용률")
struct ProgressBar: View {
    private let progress: Double
    private let tint: Color
    private let height: CGFloat
    private let trackColor: Color

    init(
        progress: Double,
        tint: Color = Theme.accentStrong,
        height: CGFloat = 8,
        trackColor: Color = Theme.track
    ) {
        self.progress = progress
        self.tint = tint
        self.height = height
        self.trackColor = trackColor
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

    private var accessibilityText: String {
        WonFormat.percent(progress)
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
    private let trackColor: Color
    private let height: CGFloat
    private let grown: Double

    /// - Parameters:
    ///   - total: 전체 칸 수 (회차 수)
    ///   - completed: 채울 칸 수 (이번 달 회차까지 포함하려면 그 회차 번호)
    ///   - grown: 차오른 정도 0...1. 앞 칸부터 차례로 찬다 (`GrowingIn` 과 함께)
    init(
        total: Int,
        completed: Int,
        tint: Color = Theme.accentStrong,
        trackColor: Color = Theme.track,
        height: CGFloat = 6,
        grown: Double = 1
    ) {
        self.total = total
        self.completed = completed
        self.tint = tint
        self.trackColor = trackColor
        self.height = height
        self.grown = grown
    }

    private var safeTotal: Int { min(max(total, 1), 60) }
    private var safeCompleted: Int { min(max(completed, 0), safeTotal) }

    var body: some View {
        ZStack {
            RoundStepsShape(total: safeTotal, filled: Double(safeTotal))
                .fill(trackColor)
            RoundStepsShape(total: safeTotal, filled: Double(safeCompleted) * grown)
                .fill(tint)
        }
        .frame(height: height)
        .animation(Theme.smooth, value: completed)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        "\(safeTotal)회 중 \(safeCompleted)회"
    }
}

/// 앞에서부터 `filled` 칸만큼 채운 칸들. 1.5면 둘째 칸이 반만 찬다.
private struct RoundStepsShape: Shape {
    let total: Int
    var filled: Double

    var animatableData: Double {
        get { filled }
        set { filled = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let gap: CGFloat = total > 12 ? 2 : 3
        let width = (rect.width - gap * CGFloat(total - 1)) / CGFloat(max(total, 1))
        var path = Path()
        guard width > 0, rect.height > 0 else { return path }
        for index in 0..<total {
            let part = CGFloat(min(max(filled - Double(index), 0), 1))
            // 차오르는 움직임이 끝에서 살짝 넘칠 때 다음 칸에 점이 번쩍이지 않게 조금 남겨 둔다
            guard part > 0.1 else { break }
            // 막 차기 시작한 칸도 동그란 점으로는 보이게
            let size = CGSize(width: max(min(width, rect.height), width * part), height: rect.height)
            let origin = CGPoint(x: rect.minX + CGFloat(index) * (width + gap), y: rect.minY)
            let radius = min(size.width, size.height) / 2
            path.addRoundedRect(in: CGRect(origin: origin, size: size), cornerSize: CGSize(width: radius, height: radius))
        }
        return path
    }
}
