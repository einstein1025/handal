import SwiftUI

/// 원형 게이지 (예산 사용률 등). 12시 방향에서 시계 방향으로 채워진다.
/// 1 을 넘으면 꽉 찬 원 (초과 색은 tint 로 정한다). 가운데에 뷰를 넣을 수 있다.
/// VoiceOver: 비율("65%")을 값으로 읽는다. 무엇의 비율인지는 감싸는 쪽에서
/// `.accessibilityLabel("예산 사용률")`로 알려 준다 (가운데에 같은 % 글자를 넣었다면 라벨로 덮어 중복을 피한다).
///
///     RingGauge(progress: 0.65, tint: Theme.accentStrong) {
///         Text("65%").font(.headline).monospacedDigit()
///     }
///     .frame(width: 88, height: 88)
struct RingGauge<Center: View>: View {
    private let progress: Double
    private let tint: Color
    private let lineWidth: CGFloat
    private let trackColor: Color
    private let center: Center

    init(
        progress: Double,
        tint: Color = Theme.accentStrong,
        lineWidth: CGFloat = 10,
        trackColor: Color = Theme.track,
        @ViewBuilder center: () -> Center
    ) {
        self.progress = progress
        self.tint = tint
        self.lineWidth = lineWidth
        self.trackColor = trackColor
        self.center = center()
    }

    var body: some View {
        ZStack {
            Circle()
                .inset(by: lineWidth / 2)
                .stroke(trackColor, lineWidth: lineWidth)
            Circle()
                .inset(by: lineWidth / 2)
                .trim(from: 0, to: clampedProgress)
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            center
                .padding(lineWidth + 4)
        }
        .animation(Theme.smooth, value: progress)
        .accessibilityElement(children: .combine)
        .accessibilityValue(WonFormat.percent(progress))
    }

    private var clampedProgress: CGFloat {
        guard progress.isFinite else { return 0 }
        return CGFloat(min(max(progress, 0), 1))
    }
}

extension RingGauge where Center == EmptyView {
    /// 가운데가 빈 링
    init(progress: Double, tint: Color = Theme.accentStrong, lineWidth: CGFloat = 10, trackColor: Color = Theme.track) {
        self.init(progress: progress, tint: tint, lineWidth: lineWidth, trackColor: trackColor) {
            EmptyView()
        }
    }
}
