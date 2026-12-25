import SwiftUI

/// 설정 앱처럼 색이 꽉 찬 둥근 사각형(continuous) 안의 아이콘 (관리 화면 목록 행 앞).
/// 크기 30 기본, 모서리는 크기의 24% (설정 앱 비율).
///
///     Label {
///         Text("매달 예산")
///     } icon: {
///         SettingsIcon(symbol: "wonsign.circle.fill", color: Theme.accentText)
///     }
///     SettingsIcon(symbol: "creditcard.fill", palette: .orange)   // 팔레트 색: 글자색까지 알아서
struct SettingsIcon: View {
    private let symbol: String
    private let color: Color
    private let glyphColor: Color
    private let size: CGFloat

    /// - Parameters:
    ///   - symbol: SF Symbol 이름
    ///   - color: 바탕 색 (아이콘은 흰색)
    ///   - size: 한 변 길이 (기본 30)
    init(symbol: String, color: Color, size: CGFloat = 30) {
        self.symbol = symbol
        self.color = color
        self.glyphColor = .white
        self.size = size
    }

    /// 팔레트 색 버전: 바탕은 `solidFill`, 아이콘은 그 위에서 잘 보이는 `onSolid` (노랑·민트·하늘은 어두운 아이콘)
    init(symbol: String, palette: PaletteColor, size: CGFloat = 30) {
        self.symbol = symbol
        self.color = palette.solidFill
        self.glyphColor = palette.onSolid
        self.size = size
    }

    var body: some View {
        Image(systemName: symbol)
            .symbolRenderingMode(.monochrome)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(glyphColor)
            .frame(width: size, height: size)
            .background(color, in: RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
            .accessibilityHidden(true)
    }
}
