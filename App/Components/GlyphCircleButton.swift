import SwiftUI

/// 동그란 아이콘 버튼 (검색, 닫기, 더보기, 설정). 보이는 원은 34pt, 눌리는 영역은 44pt 이상.
/// 아이콘만 있으므로 VoiceOver 이름(`label`)을 꼭 넘긴다.
///
/// | 스타일 | 바탕 | 쓰는 곳 |
/// |---|---|---|
/// | `.filled` | 회색 원 (`Theme.elevated`) | 카드·시트 위 |
/// | `.header` | 회색 원 + 가는 선 그림 | 달력·가계부 머리글 (옆의 `HeaderAddButton` 과 한 벌) |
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

    /// 머리글과 창 위쪽 단추의 원 지름. 사용자가 만든 그림(32)보다 아주 조금 크게 두어 달 이름 알약(36)과 키가 비슷하다 (2026-12-31)
    static let headerDiameter: CGFloat = 34

    private let systemImage: String
    private let label: String
    private let style: Style
    private let diameter: CGFloat
    private let action: () -> Void

    /// - Parameters:
    ///   - systemImage: SF Symbol 이름
    ///   - label: VoiceOver 가 읽을 이름 ("검색", "닫기")
    ///   - style: 바탕 모양 (기본 회색 원)
    ///   - diameter: 보이는 원 지름 (기본 34). 눌리는 영역은 항상 44pt 이상.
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
        self.diameter = diameter ?? GlyphCircleButton.headerDiameter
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
/// 크기는 사용자가 만든 그림에서 쟀다: 돋보기 16pt, + 13.5pt (2026-12-31).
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
            .stroke(color, style: StrokeStyle(lineWidth: kind == .search ? 2 : 2.2, lineCap: .round, lineJoin: .round))
            .frame(width: 24, height: 24)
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
