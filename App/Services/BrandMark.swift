import SwiftUI
import UIKit

/// 앱 아이콘에서 로고만 떼어 낸 것. 연한 색 동그라미 위에 올린다 (구독 달력, 사용자 요청 2026-12-27).
struct BrandMark {
    /// 떼어 낸 로고. 떼어 낼 수 없으면 아이콘 그대로
    let image: UIImage
    /// 로고를 대표하는 색 (동그라미에 연하게 깐다)
    let tint: Color
    /// 로고만 떼어 냈는지. 아니면 아이콘을 동그랗게 잘라 쓴다
    let isCutOut: Bool
    /// 검은 로고인지 (다크 모드에서는 희게 그린다)
    let isBlack: Bool

    init?(icon: UIImage) {
        guard let source = icon.cgImage, let pixels = BrandMarkMaker.read(source) else { return nil }
        if let logo = BrandMarkMaker.cutOut(pixels, side: BrandMarkMaker.side),
           let whole = BrandMarkMaker.picture(logo.pixels),
           let cropped = whole.cropping(to: logo.bounds) {
            image = UIImage(cgImage: cropped)
            tint = logo.tint.color
            isCutOut = true
            isBlack = logo.tint.isBlack
        } else {
            image = icon
            tint = BrandMarkMaker.mainColor(of: pixels).color
            isCutOut = false
            isBlack = false
        }
    }
}

/// 아이콘의 바탕이 흰색이나 검은색 한 가지면 바탕을 투명하게 만들어 로고만 남긴다.
/// 색이 있는 바탕(디즈니+, 웨이브 …)은 그 색이 곧 그 서비스의 색이라 건드리지 않는다.
enum BrandMarkMaker {
    /// 0...255
    struct Ink: Equatable {
        var red: Double
        var green: Double
        var blue: Double

        var strongest: Double { max(red, green, blue) }
        var weakest: Double { min(red, green, blue) }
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
    }

    static let side = 180

    // MARK: - Logo

    static func cutOut(_ pixels: [UInt8], side: Int) -> Logo? {
        guard let paper = background(of: pixels, side: side) else { return nil }
        var result = [UInt8](repeating: 0, count: pixels.count)
        var average = Average()
        var minX = side, minY = side, maxX = -1, maxY = -1
        // 가장자리에 빛나는 테두리가 그려진 아이콘이 있어서 바깥쪽은 버린다
        let margin = Int((Double(side) * 0.075).rounded())
        for y in margin..<(side - margin) {
            for x in margin..<(side - margin) {
                let at = (y * side + x) * 4
                let seen = ink(pixels, at: at)
                let distance = seen.distance(to: paper)
                guard distance > 18 else { continue }
                let step = min((distance - 18) / 52, 1)
                let alpha = step * step * (3 - 2 * step)
                // 로고 가장자리에 섞인 바탕색을 뺀다
                let pure = Ink(
                    red: unmixed(seen.red, paper.red, alpha),
                    green: unmixed(seen.green, paper.green, alpha),
                    blue: unmixed(seen.blue, paper.blue, alpha)
                )
                result[at] = UInt8(pure.red * alpha)
                result[at + 1] = UInt8(pure.green * alpha)
                result[at + 2] = UInt8(pure.blue * alpha)
                result[at + 3] = UInt8(255 * alpha)
                average.add(pure, weight: alpha)
                if alpha > 0.24 {
                    minX = min(minX, x)
                    maxX = max(maxX, x)
                    minY = min(minY, y)
                    maxY = max(maxY, y)
                }
            }
        }
        guard maxX > minX, maxY > minY else { return nil }
        let bounds = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
        return Logo(pixels: result, bounds: bounds, tint: average.ink)
    }

    /// 아이콘 전체를 대표하는 색
    static func mainColor(of pixels: [UInt8]) -> Ink {
        var average = Average()
        for at in stride(from: 0, to: pixels.count - 3, by: 4) {
            average.add(ink(pixels, at: at), weight: 1)
        }
        return average.ink
    }

    /// 네 변 안쪽을 훑어서 바탕색을 알아낸다. 한 가지 흰색이나 검은색이 아니면 nil.
    private static func background(of pixels: [UInt8], side: Int) -> Ink? {
        let near = Int((Double(side) * 0.09).rounded())
        let far = side - 1 - near
        var samples: [Ink] = []
        for step in 0..<15 {
            let along = Int((Double(side) * (0.22 + 0.04 * Double(step))).rounded())
            for (x, y) in [(along, near), (along, far), (near, along), (far, along)] {
                samples.append(ink(pixels, at: (y * side + x) * 4))
            }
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

    private static func ink(_ pixels: [UInt8], at index: Int) -> Ink {
        Ink(red: Double(pixels[index]), green: Double(pixels[index + 1]), blue: Double(pixels[index + 2]))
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
