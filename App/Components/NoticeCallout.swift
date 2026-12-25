import SwiftUI

/// 카드·편집 화면 안의 안내 상자: 옅은 색 둥근 면 + 아이콘 + 설명(여러 줄, 잘리지 않음) + 선택 링크.
/// 편집 화면의 도움말, 예산 상태 문장, 할부 미리보기 설명처럼 "읽고 지나가는" 문장에 쓴다.
///
/// | tone | 바탕 / 아이콘 |
/// |---|---|
/// | `.neutral` | 회색 / 회색 |
/// | `.accent` (기본) | 옅은 파랑 / 파랑 |
/// | `.success` | 옅은 초록 / 초록 |
/// | `.warning` | 옅은 주황 / 주황 |
/// | `.danger` | 옅은 빨강 / 빨강 |
///
/// 글자는 항상 기본 글자색이라 어떤 tone 이든 잘 읽힌다.
///
///     NoticeCallout("고정 지출로 자동 기록됐어요", systemImage: "repeat",
///                   actionTitle: "고정 지출 보기") { openRule() }
///     NoticeCallout("끝전은 1회차에 더해요", tone: .neutral)
///     NoticeCallout("이번 달 예산을 32,000원 넘었어요", systemImage: "exclamationmark.triangle.fill", tone: .danger)
struct NoticeCallout: View {
    enum Tone {
        case neutral
        case accent
        case success
        case warning
        case danger
    }

    private let message: String
    private let systemImage: String?
    private let tone: Tone
    private let isBoxed: Bool
    private let actionTitle: String?
    private let action: (() -> Void)?

    /// - Parameters:
    ///   - message: 안내 문장 (여러 줄 가능)
    ///   - systemImage: 앞에 붙일 SF Symbol (nil 이면 아이콘 없음)
    ///   - tone: 색 분위기
    ///   - isBoxed: 색 상자를 깔지. 카드 안에서는 false 로 두면 상자 없이 아이콘과 문장만 보인다
    ///   - actionTitle: 문장 아래 링크 글자 (action 과 함께 줘야 보인다)
    ///   - action: 링크를 눌렀을 때
    init(
        _ message: String,
        systemImage: String? = "info.circle.fill",
        tone: Tone = .accent,
        isBoxed: Bool = true,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.message = message
        self.systemImage = systemImage
        self.tone = tone
        self.isBoxed = isBoxed
        self.actionTitle = actionTitle
        self.action = action
    }

    private var hasAction: Bool { actionTitle != nil && action != nil }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let systemImage {
                Image(systemName: systemImage)
                    .symbolRenderingMode(.monochrome)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(iconColor)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let actionTitle, let action {
                    Button(action: action) {
                        HStack(spacing: 2) {
                            Text(actionTitle)
                                .lineLimit(1)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.bold))
                                .accessibilityHidden(true)
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(linkColor)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SoftPressButtonStyle())
                    // 터치 영역(44pt)은 그대로, 상자 높이에는 넣지 않는다
                    .padding(.vertical, -10)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, isBoxed ? 14 : 0)
        .padding(.vertical, isBoxed ? 12 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isBoxed ? background : Color.clear, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
        .accessibilityElement(children: hasAction ? AccessibilityChildBehavior.contain : AccessibilityChildBehavior.combine)
    }

    private var iconColor: Color {
        switch tone {
        case .neutral: return Theme.textSecondary
        case .accent: return Theme.accentText
        case .success: return Theme.success
        case .warning: return Theme.warning
        case .danger: return Theme.danger
        }
    }

    private var linkColor: Color {
        switch tone {
        case .neutral, .accent: return Theme.accentText
        case .success: return Theme.successText
        case .warning: return Theme.warningText
        case .danger: return Theme.dangerText
        }
    }

    private var background: Color {
        switch tone {
        case .neutral: return Theme.elevated
        case .accent: return Theme.accentSoft
        case .success: return Theme.successSoft
        case .warning: return Theme.warningSoft
        case .danger: return Theme.dangerSoft
        }
    }
}
