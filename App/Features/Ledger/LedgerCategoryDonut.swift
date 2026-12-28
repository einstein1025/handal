import SwiftUI

/// 카테고리별 지출의 한 칸. 원형 그래프의 조각이면서 옆 목록의 한 줄이다.
struct LedgerCategorySlice: Identifiable, Hashable {
    let id: String
    /// nil = 카테고리 없음 ("그 외"도 nil 이니 `isRest` 를 먼저 본다)
    let categoryID: UUID?
    let name: String
    let symbol: String
    let palette: PaletteColor
    let amount: Won
    let share: Double
    /// 지난달 같은 기간에 쓴 돈
    let previousAmount: Won
    /// 지난달 한 달 동안 쓴 돈 (그 달 내역을 열어 볼 만한지 정한다)
    let previousMonthAmount: Won
    /// 나머지를 묶은 "그 외"인지
    let isRest: Bool

    /// 이번 - 지난 (양수 = 더 씀)
    var difference: Won { amount - previousAmount }

    /// "61.2" (소수점 한 자리, 100%면 "100"). 뒤에 % 를 붙여 쓴다
    static func percentNumber(_ share: Double) -> String {
        guard share.isFinite, share > 0 else { return "0" }
        let tenths = Int((min(share, 1) * 1000).rounded())
        if tenths == 0 { return "<0.1" }
        if tenths == 1000 { return "100" }
        return String(tenths / 10) + "." + String(tenths % 10)
    }

    var percentText: String { LedgerCategorySlice.percentNumber(share) + "%" }
}

/// 카테고리 원형 그래프. 조각은 옅은 카테고리 색이고 아이콘은 넣지 않는다 (사용자가 준 시안 v4.3, 2026-12-29).
/// 고른 조각만 살짝 밖으로 나오고 나머지는 옅어진다. 가운데의 "식비 ›"를 누르면 그 카테고리 내역으로 간다.
struct LedgerCategoryDonut: View {
    let slices: [LedgerCategorySlice]
    let selected: LedgerCategorySlice
    let diameter: CGFloat
    /// 고르지 않은 조각을 눌렀을 때
    let onSelect: (LedgerCategorySlice) -> Void
    /// 가운데를 눌렀을 때
    let onOpen: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 고른 조각이 밖으로 나올 자리
    private let inset: CGFloat = 4
    private var thickness: CGFloat { diameter * 0.185 }
    private var innerRadius: CGFloat { diameter / 2 - inset - thickness }

    var body: some View {
        ZStack {
            ring
            center
        }
        .frame(width: diameter, height: diameter)
    }

    // MARK: Ring

    private var ring: some View {
        let arcs = LedgerDonutLayout.arcs(for: slices.map(\.share))
        return GrowingIn { grown in
            ZStack {
                ForEach(Array(slices.enumerated()), id: \.element.id) { index, slice in
                    segment(slice, arc: arcs[index], grown: grown)
                }
            }
        }
        .padding(inset)
        .frame(width: diameter, height: diameter)
        .contentShape(Circle())
        .gesture(
            SpatialTapGesture().onEnded { value in
                select(at: value.location, arcs: arcs)
            }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("카테고리별 지출 비율")
        .accessibilityValue(slices.map { $0.name + " " + $0.percentText }.joined(separator: ", "))
    }

    private func segment(_ slice: LedgerCategorySlice, arc: LedgerDonutLayout.Arc, grown: Double) -> some View {
        let isSelected = slice.id == selected.id
        let isSingle = slices.count == 1
        // 하나뿐이면 고리라서 옆으로 나올 데가 없다
        let lift: CGFloat = isSelected && !isSingle && !reduceMotion ? 1 : 0
        let angle: Double = arc.middle * 2 * Double.pi
        return LedgerDonutSliceShape(
            start: arc.start * grown,
            end: arc.end * grown,
            thickness: thickness,
            gap: isSingle ? 0 : diameter * 0.022,
            cornerRadius: diameter * 0.036
        )
        .fill(slice.palette.slice, style: FillStyle(eoFill: true))
        .scaleEffect(1 + 0.03 * lift)
        .offset(x: CGFloat(sin(angle)) * 3 * lift, y: -CGFloat(cos(angle)) * 3 * lift)
        .opacity(isSelected ? 1 : 0.78)
        .animation(Motion.bounce, value: isSelected)
    }

    // MARK: Center

    private var center: some View {
        Button(action: onOpen) {
            VStack(spacing: 1) {
                HStack(spacing: 2) {
                    Text(verbatim: selected.name)
                        .font(.system(size: diameter * 0.087, weight: .medium))
                        .contentTransition(.opacity)
                    Image(systemName: "chevron.right")
                        .font(.system(size: diameter * 0.054, weight: .bold))
                        .foregroundStyle(Theme.textTertiary)
                }
                .foregroundStyle(Theme.textSecondary)
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(verbatim: LedgerCategorySlice.percentNumber(selected.share))
                        .font(.system(size: diameter * 0.155, weight: .bold))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: selected.share * 100))
                    Text(verbatim: "%")
                        .font(.system(size: diameter * 0.1, weight: .semibold))
                }
                .foregroundStyle(Theme.textPrimary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            // 네모난 눌림 자리가 고리를 덮지 않는 크기
            .frame(width: innerRadius * 1.68, height: innerRadius * 1.08)
        }
        .buttonStyle(SoftPressButtonStyle())
        .animation(Motion.settle, value: selected.id)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(selected.name + " " + selected.percentText)
        .accessibilityHint(selected.isRest ? "모든 카테고리를 보여 줘요" : "이 카테고리의 내역을 열어요")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onOpen() }
    }

    // MARK: Selection

    private func select(at point: CGPoint, arcs: [LedgerDonutLayout.Arc]) {
        let x = Double(point.x - diameter / 2)
        let y = Double(point.y - diameter / 2)
        guard (x * x + y * y).squareRoot() > Double(innerRadius) - 8,
              let index = LedgerDonutLayout.index(atX: x, y: y, arcs: arcs),
              slices[index].id != selected.id else { return }
        onSelect(slices[index])
    }
}

// MARK: - Slice shape

/// 원형 그래프 한 조각. 모서리가 둥글고 옆 조각과의 틈이 안팎에서 같은 폭이다.
/// 채울 때는 `eoFill` 을 쓴다 (한 바퀴를 다 채우면 가운데가 뚫린 고리가 된다).
struct LedgerDonutSliceShape: Shape {
    /// 12시에서 시계 방향으로 잰 자리 (한 바퀴 = 1)
    var start: Double
    var end: Double
    let thickness: CGFloat
    /// 옆 조각과의 틈
    let gap: CGFloat
    let cornerRadius: CGFloat

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(start, end) }
        set {
            start = newValue.first
            end = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let outer = Double(min(rect.width, rect.height)) / 2
        let inner = outer - Double(thickness)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        // 차오르다가 살짝 넘쳐도 첫 조각을 덮지 않게
        let from = min(max(start, 0), 1)
        let to = min(max(end, 0), 1)
        let sweep = (to - from) * 2 * Double.pi
        guard inner > 0, sweep > 0 else { return Path() }

        if sweep >= 2 * Double.pi - 0.001 {
            var full = Path()
            full.addEllipse(in: LedgerDonutSliceShape.square(center: center, radius: outer))
            full.addEllipse(in: LedgerDonutSliceShape.square(center: center, radius: inner))
            return full
        }

        let half = Double(gap) / 2
        let reach = sin(min(sweep, Double.pi) / 2)
        // 틈보다 좁은 조각은 그릴 것이 없다
        guard reach * inner > half else { return Path() }

        // 좁은 조각은 양쪽 모서리가 서로 닿지 않게 덜 둥글게
        var corner = min(Double(cornerRadius), Double(thickness) / 2)
        corner = min(corner, (reach * outer - half) / (1 + reach))
        if reach < 1 {
            corner = min(corner, (reach * inner - half) / (1 - reach))
        }

        let first = from * 2 * Double.pi - Double.pi / 2
        let last = to * 2 * Double.pi - Double.pi / 2
        let quarter = Double.pi / 2
        // 모서리 원의 가운데가 조각 옆면에서 돌아간 각도
        let outerTurn = asin((half + corner) / (outer - corner))
        let innerTurn = asin((half + corner) / (inner + corner))

        func point(_ angle: Double, _ radius: Double) -> CGPoint {
            CGPoint(x: center.x + CGFloat(cos(angle) * radius), y: center.y + CGFloat(sin(angle) * radius))
        }

        var path = Path()
        // 바깥 호 → 끝 쪽 모서리 둘 → 안쪽 호(거꾸로) → 시작 쪽 모서리 둘. 모서리 사이의 곧은 옆면은 저절로 이어진다
        path.addRelativeArc(
            center: center, radius: CGFloat(outer),
            startAngle: .radians(first + outerTurn), delta: .radians(sweep - 2 * outerTurn)
        )
        path.addRelativeArc(
            center: point(last - outerTurn, outer - corner), radius: CGFloat(corner),
            startAngle: .radians(last - outerTurn), delta: .radians(quarter + outerTurn)
        )
        path.addRelativeArc(
            center: point(last - innerTurn, inner + corner), radius: CGFloat(corner),
            startAngle: .radians(last + quarter), delta: .radians(quarter - innerTurn)
        )
        path.addRelativeArc(
            center: center, radius: CGFloat(inner),
            startAngle: .radians(last - innerTurn), delta: .radians(-(sweep - 2 * innerTurn))
        )
        path.addRelativeArc(
            center: point(first + innerTurn, inner + corner), radius: CGFloat(corner),
            startAngle: .radians(first + innerTurn + Double.pi), delta: .radians(quarter - innerTurn)
        )
        path.addRelativeArc(
            center: point(first + outerTurn, outer - corner), radius: CGFloat(corner),
            startAngle: .radians(first - quarter), delta: .radians(quarter + outerTurn)
        )
        path.closeSubpath()
        return path
    }

    private static func square(center: CGPoint, radius: Double) -> CGRect {
        let side = CGFloat(radius)
        return CGRect(x: center.x - side, y: center.y - side, width: side * 2, height: side * 2)
    }
}

// MARK: - Layout

/// 원형 그래프의 조각 자리. 12시에서 시계 방향으로 돌고, 한 바퀴가 1이다.
enum LedgerDonutLayout {
    struct Arc: Equatable {
        let start: Double
        let length: Double

        var middle: Double { start + length / 2 }
        var end: Double { start + length }
    }

    /// 아주 적은 조각도 보이게 이만큼은 차지하게 한다
    static let minimumLength = 0.025

    static func arcs(for shares: [Double]) -> [Arc] {
        let raw = shares.map { max(minimumLength, $0) }
        let total = raw.reduce(0, +)
        var start = 0.0
        return raw.map { value in
            let arc = Arc(start: start, length: value / total)
            start = arc.end
            return arc
        }
    }

    /// 가운데에서 잰 자리(아래쪽이 +y)가 몇 번째 조각인지
    static func index(atX x: Double, y: Double, arcs: [Arc]) -> Int? {
        guard !arcs.isEmpty, x != 0 || y != 0 else { return nil }
        var turn = atan2(x, -y) / (2 * Double.pi)
        if turn < 0 { turn += 1 }
        return arcs.firstIndex { turn < $0.end } ?? arcs.count - 1
    }
}
