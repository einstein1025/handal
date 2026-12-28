import SwiftUI

/// 차트 범례 한 칸: 색 표시(점 / 실선 / 점선) + 이름.
///
///     HStack(spacing: 12) {
///         LegendSwatch("12월", color: Theme.flowLine, marker: .line)
///         LegendSwatch("11월", color: Theme.flowLast, marker: .dashed)
///     }
struct LegendSwatch: View {
    enum Marker {
        /// 동그란 점 (도넛·막대 차트)
        case dot
        /// 실선 (꺾은선)
        case line
        /// 점선 (비교선, 기준선)
        case dashed
    }

    private let title: String
    private let color: Color
    private let marker: Marker

    init(_ title: String, color: Color, marker: Marker = .dot) {
        self.title = title
        self.color = color
        self.marker = marker
    }

    var body: some View {
        HStack(spacing: 5) {
            markerView
                .accessibilityHidden(true)
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
        }
        .fixedSize()
    }

    @ViewBuilder
    private var markerView: some View {
        switch marker {
        case .dot:
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
        case .line:
            Capsule()
                .fill(color)
                .frame(width: 14, height: 2.5)
        case .dashed:
            HStack(spacing: 2) {
                Capsule()
                    .fill(color)
                    .frame(width: 5, height: 2.5)
                Capsule()
                    .fill(color)
                    .frame(width: 5, height: 2.5)
            }
        }
    }
}
