import SwiftUI

/// 칩을 가로로 늘어놓다가 자리가 모자라면 다음 줄로 넘기는 레이아웃 (온보딩 예산 칩, 검색 추천어).
/// 각 칸은 원래 크기(ideal size)로 놓이고, 한 줄 안에서는 세로 가운데 정렬된다.
///
///     let layout = ShellFlowLayout(spacing: 8, lineSpacing: 8)
///     return layout {
///         ForEach(items) { item in ChipButton(item.title) { ... } }
///     }
struct ShellFlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let lines = arrange(subviews: subviews, maxWidth: maxWidth)
        let contentWidth = lines.map { $0.width }.max() ?? 0
        let linesHeight = lines.reduce(CGFloat(0)) { $0 + $1.height }
        let gaps = lineSpacing * CGFloat(max(lines.count - 1, 0))
        let width = maxWidth.isFinite ? max(maxWidth, 0) : contentWidth
        return CGSize(width: width, height: linesHeight + gaps)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let lines = arrange(subviews: subviews, maxWidth: bounds.width)
        var y = bounds.minY
        for line in lines {
            var x = bounds.minX
            for index in line.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                let placedWidth = min(size.width, bounds.width)
                subviews[index].place(
                    at: CGPoint(x: x, y: y + (line.height - size.height) / 2),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: placedWidth, height: size.height)
                )
                x += placedWidth + spacing
            }
            y += line.height + lineSpacing
        }
    }

    // MARK: - Lines

    private struct ShellFlowLine {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(subviews: Subviews, maxWidth: CGFloat) -> [ShellFlowLine] {
        var lines: [ShellFlowLine] = []
        var current = ShellFlowLine()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let itemWidth = min(size.width, max(maxWidth, 0))
            if current.indices.isEmpty {
                current.indices = [index]
                current.width = itemWidth
                current.height = size.height
            } else if current.width + spacing + itemWidth <= maxWidth {
                current.indices.append(index)
                current.width += spacing + itemWidth
                current.height = max(current.height, size.height)
            } else {
                lines.append(current)
                current = ShellFlowLine(indices: [index], width: itemWidth, height: size.height)
            }
        }
        if !current.indices.isEmpty {
            lines.append(current)
        }
        return lines
    }
}
