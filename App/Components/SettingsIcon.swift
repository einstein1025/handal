import SwiftUI

/// 설정 줄 앞의 아이콘: 색 바탕 없이 회색 선으로만 그린다 (머니차곡 설정을 참고, 사용자 요청 2026-12-26).
/// 색이 꽉 찬 네모를 쓰면 설정 화면만 다른 앱처럼 보인다.
///
///     SettingsIcon(symbol: "creditcard")
///     SettingsIcon(symbol: "trash", color: Theme.danger)
struct SettingsIcon: View {
    private let symbol: String
    private let color: Color

    /// - Parameters:
    ///   - symbol: SF Symbol 이름 (안이 빈 선 모양)
    ///   - color: 선 색 (기본 회색)
    init(symbol: String, color: Color = Theme.textSecondary) {
        self.symbol = symbol
        self.color = color
    }

    var body: some View {
        Image(systemName: symbol)
            .symbolRenderingMode(.monochrome)
            .font(.system(size: 19, weight: .medium))
            .foregroundStyle(color)
            .frame(width: 28, height: 28)
            .accessibilityHidden(true)
    }
}
