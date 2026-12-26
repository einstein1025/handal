import SwiftUI

/// 앱 아이콘과 같은 모양의 브랜드 마크: 둥근 타일 + 오리가 든 지갑 달력 그림(BrandMark).
/// 잠금 화면, 앱 전환기 가림막, 온보딩 첫 화면, 설정 맨 아래에 쓴다. 장식이므로 VoiceOver 에서 숨긴다.
/// 그림은 docs/make_app_icon.py 가 앱 아이콘과 함께 만든다.
///
///     ShellBrandMark(size: 96)
struct ShellBrandMark: View {
    private let size: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    /// - Parameter size: 타일 한 변 길이
    init(size: CGFloat = 96) {
        self.size = size
    }

    private var isDark: Bool { colorScheme == .dark }

    private var tileShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
    }

    var body: some View {
        tile
            .accessibilityHidden(true)
    }

    // MARK: - Layers

    private var tile: some View {
        ZStack {
            tileShape
                .fill(tileColor)
            Image("BrandMark")
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size * 0.8, height: size * 0.8)
        }
        .frame(width: size, height: size)
        .clipShape(tileShape)
        .overlay {
            tileShape
                .strokeBorder(borderColor, lineWidth: max(0.5, size * 0.006))
        }
        .shadow(color: Color.black.opacity(isDark ? 0.40 : 0.12), radius: size * 0.12, x: 0, y: size * 0.06)
    }

    private var borderColor: Color {
        isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.05)
    }

    /// 앱 아이콘 바탕과 같은 노랑 (docs/make_app_icon.py). 어두운 모드에서도 아이콘처럼 그대로 둔다.
    private var tileColor: Color { Color(hex: "#FFD04A") }
}

#Preview {
    HStack(spacing: 32) {
        ShellBrandMark(size: 96)
        ShellBrandMark(size: 64)
    }
    .padding(40)
    .background(Theme.background)
}
