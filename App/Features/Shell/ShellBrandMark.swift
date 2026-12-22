import SwiftUI

/// 앱 아이콘과 같은 모양의 브랜드 마크: 둥근 타일 + 지갑 달력 그림(BrandMark).
/// 잠금 화면, 앱 전환기 가림막, 온보딩 첫 화면, 설정 맨 아래에 쓴다. 장식이므로 VoiceOver 에서 숨긴다.
/// 그림은 docs/make_app_icon.py 가 앱 아이콘과 함께 만든다.
///
///     ShellBrandMark(size: 96, showsHalo: true)
struct ShellBrandMark: View {
    private let size: CGFloat
    private let showsHalo: Bool

    @Environment(\.colorScheme) private var colorScheme

    /// - Parameters:
    ///   - size: 타일 한 변 길이
    ///   - showsHalo: 타일 뒤의 옅은 파란 빛 (레이아웃 크기에는 들어가지 않는다)
    init(size: CGFloat = 96, showsHalo: Bool = false) {
        self.size = size
        self.showsHalo = showsHalo
    }

    private var isDark: Bool { colorScheme == .dark }

    private var tileShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
    }

    var body: some View {
        ZStack {
            if showsHalo {
                halo
            }
            tile
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    // MARK: - Layers

    private var halo: some View {
        Circle()
            .fill(Theme.accent.opacity(isDark ? 0.22 : 0.14))
            .frame(width: size * 1.7, height: size * 1.7)
            .blur(radius: size * 0.28)
            .allowsHitTesting(false)
    }

    private var tile: some View {
        ZStack {
            tileShape
                .fill(backgroundGradient)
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

    private var backgroundGradient: LinearGradient {
        let colors: [Color] = isDark
            ? [Color(hex: "#313131"), Color(hex: "#141414")]
            : [Color(hex: "#FFFFFF"), Color(hex: "#DEEBFF")]
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }
}

#Preview {
    HStack(spacing: 32) {
        ShellBrandMark(size: 96, showsHalo: true)
        ShellBrandMark(size: 64)
    }
    .padding(40)
    .background(Theme.background)
}
