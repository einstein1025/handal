import SwiftUI

/// 동그란 아이콘 버튼 (검색, 닫기, 더보기, 설정). 보이는 원은 34pt(머리글은 40pt), 눌리는 영역은 44pt 이상.
/// 아이콘만 있으므로 VoiceOver 이름(`label`)을 꼭 넘긴다.
///
/// | 스타일 | 바탕 | 쓰는 곳 |
/// |---|---|---|
/// | `.filled` | 회색 원 (`Theme.elevated`) | 카드·시트 위 |
/// | `.header` | 조금 큰 회색 원 + 가는 선 그림 | 달력·가계부 머리글 (옆의 `HeaderAddButton` 과 한 벌) |
/// | `.tinted` | 옅은 노란 원 + 갈색 아이콘 | 강조하고 싶은 동작 |
/// | `.plain` | 원 없음 | 내비게이션 바처럼 아이콘만 |
/// | `.floating` | 떠 있는 표면 (iOS 26 Liquid Glass) | 스크롤 내용 위에 떠 있는 버튼 |
///
///     GlyphCircleButton("magnifyingglass", label: "검색", style: .header) { router.present(.search) }
///     GlyphCircleButton("xmark", label: "닫기") { dismiss() }
struct GlyphCircleButton: View {
    enum Style {
        case filled
        case header
        case tinted
        case plain
        case floating
    }

    /// 머리글 단추의 원 지름. 사용자가 준 그림에서 쟀다 (2026-12-29).
    /// 그림은 조금 줄어 있어 1pt 가 0.905px 이다 (탭 밑의 선이 그림에서 327px, 앱에서 362pt). 그림의 36px 이 40pt 다.
    static let headerDiameter: CGFloat = 40
    /// 머리글에서 나란한 두 단추의 간격. 눌리는 자리(44pt)끼리 이만큼 떼면 원 사이가 그림처럼 10pt 가 된다
    static let headerSpacing: CGFloat = 6

    private let systemImage: String
    private let label: String
    private let style: Style
    private let diameter: CGFloat
    private let action: () -> Void

    /// - Parameters:
    ///   - systemImage: SF Symbol 이름
    ///   - label: VoiceOver 가 읽을 이름 ("검색", "닫기")
    ///   - style: 바탕 모양 (기본 회색 원)
    ///   - diameter: 보이는 원 지름 (기본 34, 머리글 모양은 40). 눌리는 영역은 항상 44pt 이상.
    ///   - action: 눌렀을 때
    init(
        _ systemImage: String,
        label: String,
        style: Style = .filled,
        diameter: CGFloat? = nil,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.label = label
        self.style = style
        self.diameter = diameter ?? (style == .header ? GlyphCircleButton.headerDiameter : 34)
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            circle
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.88))
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var circle: some View {
        if style == .floating {
            glyph
                .frame(width: diameter, height: diameter)
                .floatingSurface(in: Circle())
        } else {
            glyph
                .frame(width: diameter, height: diameter)
                .background(fill, in: Circle())
        }
    }

    @ViewBuilder
    private var glyph: some View {
        if style == .header && systemImage == "magnifyingglass" {
            HeaderGlyph(.search, color: foreground)
        } else {
            Image(systemName: systemImage)
                .symbolRenderingMode(.monochrome)
                .font(.system(size: (diameter * 0.42).rounded(), weight: style == .header ? .medium : .semibold))
                .foregroundStyle(foreground)
        }
    }

    private var foreground: Color {
        switch style {
        case .tinted:
            return Theme.accentText
        case .header:
            return Theme.textSecondary
        case .filled, .plain, .floating:
            return Theme.textPrimary
        }
    }

    private var fill: Color {
        switch style {
        case .filled, .header:
            return Theme.elevated
        case .tinted:
            return Theme.accentSoft
        case .plain, .floating:
            return Color.clear
        }
    }
}

// MARK: - HeaderGlyph

/// 머리글 단추 안의 돋보기와 +. 기본 심볼보다 가늘고 끝이 둥근 선이다.
/// 크기와 굵기는 사용자가 준 그림에서 쟀다: 돋보기 17.6pt(선 2.1), + 14.4pt(선 2.3) (2026-12-29).
struct HeaderGlyph: View {
    enum Kind {
        case search
        case plus
    }

    private let kind: Kind
    private let color: Color

    init(_ kind: Kind, color: Color) {
        self.kind = kind
        self.color = color
    }

    var body: some View {
        LineIconShape(drawing: kind == .search ? HeaderGlyph.searchPath : HeaderGlyph.plusPath)
            .stroke(color, style: StrokeStyle(lineWidth: kind == .search ? 2.1 : 2.3, lineCap: .round, lineJoin: .round))
            // 24×24 칸에 그린 그림을 그림 속 크기에 맞게 조금 키운다
            .frame(width: 26.5, height: 26.5)
            .accessibilityHidden(true)
    }

    private static let searchPath = Path { path in
        path.addEllipse(in: CGRect(x: 5, y: 5, width: 12.4, height: 12.4))
        path.move(to: CGPoint(x: 15.6, y: 15.6))
        path.addLine(to: CGPoint(x: 19, y: 19))
    }

    private static let plusPath = Path { path in
        path.move(to: CGPoint(x: 6.5, y: 12))
        path.addLine(to: CGPoint(x: 17.5, y: 12))
        path.move(to: CGPoint(x: 12, y: 6.5))
        path.addLine(to: CGPoint(x: 12, y: 17.5))
    }
}
