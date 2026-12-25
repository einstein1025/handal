import SwiftUI

// MARK: - Inks

/// 카드 한 장에 쓰는 물감 세 가지. 실제 카드를 인쇄하듯 번짐 없이 꽉 찬 색만 쓴다.
struct CardInks: Equatable {
    /// 카드 바탕
    let base: String
    /// 무늬의 주된 색
    let second: String
    /// 무늬의 곁들이는 색
    let third: String
    /// 바탕이 밝은 색인지 (위에 놓는 표시를 어둡게 할지)
    let isLight: Bool
    /// 어두운 화면에서 작은 표시·그래프에 쓰는 밝은 색
    let darkMark: String

    static let cash = CardInks(base: "#CFE3CF", second: "#2F6B4B", third: "#2F6B4B", isLight: true, darkMark: "#8FC3A2")
}

extension PaletteColor {
    /// 이 색 카드의 물감
    var cardInks: CardInks {
        switch self {
        case .blue: return CardInks(base: "#2A58D0", second: "#F7C6CF", third: "#F5F1E8", isLight: false, darkMark: "#7C9DF5")
        case .indigo: return CardInks(base: "#2B2C63", second: "#F0B544", third: "#DAD8EE", isLight: false, darkMark: "#9C9DE0")
        case .purple: return CardInks(base: "#65409B", second: "#F2A7BE", third: "#F7EBDD", isLight: false, darkMark: "#B392E0")
        case .pink: return CardInks(base: "#F3A5BA", second: "#D63A4C", third: "#FFF4EE", isLight: true, darkMark: "#F3A5BA")
        case .red: return CardInks(base: "#D43B33", second: "#F9CFC2", third: "#24305E", isLight: false, darkMark: "#EE7A72")
        case .orange: return CardInks(base: "#EE6A2D", second: "#FFD9A6", third: "#7B2230", isLight: false, darkMark: "#F58A55")
        case .yellow: return CardInks(base: "#F5C433", second: "#E05A2F", third: "#FFF7E0", isLight: true, darkMark: "#F5C433")
        case .green: return CardInks(base: "#1F7650", second: "#F2C94C", third: "#DCEBDC", isLight: false, darkMark: "#5DB78D")
        case .mint: return CardInks(base: "#93D7C1", second: "#1E6A58", third: "#FFF8E8", isLight: true, darkMark: "#93D7C1")
        case .teal: return CardInks(base: "#11697A", second: "#F28A62", third: "#E5EFEA", isLight: false, darkMark: "#54ABBC")
        case .cyan: return CardInks(base: "#82C6EC", second: "#2450A4", third: "#FFFFFF", isLight: true, darkMark: "#82C6EC")
        case .brown: return CardInks(base: "#865A3D", second: "#F0D2A6", third: "#3B251B", isLight: false, darkMark: "#C2946F")
        case .gray: return CardInks(base: "#2D3035", second: "#9AA0A8", third: "#EFEDE7", isLight: false, darkMark: "#A9AFB7")
        }
    }
}

extension CardArt {
    var displayName: String {
        switch self {
        case .tiles: return "타일"
        case .circles: return "동그라미"
        case .arcs: return "무지개"
        case .stripes: return "줄무늬"
        case .check: return "체크"
        case .flower: return "꽃"
        case .waves: return "물결"
        case .letter: return "글자"
        case .cash: return "지폐"
        case .plain: return "단색"
        }
    }
}

extension PaymentMethod {
    /// 이 결제수단의 물감 (현금은 지폐색)
    var inks: CardInks { isCash ? CardInks.cash : color.cardInks }

    /// 내역 줄의 작은 표시, 작은 그래프에 쓰는 대표 색
    var markColor: Color {
        let inks = self.inks
        // 지폐 바탕은 흰 화면에서 흐려서 무늬 색을 쓴다
        return Color.dynamic(light: isCash ? inks.second : inks.base, dark: inks.darkMark)
    }
}

// MARK: - Shapes of the print

/// 무늬 한 겹: 모양과 색 번호
struct CardPrintLayer {
    enum Ink {
        case base
        case second
        case third
    }

    let path: Path
    let ink: Ink
}

/// 카드 무늬의 모양. 가로 100, 세로 158 자리에 그린 값이고 화면에서는 카드 크기에 맞춰 늘린다.
enum CardPrint {
    /// 실제 카드(54 × 85.6mm)와 같은 비율
    static let size = CGSize(width: 100, height: 158)
    static let aspectRatio: CGFloat = 100.0 / 158.0

    static func layers(for art: CardArt) -> [CardPrintLayer] {
        switch art {
        case .tiles: return tiles
        case .circles:
            return [
                CardPrintLayer(path: disc(72, 112, 56), ink: .second),
                CardPrintLayer(path: disc(24, 136, 30), ink: .third)
            ]
        case .arcs:
            return [
                CardPrintLayer(path: disc(100, 158, 112), ink: .second),
                CardPrintLayer(path: disc(100, 158, 92), ink: .base),
                CardPrintLayer(path: disc(100, 158, 72), ink: .third),
                CardPrintLayer(path: disc(100, 158, 52), ink: .base),
                CardPrintLayer(path: disc(100, 158, 32), ink: .second)
            ]
        case .stripes:
            return [
                CardPrintLayer(path: stripe(y: 78), ink: .second),
                CardPrintLayer(path: stripe(y: 98), ink: .third),
                CardPrintLayer(path: stripe(y: 118), ink: .second)
            ]
        case .check: return check
        case .flower:
            return flower(x: 64, y: 116, reach: 36, petals: .second, heart: .third)
                + flower(x: 83, y: 31, reach: 8.5, petals: .third, heart: .second)
        case .waves:
            return [
                CardPrintLayer(path: wave(y: 74), ink: .second),
                CardPrintLayer(path: wave(y: 100), ink: .third),
                CardPrintLayer(path: wave(y: 126), ink: .second)
            ]
        case .cash: return cash
        case .letter, .plain: return []
        }
    }

    // MARK: Parts

    private static func disc(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    /// 꼭짓점에서 from ~ from + 90도까지 펼친 반의반 원
    private static func quarter(x: CGFloat, y: CGFloat, from degrees: Double) -> Path {
        var path = Path()
        let corner = CGPoint(x: x, y: y)
        path.move(to: corner)
        path.addArc(
            center: corner,
            radius: 50,
            startAngle: .degrees(degrees),
            endAngle: .degrees(degrees + 90),
            clockwise: false
        )
        path.closeSubpath()
        return path
    }

    private static let tiles: [CardPrintLayer] = [
        CardPrintLayer(path: quarter(x: 0, y: 108, from: -90), ink: .second),
        CardPrintLayer(path: quarter(x: 50, y: 58, from: 0), ink: .third),
        CardPrintLayer(path: quarter(x: 50, y: 108, from: 90), ink: .third),
        CardPrintLayer(path: quarter(x: 100, y: 158, from: 180), ink: .second)
    ]

    private static func stripe(y: CGFloat) -> Path {
        let tilt = CGAffineTransform(translationX: 50, y: 100)
            .rotated(by: -32 * .pi / 180)
            .translatedBy(x: -50, y: -100)
        return Path(CGRect(x: -60, y: y, width: 240, height: 14)).applying(tilt)
    }

    private static let check: [CardPrintLayer] = {
        var upper = Path()
        var lower = Path()
        for row in 0..<4 {
            for column in 0..<5 where (row + column).isMultiple(of: 2) {
                let cell = CGRect(x: CGFloat(column) * 20, y: 78 + CGFloat(row) * 20, width: 20, height: 20)
                if row == 3 {
                    lower.addRect(cell)
                } else {
                    upper.addRect(cell)
                }
            }
        }
        return [CardPrintLayer(path: upper, ink: .second), CardPrintLayer(path: lower, ink: .third)]
    }()

    /// 꽃잎 여섯 장. reach = 가운데에서 꽃잎 가운데까지
    private static func flower(
        x: CGFloat,
        y: CGFloat,
        reach: CGFloat,
        petals: CardPrintLayer.Ink,
        heart: CardPrintLayer.Ink
    ) -> [CardPrintLayer] {
        var layers: [CardPrintLayer] = []
        for index in 0..<6 {
            let angle = (Double(index) * 60 - 90) * Double.pi / 180
            let px = x + reach * CGFloat(cos(angle))
            let py = y + reach * CGFloat(sin(angle))
            layers.append(CardPrintLayer(path: disc(px, py, reach * 0.62), ink: petals))
        }
        layers.append(CardPrintLayer(path: disc(x, y, reach * 0.72), ink: petals))
        layers.append(CardPrintLayer(path: disc(x, y, reach * 0.42), ink: heart))
        return layers
    }

    private static func wave(y: CGFloat) -> Path {
        let thickness: CGFloat = 13
        var path = Path()
        path.move(to: CGPoint(x: 0, y: y))
        for index in 0..<4 {
            let start = CGFloat(index) * 25
            let bend: CGFloat = index.isMultiple(of: 2) ? -14 : 14
            path.addQuadCurve(to: CGPoint(x: start + 25, y: y), control: CGPoint(x: start + 12.5, y: y + bend))
        }
        path.addLine(to: CGPoint(x: 100, y: y + thickness))
        for index in (0..<4).reversed() {
            let start = CGFloat(index) * 25
            let bend: CGFloat = index.isMultiple(of: 2) ? -14 : 14
            path.addQuadCurve(
                to: CGPoint(x: start, y: y + thickness),
                control: CGPoint(x: start + 12.5, y: y + thickness + bend)
            )
        }
        path.closeSubpath()
        return path
    }

    /// 지폐: 테두리, 가운데 동그라미와 원 표시, 네 귀의 점
    private static let cash: [CardPrintLayer] = {
        var frame = Path()
        frame.addRect(CGRect(x: 7, y: 7, width: 86, height: 144))
        var layers = [
            CardPrintLayer(path: frame.strokedPath(StrokeStyle(lineWidth: 1.6)), ink: .second),
            CardPrintLayer(path: disc(50, 79, 28), ink: .second)
        ]
        for x in [CGFloat(18), 82] {
            for y in [CGFloat(18), 140] {
                layers.append(CardPrintLayer(path: disc(x, y, 3.4), ink: .second))
            }
        }
        var won = Path()
        won.move(to: CGPoint(x: 36, y: 69))
        won.addLine(to: CGPoint(x: 43, y: 90))
        won.addLine(to: CGPoint(x: 50, y: 69))
        won.addLine(to: CGPoint(x: 57, y: 90))
        won.addLine(to: CGPoint(x: 64, y: 69))
        won.move(to: CGPoint(x: 33, y: 78))
        won.addLine(to: CGPoint(x: 67, y: 78))
        layers.append(CardPrintLayer(
            path: won.strokedPath(StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round)),
            ink: .base
        ))
        return layers
    }()

    /// IC칩 판
    static let chipPlate = Path(roundedRect: CGRect(x: 11, y: 24, width: 19, height: 15), cornerRadius: 3)

    /// IC칩의 가는 선
    static let chipLines: Path = {
        var path = Path()
        for y in [CGFloat(29), 34] {
            path.move(to: CGPoint(x: 11, y: y))
            path.addLine(to: CGPoint(x: 17.5, y: y))
            path.move(to: CGPoint(x: 23.5, y: y))
            path.addLine(to: CGPoint(x: 30, y: y))
        }
        for x in [CGFloat(17.5), 23.5] {
            path.move(to: CGPoint(x: x, y: 24))
            path.addLine(to: CGPoint(x: x, y: 39))
        }
        return path
    }()
}

// MARK: - View

/// 카드 앞면 (세로 카드). 바탕색 → 무늬 → IC칩 순서로 그린다. 크기는 바깥에서 정하고, 모서리는 `CardOutline` 으로 자른다.
struct CardPrintView: View {
    private let art: CardArt
    private let inks: CardInks
    private let letter: String

    /// - Parameters:
    ///   - art: 무늬
    ///   - inks: 물감
    ///   - letter: "글자" 무늬에 크게 적을 한 글자
    init(art: CardArt, inks: CardInks, letter: String = "") {
        self.art = art
        self.inks = inks
        self.letter = letter
    }

    var body: some View {
        Canvas { context, size in
            let scale = max(size.width / CardPrint.size.width, size.height / CardPrint.size.height)
            context.scaleBy(x: scale, y: scale)
            context.fill(Path(CGRect(origin: .zero, size: CardPrint.size)), with: .color(color(.base)))
            for layer in CardPrint.layers(for: art) {
                context.fill(layer.path, with: .color(color(layer.ink)))
            }
            if art == .letter && !letter.isEmpty {
                let glyph = Text(verbatim: letter)
                    .font(.system(size: 108, weight: .black))
                    .foregroundStyle(color(.second))
                context.draw(glyph, at: CGPoint(x: 55, y: 105), anchor: .center)
            }
            if art != .cash {
                context.fill(CardPrint.chipPlate, with: .color(Color(hex: "#E9DFC4")))
                context.stroke(CardPrint.chipLines, with: .color(Color(hex: "#8D7D55")), lineWidth: 0.8)
            }
        }
        .accessibilityHidden(true)
    }

    private func color(_ ink: CardPrintLayer.Ink) -> Color {
        switch ink {
        case .base: return Color(hex: inks.base)
        case .second: return Color(hex: inks.second)
        case .third: return Color(hex: inks.third)
        }
    }
}

/// 카드 크기에 맞춰 둥글어지는 카드 테두리. 지폐는 모서리가 거의 각지다.
struct CardOutline: Shape {
    var isCash = false

    func path(in rect: CGRect) -> Path {
        Path(roundedRect: rect, cornerRadius: rect.width * (isCash ? 0.025 : 0.075), style: .continuous)
    }
}
