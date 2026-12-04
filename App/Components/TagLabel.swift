import SwiftUI

// MARK: - TagLabel

/// 작은 캡슐 태그 ("할부 1/3", "반복", "예정", "보관됨", "신용").
/// 절대 잘리거나 줄바꿈되지 않는다 (`fixedSize`). 옆의 제목이 먼저 줄어든다.
///
/// 글자가 12pt 로 작으므로 색 글자는 `palette:` 버전을 먼저 쓴다 (옅은 배경 위 4.5:1 이상 보장).
/// `tint:` 버전은 tint 색을 글자에 그대로 쓰므로 진한 색(danger 등)에만 쓴다.
///
///     TagLabel("보관됨")                        // 회색
///     TagLabel("오늘", palette: .blue)          // 옅은 파랑 + 진한 파란 글자
///     TagLabel("신용", palette: method.color)   // 그 색의 옅은 배경
///     TagLabel("반복", systemImage: "repeat")   // 작은 아이콘이 붙은 태그
struct TagLabel: View {
    private let text: String
    private let foreground: Color
    private let background: Color
    private let systemImage: String?

    /// tint 가 없으면 회색 태그, 있으면 그 색의 옅은 배경 + 그 색 글자
    init(_ text: String, tint: Color? = nil, systemImage: String? = nil) {
        self.text = text
        self.systemImage = systemImage
        if let tint {
            self.foreground = tint
            self.background = tint.opacity(0.12)
        } else {
            self.foreground = Theme.textSecondary
            self.background = Theme.elevated
        }
    }

    /// 팔레트 색의 옅은 배경 (softFill) + 잘 읽히는 글자 (onSoft)
    init(_ text: String, palette: PaletteColor, systemImage: String? = nil) {
        self.text = text
        self.systemImage = systemImage
        self.foreground = palette.onSoft
        self.background = palette.softFill
    }

    /// 색을 직접 정할 때
    init(_ text: String, foreground: Color, background: Color, systemImage: String? = nil) {
        self.text = text
        self.systemImage = systemImage
        self.foreground = foreground
        self.background = background
    }

    var body: some View {
        HStack(spacing: 3) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.bold))
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(background, in: Capsule())
        .fixedSize()
        .layoutPriority(1)
    }
}

// MARK: - PendingBadge

/// "예정" 태그. 오늘 이후 날짜의 내역(아직 지출 합계에 들어가지 않은 금액)에 붙인다.
/// 옅은 파랑 바탕 + 진한 파랑 글자 (작은 글자도 4.5:1 이상).
struct PendingBadge: View {
    private let title: String

    init(_ title: String = "예정") {
        self.title = title
    }

    var body: some View {
        TagLabel(title, palette: .blue)
    }
}
