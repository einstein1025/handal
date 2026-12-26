import SwiftUI
import UIKit

/// 가게·서비스의 앱 아이콘을 동그라미에 넣기 좋게 다듬은 것 (사용자 요청 2026-12-27). `LedgerIcon` 이 그린다.
struct BrandMark {
    enum Style {
        /// 흰색·검은색 바탕을 떼고 로고만 남겼다. 연한 색 동그라미 가운데에 놓는다
        case logo
        /// 그림이 가장자리까지 차 있고 군데군데 희다. 흰 곳만 비워서 연한 색 동그라미에 꽉 채운다
        case wide
        /// 바탕색이 곧 그 가게의 색이다. 아이콘 그대로 동그랗게 자른다
        case whole
    }

    let style: Style
    /// 다듬은 그림 (`whole` 이면 아이콘 그대로)
    let image: UIImage
    /// 앱스토어에 올라온 아이콘 그대로
    let original: UIImage
    /// 로고를 대표하는 색 (동그라미에 연하게 깐다)
    let tint: Color
    /// 검은 로고인지 (다크 모드에서는 희게 그린다)
    let isBlack: Bool
    /// 검정이나 남색이 섞여 있어서 다크 모드에서는 원래의 흰 바탕이 있어야 보이는지
    let needsPaper: Bool

    init?(icon: UIImage) {
        guard let source = icon.cgImage, let pixels = BrandMarkMaker.read(source) else { return nil }
        original = icon
        if let logo = BrandMarkMaker.cutOut(pixels),
           let picture = BrandMarkMaker.picture(logo.pixels),
           let cropped = logo.isWide ? picture : picture.cropping(to: logo.bounds) {
            style = logo.isWide ? .wide : .logo
            image = UIImage(cgImage: cropped)
            tint = logo.tint.color
            isBlack = logo.tint.isBlack && !logo.isWide
            needsPaper = logo.needsPaper
        } else {
            style = .whole
            image = icon
            tint = BrandMarkMaker.mainColor(of: pixels).color
            isBlack = false
            needsPaper = false
        }
    }

    /// 동그라미 지름에 대한 로고의 크기. 대각선 길이를 맞춰서 네모난 로고와 가로로 긴 글자 로고가 비슷한 크기로 보인다.
    static func share(of size: CGSize) -> CGSize {
        guard size.width > 0, size.height > 0 else { return .zero }
        let diagonal = (size.width * size.width + size.height * size.height).squareRoot()
        let scale = min(0.82 / diagonal, 0.6 / size.height)
        return CGSize(width: size.width * scale, height: size.height * scale)
    }
}

/// 아이콘의 바탕이 흰색이나 검은색 한 가지면 바탕을 투명하게 만들어 로고만 남긴다.
/// 색이 있는 바탕(메가커피, CU …)은 그 색이 곧 그 가게의 색이라 건드리지 않는다.
enum BrandMarkMaker {
    /// 0...255
    struct Ink {
        var red: Double
        var green: Double
        var blue: Double

        var strongest: Double { max(red, green, blue) }
        var weakest: Double { min(red, green, blue) }
        /// 검정·남색·짙은 회색처럼 어두운 화면에서 묻히는 색인지
        var isHardToSeeOnDark: Bool {
            let brightness = 0.3 * red + 0.59 * green + 0.11 * blue
            return brightness < (strongest - weakest < 40 ? 125 : 75)
        }
        var isBlack: Bool { strongest < 90 && strongest - weakest < 40 }
        var color: Color { Color(.sRGB, red: red / 255, green: green / 255, blue: blue / 255) }

        func distance(to other: Ink) -> Double {
            max(abs(red - other.red), abs(green - other.green), abs(blue - other.blue))
        }
    }

    struct Logo {
        /// 바탕이 투명해진 그림 (한 점에 빨강·초록·파랑·투명도 네 칸, 투명도를 곱해 둔 값)
        var pixels: [UInt8]
        /// 로고가 있는 자리
        var bounds: CGRect
        var tint: Ink
        var isWide: Bool
        var needsPaper: Bool
    }

    /// 다룰 그림의 한 변
    static let side = 180

    // MARK: - Logo

    /// 떼어 낼 수 없는 아이콘이면 nil
    static func cutOut(_ pixels: [UInt8]) -> Logo? {
        let plain = plainPaper(of: pixels)
        if plain == nil && !hasWhiteRim(pixels) { return nil }
        let paper = plain ?? Ink(red: 255, green: 255, blue: 255)

        // 바탕색과 얼마나 다른지. 가장자리에 빛나는 테두리가 그려진 아이콘이 있어서, 로고만 남길 때는 바깥쪽을 버린다
        let margin = plain == nil ? 0 : Int((Double(side) * 0.075).rounded())
        var distances = [Double](repeating: 0, count: side * side)
        for y in margin..<(side - margin) {
            for x in margin..<(side - margin) {
                distances[y * side + x] = ink(pixels, x, y).distance(to: paper)
            }
        }
        // 가까운 곳에서 가장 진한 점을 "꽉 찬 로고"로 보고, 그보다 옅은 가장자리는 옅은 만큼 투명하게 한다
        let nearby = strongestNearby(distances)

        var result = [UInt8](repeating: 0, count: pixels.count)
        var average = Average()
        var total = 0.0, lightWeight = 0.0, darkWeight = 0.0
        var minX = side, minY = side, maxX = -1, maxY = -1
        for y in margin..<(side - margin) {
            for x in margin..<(side - margin) {
                let index = y * side + x
                guard distances[index] > 18 else { continue }
                let alpha = min((distances[index] - 10) / max(nearby[index] - 10, 30), 1)
                let seen = ink(pixels, x, y)
                // 로고 가장자리에 섞인 바탕색을 뺀다
                let pure = Ink(
                    red: unmixed(seen.red, paper.red, alpha),
                    green: unmixed(seen.green, paper.green, alpha),
                    blue: unmixed(seen.blue, paper.blue, alpha)
                )
                result[index * 4] = UInt8(pure.red * alpha)
                result[index * 4 + 1] = UInt8(pure.green * alpha)
                result[index * 4 + 2] = UInt8(pure.blue * alpha)
                result[index * 4 + 3] = UInt8(255 * alpha)
                average.add(pure, weight: alpha)
                total += alpha
                if pure.weakest > 190 { lightWeight += alpha }
                if pure.isHardToSeeOnDark { darkWeight += alpha }
                // 아이콘 모서리의 희미한 점(넷플릭스)까지 로고로 세면 로고가 작아진다
                if alpha > 0.24 && distances[index] > 40 {
                    minX = min(minX, x)
                    maxX = max(maxX, x)
                    minY = min(minY, y)
                    maxY = max(maxY, y)
                }
            }
        }
        guard maxX > minX, maxY > minY else { return nil }
        // 검은 바탕의 흰 로고(무신사)는 바탕을 떼면 밝은 화면에서 사라진다
        if paper.strongest < 40 && lightWeight > total * 0.1 { return nil }

        let tint = average.ink
        return Logo(
            pixels: result,
            bounds: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1),
            tint: tint,
            isWide: plain == nil,
            // 검은 바탕의 로고(넷플릭스)는 처음부터 어두운 곳에 놓이게 그린 것이라 괜찮다
            needsPaper: plain == nil || (paper.weakest > 228 && !tint.isBlack && darkWeight > total * 0.1)
        )
    }

    /// 아이콘 전체를 대표하는 색
    static func mainColor(of pixels: [UInt8]) -> Ink {
        var average = Average()
        for y in 0..<side {
            for x in 0..<side {
                average.add(ink(pixels, x, y), weight: 1)
            }
        }
        return average.ink
    }

    /// 네 변 안쪽을 훑어서 바탕색을 알아낸다. 한 가지 흰색이나 검은색이 아니면 nil.
    private static func plainPaper(of pixels: [UInt8]) -> Ink? {
        let near = Int((Double(side) * 0.09).rounded())
        let far = side - 1 - near
        var samples: [Ink] = []
        for step in 0..<15 {
            let along = Int((Double(side) * (0.22 + 0.04 * Double(step))).rounded())
            samples.append(ink(pixels, along, near))
            samples.append(ink(pixels, along, far))
            samples.append(ink(pixels, near, along))
            samples.append(ink(pixels, far, along))
        }
        let paper = Ink(
            red: middle(samples.map(\.red)),
            green: middle(samples.map(\.green)),
            blue: middle(samples.map(\.blue))
        )
        guard paper.weakest > 228 || paper.strongest < 40 else { return nil }
        let same = samples.filter { $0.distance(to: paper) < 26 }.count
        return Double(same) >= Double(samples.count) * 0.93 ? paper : nil
    }

    /// 동그랗게 잘랐을 때 테두리가 될 자리에 흰 곳이 많은지 (흰 화면에서는 동그라미가 끊겨 보인다)
    private static func hasWhiteRim(_ pixels: [UInt8]) -> Bool {
        let center = Double(side - 1) / 2
        let radius = Double(side) * 0.46
        var white = 0
        for step in 0..<48 {
            let angle = Double(step) / 48 * 2 * Double.pi
            let x = Int((center + radius * cos(angle)).rounded())
            let y = Int((center + radius * sin(angle)).rounded())
            if ink(pixels, x, y).weakest > 228 { white += 1 }
        }
        return white >= 12
    }

    /// 두 칸 안에서 가장 큰 값
    private static func strongestNearby(_ values: [Double]) -> [Double] {
        let reach = 2
        var rows = values
        for y in 0..<side {
            for x in 0..<side {
                for near in max(0, x - reach)...min(side - 1, x + reach) {
                    rows[y * side + x] = max(rows[y * side + x], values[y * side + near])
                }
            }
        }
        var result = rows
        for y in 0..<side {
            for near in max(0, y - reach)...min(side - 1, y + reach) {
                for x in 0..<side {
                    result[y * side + x] = max(result[y * side + x], rows[near * side + x])
                }
            }
        }
        return result
    }

    private static func ink(_ pixels: [UInt8], _ x: Int, _ y: Int) -> Ink {
        let index = (y * side + x) * 4
        return Ink(red: Double(pixels[index]), green: Double(pixels[index + 1]), blue: Double(pixels[index + 2]))
    }

    private static func unmixed(_ value: Double, _ paper: Double, _ alpha: Double) -> Double {
        min(max((value - paper * (1 - alpha)) / max(alpha, 0.05), 0), 255)
    }

    private static func middle(_ values: [Double]) -> Double {
        values.sorted()[values.count / 2]
    }

    /// 평균 색. 또렷한 색이 조금이라도 있으면 흰색·검은색은 빼고 센다.
    private struct Average {
        private var all = Ink(red: 0, green: 0, blue: 0)
        private var allWeight = 0.0
        private var vivid = Ink(red: 0, green: 0, blue: 0)
        private var vividWeight = 0.0

        mutating func add(_ ink: Ink, weight: Double) {
            all = Average.sum(all, ink, weight)
            allWeight += weight
            if ink.strongest - ink.weakest > 50 {
                vivid = Average.sum(vivid, ink, weight)
                vividWeight += weight
            }
        }

        var ink: Ink {
            let usesVivid = vividWeight > allWeight * 0.15
            let total = usesVivid ? vivid : all
            let weight = max(usesVivid ? vividWeight : allWeight, 1)
            return Ink(red: total.red / weight, green: total.green / weight, blue: total.blue / weight)
        }

        private static func sum(_ total: Ink, _ ink: Ink, _ weight: Double) -> Ink {
            Ink(
                red: total.red + ink.red * weight,
                green: total.green + ink.green * weight,
                blue: total.blue + ink.blue * weight
            )
        }
    }

    // MARK: - Pictures

    /// 홈페이지에서 받은 로고(바탕이 투명하거나 네모가 아닐 수 있다)를 앱 아이콘처럼 흰 바탕의 네모 그림으로 만든다.
    /// 동그랗게 자르면 잘려 나갈 로고는 줄여서 가운데에 놓는다.
    static func squared(_ picture: UIImage) -> UIImage? {
        guard picture.size.width > 0, picture.size.height > 0 else { return nil }
        let full = placed(picture, share: 1)
        guard let source = full.cgImage, let pixels = read(source) else { return nil }
        // 흰 종이 위에 보이는 것이 없으면(투명한 그림, 흰 로고) 쓰지 않는다
        let isVisible = stride(from: 0, to: pixels.count, by: 4).contains { index in
            min(pixels[index], pixels[index + 1], pixels[index + 2]) < 215
        }
        guard isVisible else { return nil }
        return reachesOutOfCircle(pixels) ? placed(picture, share: 0.7) : full
    }

    /// 흰 네모 가운데에 그림을 놓는다
    private static func placed(_ picture: UIImage, share: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let length = CGFloat(side)
        let scale = length * share / max(picture.size.width, picture.size.height)
        let width = picture.size.width * scale
        let height = picture.size.height * scale
        return UIGraphicsImageRenderer(size: CGSize(width: length, height: length), format: format).image { renderer in
            UIColor.white.setFill()
            renderer.fill(CGRect(x: 0, y: 0, width: length, height: length))
            renderer.cgContext.interpolationQuality = .high
            picture.draw(in: CGRect(x: (length - width) / 2, y: (length - height) / 2, width: width, height: height))
        }
    }

    /// 흰 바탕 위의 로고가 동그라미 밖으로 나가는지. 네 귀퉁이에 색이 있으면 바탕색이라 잘려도 된다.
    private static func reachesOutOfCircle(_ pixels: [UInt8]) -> Bool {
        let near = 4
        let far = side - 1 - near
        let corners = [ink(pixels, near, near), ink(pixels, far, near), ink(pixels, near, far), ink(pixels, far, far)]
        guard corners.allSatisfy({ $0.weakest > 228 }) else { return false }
        let center = Double(side - 1) / 2
        var all = 0
        var outside = 0
        for y in 0..<side {
            for x in 0..<side where ink(pixels, x, y).weakest < 215 {
                all += 1
                if hypot(Double(x) - center, Double(y) - center) > Double(side) / 2 { outside += 1 }
            }
        }
        return Double(outside) > Double(all) * 0.02
    }

    static func read(_ source: CGImage) -> [UInt8]? {
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let isDrawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(
                    data: buffer.baseAddress,
                    width: side,
                    height: side,
                    bitsPerComponent: 8,
                    bytesPerRow: side * 4,
                    space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  ) else { return false }
            context.interpolationQuality = .high
            context.draw(source, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return isDrawn ? pixels : nil
    }

    static func picture(_ pixels: [UInt8]) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(
            width: side,
            height: side,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: side * 4,
            space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }
}
