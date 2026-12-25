import SwiftUI

/// 동그란 아이콘 버튼 (검색, 닫기, 더보기, 설정). 보이는 원은 36pt, 눌리는 영역은 44pt 이상.
/// 아이콘만 있으므로 VoiceOver 이름(`label`)을 꼭 넘긴다.
///
/// | 스타일 | 바탕 | 쓰는 곳 |
/// |---|---|---|
/// | `.filled` | 회색 원 (`Theme.elevated`) | 카드·시트 위 |
/// | `.raised` | 흰 원 (`Theme.card`) | 회색 바탕(`Theme.background`) 위 — 달력·가계부 머리글 |
/// | `.tinted` | 옅은 파랑 원 + 파란 아이콘 | 강조하고 싶은 동작 |
/// | `.plain` | 원 없음 | 내비게이션 바처럼 아이콘만 |
/// | `.floating` | 떠 있는 표면 (iOS 26 Liquid Glass) | 스크롤 내용 위에 떠 있는 버튼 |
///
///     GlyphCircleButton("magnifyingglass", label: "검색", style: .raised) { router.present(.search) }
///     GlyphCircleButton("xmark", label: "닫기") { dismiss() }
struct GlyphCircleButton: View {
    enum Style {
        case filled
        case raised
        case tinted
        case plain
        case floating
    }

    private let systemImage: String
    private let label: String
    private let style: Style
    private let diameter: CGFloat
    private let action: () -> Void

    /// - Parameters:
    ///   - systemImage: SF Symbol 이름
    ///   - label: VoiceOver 가 읽을 이름 ("검색", "닫기")
    ///   - style: 바탕 모양 (기본 회색 원)
    ///   - diameter: 보이는 원 지름 (기본 36). 눌리는 영역은 항상 44pt 이상.
    ///   - action: 눌렀을 때
    init(
        _ systemImage: String,
        label: String,
        style: Style = .filled,
        diameter: CGFloat = 36,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.label = label
        self.style = style
        self.diameter = diameter
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            circle
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.92))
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

    private var glyph: some View {
        Image(systemName: systemImage)
            .symbolRenderingMode(.monochrome)
            .font(.system(size: (diameter * 0.42).rounded(), weight: .semibold))
            .foregroundStyle(foreground)
    }

    private var foreground: Color {
        switch style {
        case .tinted:
            return Theme.accentText
        case .filled, .raised, .plain, .floating:
            return Theme.textPrimary
        }
    }

    private var fill: Color {
        switch style {
        case .filled:
            return Theme.elevated
        case .raised:
            return Theme.card
        case .tinted:
            return Theme.accentSoft
        case .plain, .floating:
            return Color.clear
        }
    }
}
