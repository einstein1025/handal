import SwiftUI

/// 앱 아이콘과 같은 모양의 브랜드 마크: 밤하늘 타일 + 원화 달 + 유리 달력 카드.
/// 잠금 화면, 앱 전환기 가림막, 온보딩 첫 화면에 쓴다. 장식이므로 VoiceOver 에서 숨긴다.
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
            if !isDark {
                stars
            }
            moon
                .position(x: size * 0.625, y: size * 0.344)
            glassCard
                .position(x: size * 0.389, y: size * 0.658)
        }
        .frame(width: size, height: size)
        .clipShape(tileShape)
        .overlay {
            tileShape
                .strokeBorder(Color.white.opacity(isDark ? 0.10 : 0.18), lineWidth: max(0.5, size * 0.006))
        }
        .shadow(color: Color.black.opacity(isDark ? 0.40 : 0.16), radius: size * 0.12, x: 0, y: size * 0.06)
    }

    private var backgroundGradient: LinearGradient {
        let colors: [Color] = isDark
            ? [Color(hex: "#2C2C30"), Color(hex: "#141416")]
            : [Color(hex: "#091442"), Color(hex: "#163496"), Color(hex: "#2F6CFF")]
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var stars: some View {
        ZStack {
            ForEach(shellBrandStars) { star in
                Circle()
                    .fill(Color.white.opacity(star.opacity))
                    .frame(width: size * star.diameter, height: size * star.diameter)
                    .position(x: size * star.x, y: size * star.y)
            }
        }
        .frame(width: size, height: size)
    }

    // MARK: - Moon

    private var moon: some View {
        let diameter = size * 0.46
        return ZStack {
            Circle()
                .fill(Color(hex: "#FFE8BE").opacity(isDark ? 0.22 : 0.35))
                .frame(width: diameter * 1.3, height: diameter * 1.3)
                .blur(radius: diameter * 0.18)
            Circle()
                .fill(moonGradient(diameter: diameter))
                .frame(width: diameter, height: diameter)
            Circle()
                .strokeBorder(Color.white.opacity(0.35), lineWidth: max(0.5, diameter * 0.02))
                .frame(width: diameter, height: diameter)
            Image(systemName: "wonsign")
                .font(.system(size: diameter * 0.5, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(hex: "#FFF8E6"))
                .shadow(color: Color(hex: "#A8641C").opacity(0.45), radius: diameter * 0.02, x: 0, y: diameter * 0.02)
        }
    }

    private func moonGradient(diameter: CGFloat) -> RadialGradient {
        RadialGradient(
            colors: [
                Color(hex: "#FFF8E4"),
                Color(hex: "#FEE4AC"),
                Color(hex: "#F8CA78"),
                Color(hex: "#ECAC46"),
                Color(hex: "#CC7C26")
            ],
            center: UnitPoint(x: 0.28, y: 0.26),
            startRadius: 0,
            endRadius: diameter * 0.95
        )
    }

    // MARK: - Glass calendar card

    private var glassCard: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.11, style: .continuous)
        return ShellBrandCalendarFace(isDark: isDark)
            .padding(size * 0.05)
            .frame(width: size * 0.56, height: size * 0.39)
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(Color.white.opacity(isDark ? 0.06 : 0.16))
                }
            }
            .overlay {
                shape.strokeBorder(Color.white.opacity(isDark ? 0.25 : 0.55), lineWidth: max(0.5, size * 0.008))
            }
            .shadow(color: Color.black.opacity(0.18), radius: size * 0.05, x: 0, y: size * 0.03)
    }
}

// MARK: - Stars

private struct ShellBrandStar: Identifiable {
    let id: Int
    let x: CGFloat
    let y: CGFloat
    let diameter: CGFloat
    let opacity: Double
}

/// 왼쪽 위 하늘의 작은 별들 (타일 크기에 대한 비율)
private let shellBrandStars: [ShellBrandStar] = [
    ShellBrandStar(id: 0, x: 0.164, y: 0.164, diameter: 0.022, opacity: 0.85),
    ShellBrandStar(id: 1, x: 0.293, y: 0.102, diameter: 0.016, opacity: 0.65),
    ShellBrandStar(id: 2, x: 0.115, y: 0.310, diameter: 0.014, opacity: 0.55),
    ShellBrandStar(id: 3, x: 0.393, y: 0.209, diameter: 0.018, opacity: 0.70),
    ShellBrandStar(id: 4, x: 0.908, y: 0.117, diameter: 0.016, opacity: 0.60)
]

// MARK: - Calendar face

/// 유리 카드 안의 작은 달력: 제목 줄, 3 × 7 날짜 점, 여러 날 일정 막대, 금빛 오늘 점.
private struct ShellBrandCalendarFace: View {
    let isDark: Bool

    var body: some View {
        let dark = isDark
        return Canvas { context, canvasSize in
            shellDrawBrandCalendar(in: &context, size: canvasSize, isDark: dark)
        }
    }
}

private func shellDrawBrandCalendar(in context: inout GraphicsContext, size: CGSize, isDark: Bool) {
    let width = size.width
    let height = size.height
    guard width > 0, height > 0 else { return }

    let ink = Color.white.opacity(isDark ? 0.75 : 0.92)
    let faint = Color.white.opacity(isDark ? 0.30 : 0.45)
    let gold = Color(hex: "#F7B53B")

    // 제목 줄
    let titleHeight = height * 0.11
    let titleRect = CGRect(x: 0, y: 0, width: width * 0.42, height: titleHeight)
    context.fill(Path(roundedRect: titleRect, cornerRadius: titleHeight / 2), with: .color(ink))
    let subtitleRect = CGRect(x: width * 0.48, y: 0, width: width * 0.16, height: titleHeight)
    context.fill(Path(roundedRect: subtitleRect, cornerRadius: titleHeight / 2), with: .color(faint))

    // 날짜 점
    let columns = 7
    let rows = 3
    let gridTop = height * 0.30
    let cellWidth = width / CGFloat(columns)
    let cellHeight = (height - gridTop) / CGFloat(rows)
    let dot = min(cellWidth, cellHeight) * 0.34

    for row in 0..<rows {
        for column in 0..<columns {
            let centerX = cellWidth * (CGFloat(column) + 0.5)
            let centerY = gridTop + cellHeight * (CGFloat(row) + 0.5)
            if row == 1 && column == 5 {
                let glowSize = dot * 2.6
                let glowRect = CGRect(x: centerX - glowSize / 2, y: centerY - glowSize / 2, width: glowSize, height: glowSize)
                context.fill(Path(ellipseIn: glowRect), with: .color(gold.opacity(0.35)))
                let todaySize = dot * 1.5
                let todayRect = CGRect(x: centerX - todaySize / 2, y: centerY - todaySize / 2, width: todaySize, height: todaySize)
                context.fill(Path(ellipseIn: todayRect), with: .color(gold))
            } else {
                let dotRect = CGRect(x: centerX - dot / 2, y: centerY - dot / 2, width: dot, height: dot)
                context.fill(Path(ellipseIn: dotRect), with: .color(faint))
            }
        }
    }

    // 첫 줄 2–4번째 칸을 잇는 여러 날 일정 막대
    let barHeight = dot * 1.1
    let barY = gridTop + cellHeight * 0.5 - barHeight / 2
    let barRect = CGRect(x: cellWidth * 1.2, y: barY, width: cellWidth * 2.6, height: barHeight)
    context.fill(Path(roundedRect: barRect, cornerRadius: barHeight / 2), with: .color(ink))
}

#Preview {
    HStack(spacing: 32) {
        ShellBrandMark(size: 96, showsHalo: true)
        ShellBrandMark(size: 64)
    }
    .padding(40)
    .background(Theme.background)
}
