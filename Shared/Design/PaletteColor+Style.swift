import SwiftUI

/// PaletteColor(일정·카드·카테고리 색 이름)의 실제 SwiftUI 색.
///
/// | 속성 | 쓰는 곳 |
/// |---|---|
/// | `color` | 색 막대·점·차트 조각·색 견본. 다크 모드에서는 조금 더 밝다. |
/// | `softFill` | 옅은 배경 (라이트 ≈ 16%, 다크 ≈ 26%): 태그 |
/// | `onSoft` | `softFill` 위 글자. 원형 그래프 조각(`chartFill`) 위 아이콘도 이 색. 라이트(회색 바탕 위에서도)·다크 모두 4.5:1 이상 |
/// | `eventFill` · `eventText` | 달력의 일정 칩 (앱·위젯). 아이폰 캘린더처럼 아주 옅은 바탕에 밝은 글자 (사용자 요청 2026-12-27) |
/// | `glyph` | 옅은 바탕 위 아이콘. 라이트 모드의 노랑·민트·하늘·주황·초록·회색은 조금 진하게 (3:1 이상) |
/// | `iconFill` | 카테고리 아이콘의 동그라미 바탕: `glyph` 를 연하게 깐 색 (라이트 ≈ 13%, 다크 ≈ 24%) |
/// | `chartFill` | 원형 그래프 조각. `iconFill` 보다 조금 진하지만 여전히 연하다 (라이트 ≈ 38%, 다크 ≈ 46%) |
/// | `line` | 바탕 없이 선으로만 그리는 카테고리 아이콘 (시안 v4.3 의 낮은 채도, 2026-12-29) |
/// | `slice` | 카테고리 원형 그래프 조각과 비율 막대 (`line` 과 짝인 파스텔) |
/// | `onColor` | `color`로 꽉 찬 작은 면 위의 아이콘 (색 견본 체크, 미니 카드 IC칩). 밝은 색이면 어두운 글자 |
/// | `solidFill` | 카드 앞면·설정 아이콘처럼 넓게 꽉 채우는 색. 실물 카드처럼 라이트/다크 모두 같은 색 |
/// | `onSolid` | `solidFill` 위 글자·아이콘 (흰색, 노랑·민트·하늘만 어두운 글자) |
///
///     Text(event.title)
///         .foregroundStyle(event.color.eventText)
///         .background(event.color.eventFill, in: Capsule())
extension PaletteColor {
    var color: Color { Self.swatches[self]?.base ?? Theme.textTertiary }
    var softFill: Color { Self.swatches[self]?.softFill ?? Theme.elevated }
    var onSoft: Color { Self.swatches[self]?.onSoft ?? Theme.textSecondary }
    var eventFill: Color { Self.swatches[self]?.eventFill ?? Theme.elevated }
    var eventText: Color { Self.swatches[self]?.eventText ?? Theme.textSecondary }
    var glyph: Color { Self.swatches[self]?.glyph ?? Theme.textSecondary }
    var iconFill: Color { Self.swatches[self]?.iconFill ?? Theme.elevated }
    var chartFill: Color { Self.swatches[self]?.chartFill ?? Theme.track }
    var line: Color { Self.swatches[self]?.line ?? Theme.textSecondary }
    var slice: Color { Self.swatches[self]?.slice ?? Theme.track }
    var onColor: Color { Self.swatches[self]?.onColor ?? Color.white }
    var solidFill: Color { Self.swatches[self]?.solidFill ?? Theme.textTertiary }
    var onSolid: Color { Self.swatches[self]?.onSolid ?? Color.white }

    /// 한 번만 만들어 두고 계속 쓴다 (달력 칸처럼 많이 그리는 곳 대비).
    private static let swatches: [PaletteColor: PaletteSwatch] = {
        var table: [PaletteColor: PaletteSwatch] = [:]
        for palette in PaletteColor.allCases {
            table[palette] = PaletteSwatch(PaletteSpec.spec(for: palette))
        }
        return table
    }()
}

/// 미리 만들어 둔 색 묶음
private struct PaletteSwatch {
    let base: Color
    let softFill: Color
    let onSoft: Color
    let eventFill: Color
    let eventText: Color
    let glyph: Color
    let iconFill: Color
    let chartFill: Color
    let line: Color
    let slice: Color
    let onColor: Color
    let solidFill: Color
    let onSolid: Color

    init(_ spec: PaletteSpec) {
        base = Color.dynamic(light: spec.light, dark: spec.dark)
        // 뒤에 붙인 두 자리는 투명도: 0x29 ≈ 16%, 0x42 ≈ 26%
        softFill = Color.dynamic(light: spec.light + "29", dark: spec.dark + "42")
        onSoft = Color.dynamic(light: spec.onSoftLight, dark: spec.onSoftDark)
        eventFill = Color.dynamic(light: spec.eventFill, dark: spec.dark + "38")
        eventText = Color.dynamic(light: spec.eventText, dark: spec.onSoftDark)
        glyph = Color.dynamic(light: spec.glyphLight, dark: spec.dark)
        // 0x21 ≈ 13%, 0x3D ≈ 24%
        iconFill = Color.dynamic(light: spec.glyphLight + "21", dark: spec.dark + "3D")
        // 0x61 ≈ 38%, 0x75 ≈ 46%
        chartFill = Color.dynamic(light: spec.light + "61", dark: spec.dark + "75")
        line = Color.dynamic(light: spec.line, dark: spec.lineDark)
        slice = Color.dynamic(light: spec.slice, dark: spec.sliceDark)
        onColor = Color.dynamic(
            light: spec.darkGlyphOnLight ? PaletteSpec.darkGlyph : PaletteSpec.lightGlyph,
            dark: spec.darkGlyphOnDark ? PaletteSpec.darkGlyph : PaletteSpec.lightGlyph
        )
        solidFill = Color(hex: spec.solid)
        onSolid = Color(hex: spec.darkGlyphOnSolid ? PaletteSpec.darkGlyph : PaletteSpec.lightGlyph)
    }
}

/// 선 아이콘과 그래프 조각의 색. 식비(주황)·카페(갈색)·쇼핑(분홍)·교통(파랑)·구독(보라)·생활(청록)·그 외(회색)는
/// 시안 v4.3 의 색이고, 나머지는 같은 채도와 밝기로 맞췄다. 다크 모드의 선은 조금 밝게, 조각은 조금 어둡게.
private extension PaletteSpec {
    var line: String { tones.line }
    var lineDark: String { tones.lineDark }
    var slice: String { tones.slice }
    var sliceDark: String { tones.sliceDark }

    private var tones: (line: String, lineDark: String, slice: String, sliceDark: String) {
        switch palette {
        case .blue: return ("#7691AE", "#9DB6D0", "#C3D5E8", "#6F88A3")
        case .indigo: return ("#7F87B8", "#A9B0DC", "#CBD0EA", "#757DAD")
        case .purple: return ("#9483B6", "#B9A9DA", "#D2C5E7", "#8878AA")
        case .pink: return ("#B87F94", "#DBA4B8", "#EDC0CD", "#AC7589")
        case .red: return ("#C07A76", "#E3A09C", "#F1C6C2", "#B3706C")
        case .orange: return ("#BE8756", "#DEAB7E", "#F3CEA5", "#B27F52")
        case .yellow: return ("#B09346", "#DCC078", "#F4E2A8", "#A58B48")
        case .green: return ("#7F9C66", "#A9C590", "#CDE0BC", "#76915F")
        case .mint: return ("#639C8E", "#8FC6B8", "#BDE0D7", "#5D9184")
        case .teal: return ("#749784", "#9DC0AD", "#B0D3C0", "#6B8C7A")
        case .cyan: return ("#6B9DB3", "#98C6DA", "#BFDFEC", "#6492A7")
        case .brown: return ("#A1816B", "#CBAA93", "#E0CDBF", "#967864")
        case .gray: return ("#87919D", "#AAB2BC", "#D7DFE7", "#6D7682")
        }
    }
}

/// 색 하나의 원본 값. 대비는 WCAG 기준으로 맞췄다:
/// - onSoft: softFill 을 흰 카드(#FFFFFF)·회색 바탕(#F2F4F6)·다크 카드(#1C1C1E) 위에 깐 상태에서 4.5:1 이상
/// - glyphLight: softFill(흰 카드 위) 대비 3:1 이상 (그래픽 요소 기준)
/// - solid: 흰 글자 기준 3.2:1 이상(큰 굵은 글자), 그보다 낮은 밝은 색은 어두운 글자
private struct PaletteSpec {
    static let lightGlyph = "#FFFFFF"
    static let darkGlyph = "#1F2329"

    let palette: PaletteColor
    /// 라이트 모드 기본 색
    let light: String
    /// 다크 모드 기본 색 (조금 더 밝게)
    let dark: String
    let onSoftLight: String
    let onSoftDark: String
    /// 달력 일정 칩의 바탕과 글자 (라이트). 글자는 바탕 대비 4:1 안팎이라 또렷하면서도 무겁지 않다.
    let eventFill: String
    let eventText: String
    /// softFill 위 아이콘 색 (라이트). 다크 모드는 `dark`를 그대로 쓴다.
    let glyphLight: String
    /// `color` 위에 어두운 글자를 쓸지 (라이트 / 다크)
    let darkGlyphOnLight: Bool
    let darkGlyphOnDark: Bool
    /// 카드 앞면 색 (모드 무관)
    let solid: String
    let darkGlyphOnSolid: Bool

    static func spec(for palette: PaletteColor) -> PaletteSpec {
        switch palette {
        case .blue:
            return PaletteSpec(palette: .blue, light: "#3182F6", dark: "#4B91F7", onSoftLight: "#195DCA", onSoftDark: "#93C0FF",
                               eventFill: "#E4EEFE", eventText: "#1C6EE5",
                               glyphLight: "#3182F6", darkGlyphOnLight: false, darkGlyphOnDark: false,
                               solid: "#257BF5", darkGlyphOnSolid: false)
        case .indigo:
            return PaletteSpec(palette: .indigo, light: "#5856D6", dark: "#7D7AFF", onSoftLight: "#3B39B0", onSoftDark: "#B4B2FF",
                               eventFill: "#EAEAFC", eventText: "#6161DB",
                               glyphLight: "#5856D6", darkGlyphOnLight: false, darkGlyphOnDark: false,
                               solid: "#5856D6", darkGlyphOnSolid: false)
        case .purple:
            return PaletteSpec(palette: .purple, light: "#AF52DE", dark: "#C77DFF", onSoftLight: "#8A2DB8", onSoftDark: "#DDB2FF",
                               eventFill: "#F4EAFC", eventText: "#994AD8",
                               glyphLight: "#AF52DE", darkGlyphOnLight: false, darkGlyphOnDark: false,
                               solid: "#AF52DE", darkGlyphOnSolid: false)
        case .pink:
            return PaletteSpec(palette: .pink, light: "#EC4899", dark: "#F472B6", onSoftLight: "#B71C6A", onSoftDark: "#FBB0D5",
                               eventFill: "#FDEAF3", eventText: "#D62678",
                               glyphLight: "#E8408F", darkGlyphOnLight: false, darkGlyphOnDark: false,
                               solid: "#EA3890", darkGlyphOnSolid: false)
        case .red:
            return PaletteSpec(palette: .red, light: "#F04452", dark: "#FF6B76", onSoftLight: "#BD1D2B", onSoftDark: "#FFA3AA",
                               eventFill: "#FDE8EA", eventText: "#DE2130",
                               glyphLight: "#F04452", darkGlyphOnLight: false, darkGlyphOnDark: false,
                               solid: "#EF3847", darkGlyphOnSolid: false)
        case .orange:
            return PaletteSpec(palette: .orange, light: "#FF8A1F", dark: "#FF9F45", onSoftLight: "#A34C00", onSoftDark: "#FFC48A",
                               eventFill: "#FEF0E2", eventText: "#B16011",
                               glyphLight: "#DC6A00", darkGlyphOnLight: false, darkGlyphOnDark: true,
                               solid: "#E36D00", darkGlyphOnSolid: false)
        case .yellow:
            return PaletteSpec(palette: .yellow, light: "#F5B800", dark: "#FFD43B", onSoftLight: "#856100", onSoftDark: "#FFE38A",
                               eventFill: "#FCF4DE", eventText: "#94710B",
                               glyphLight: "#B38600", darkGlyphOnLight: true, darkGlyphOnDark: true,
                               solid: "#F5B800", darkGlyphOnSolid: true)
        case .green:
            return PaletteSpec(palette: .green, light: "#03B26C", dark: "#2FD18A", onSoftLight: "#027245", onSoftDark: "#8BE8BD",
                               eventFill: "#E1F5EC", eventText: "#1C8455",
                               glyphLight: "#039B5E", darkGlyphOnLight: false, darkGlyphOnDark: true,
                               solid: "#03A061", darkGlyphOnSolid: false)
        case .mint:
            return PaletteSpec(palette: .mint, light: "#2BC4A6", dark: "#5FE0C4", onSoftLight: "#0A7361", onSoftDark: "#9AF0DC",
                               eventFill: "#E2F7F3", eventText: "#1F8371",
                               glyphLight: "#229A83", darkGlyphOnLight: true, darkGlyphOnDark: true,
                               solid: "#2BC4A6", darkGlyphOnSolid: true)
        case .teal:
            return PaletteSpec(palette: .teal, light: "#1795AE", dark: "#3FC2DB", onSoftLight: "#0D6C80", onSoftDark: "#95E0EE",
                               eventFill: "#E1F2F6", eventText: "#207D90",
                               glyphLight: "#1590A8", darkGlyphOnLight: false, darkGlyphOnDark: true,
                               solid: "#1589A0", darkGlyphOnSolid: false)
        case .cyan:
            return PaletteSpec(palette: .cyan, light: "#32ADE6", dark: "#64D2FF", onSoftLight: "#0B6C9B", onSoftDark: "#A8E6FF",
                               eventFill: "#E3F4FB", eventText: "#227CA7",
                               glyphLight: "#1992CA", darkGlyphOnLight: true, darkGlyphOnDark: true,
                               solid: "#32ADE6", darkGlyphOnSolid: true)
        case .brown:
            return PaletteSpec(palette: .brown, light: "#A47C55", dark: "#C29D72", onSoftLight: "#7A5631", onSoftDark: "#E3C7A3",
                               eventFill: "#F3EEE9", eventText: "#8A6E51",
                               glyphLight: "#A47C55", darkGlyphOnLight: false, darkGlyphOnDark: false,
                               solid: "#926E4B", darkGlyphOnSolid: false)
        case .gray:
            return PaletteSpec(palette: .gray, light: "#8B95A1", dark: "#8E949E", onSoftLight: "#4E5968", onSoftDark: "#CDD2D9",
                               eventFill: "#F0F1F3", eventText: "#6B7584",
                               glyphLight: "#7E8997", darkGlyphOnLight: false, darkGlyphOnDark: false,
                               solid: "#6B7684", darkGlyphOnSolid: false)
        }
    }
}
