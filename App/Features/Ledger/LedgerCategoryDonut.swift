import SwiftUI
import Charts

/// 원형 그래프 한 조각
struct LedgerCategorySlice: Identifiable {
    let id: String
    let name: String
    let share: Double
    /// 조각 바탕 (카테고리 아이콘의 동그라미처럼 연한 색)
    let fill: Color
    /// 조각 안에 넣는 아이콘 색
    let glyph: Color
    /// "그 외"는 nil. 아이콘 대신 이름을 적는다
    let symbol: String?
}

/// 카테고리 원형 그래프 (사용자 요청 2026-12-27).
/// 조각은 목록의 아이콘과 같은 계열의 연한 색이고(동그라미 바탕보다는 조금 진하다), 자리가 넉넉한 조각에는 그 카테고리의 아이콘이 들어간다.
/// 가운데에는 가장 많이 쓴 곳을 적고, 조각을 누르면 그 조각의 이름과 비율로 바뀐다.
struct LedgerCategoryDonut: View {
    let slices: [LedgerCategorySlice]
    /// 가운데 작은 글자: "가장 많이 쓴 곳"
    let caption: String

    @State private var selectedID: String? = nil

    private let diameter: CGFloat = 188
    private let ring: CGFloat = 34

    var body: some View {
        let arcs = LedgerDonutLayout.arcs(for: slices.map(\.share))
        ZStack {
            chart(arcs)
            ForEach(Array(slices.enumerated()), id: \.element.id) { index, slice in
                if arcs[index].length >= LedgerDonutLayout.minimumMarkLength(hasSymbol: slice.symbol != nil) {
                    mark(slice, arc: arcs[index])
                }
            }
            center
        }
        .frame(width: diameter, height: diameter)
        .contentShape(Circle())
        .gesture(
            SpatialTapGesture().onEnded { value in
                select(at: value.location, arcs: arcs)
            }
        )
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("카테고리별 지출 비율")
        .accessibilityValue(caption + " " + slices.map { $0.name + " " + WonFormat.percent($0.share) }.joined(separator: ", "))
    }

    // MARK: Pieces

    private func chart(_ arcs: [LedgerDonutLayout.Arc]) -> some View {
        let isSingle = slices.count == 1
        return Chart {
            ForEach(Array(slices.enumerated()), id: \.element.id) { index, slice in
                SectorMark(
                    angle: .value("비율", arcs[index].length),
                    innerRadius: .fixed(diameter / 2 - ring),
                    outerRadius: .fixed(diameter / 2),
                    angularInset: isSingle ? 0 : 1.25
                )
                .cornerRadius(isSingle ? 0 : 6)
                .foregroundStyle(slice.fill)
                .opacity(isDimmed(slice) ? 0.4 : 1)
            }
        }
        .chartLegend(.hidden)
    }

    /// 조각 안의 아이콘. "그 외"는 이름
    private func mark(_ slice: LedgerCategorySlice, arc: LedgerDonutLayout.Arc) -> some View {
        let radius = (diameter - ring) / 2
        let angle = arc.middle * 2 * Double.pi
        return Group {
            if let symbol = slice.symbol {
                Image(systemName: symbol)
                    .symbolRenderingMode(.monochrome)
                    .font(.system(size: 14, weight: .medium))
            } else {
                Text(slice.name)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .foregroundStyle(slice.glyph)
        .opacity(isDimmed(slice) ? 0.4 : 1)
        .offset(x: radius * CGFloat(sin(angle)), y: -radius * CGFloat(cos(angle)))
        .allowsHitTesting(false)
    }

    private var center: some View {
        let selected = slices.first { $0.id == selectedID }
        return VStack(spacing: 2) {
            Text(selected?.name ?? caption)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            Text(selected.map { WonFormat.percent($0.share) } ?? slices.first?.name ?? "")
                .font(.title3.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(width: diameter - ring * 2 - 24)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .allowsHitTesting(false)
    }

    // MARK: Selection

    private func isDimmed(_ slice: LedgerCategorySlice) -> Bool {
        guard let selectedID, slices.contains(where: { $0.id == selectedID }) else { return false }
        return slice.id != selectedID
    }

    /// 조각을 누르면 고르고, 같은 조각이나 가운데를 누르면 처음으로 돌아간다
    private func select(at point: CGPoint, arcs: [LedgerDonutLayout.Arc]) {
        let x = Double(point.x - diameter / 2)
        let y = Double(point.y - diameter / 2)
        var tapped: String? = nil
        if (x * x + y * y).squareRoot() > Double(diameter / 2 - ring) - 6,
           let index = LedgerDonutLayout.index(atX: x, y: y, arcs: arcs) {
            tapped = slices[index].id
        }
        withAnimation(Theme.quick) {
            selectedID = tapped == selectedID ? nil : tapped
        }
    }
}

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
    /// 아이콘이나 이름이 들어갈 만한 조각의 길이
    static func minimumMarkLength(hasSymbol: Bool) -> Double { hasSymbol ? 0.06 : 0.08 }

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
