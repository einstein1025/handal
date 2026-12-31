import SwiftUI

// MARK: - Card

/// 옅은 회색 카드. 모서리 22(continuous), 안쪽 여백 20, 그림자 없음.
/// 가계부처럼 흰 바탕에 그대로 펼치는 화면에서는 `.plainCards()` 를 붙이면 바탕과 여백 없이 내용만 그리고 제목이 커진다.
/// 안의 뷰들은 왼쪽 정렬로 세로로 쌓이고 가로로 꽉 찬다.
///
///     Card {
///         CardHeader(title: "카테고리", actionTitle: "전체보기") { showAll() }
///         CategoryDonut(...)
///     }
///
///     Card(padding: 0) { ... }                      // 안에서 여백을 직접 정할 때
///     Card(background: Theme.accentSoft) { ... }    // 강조 카드 (예산 정하기 안내 등)
struct Card<Content: View>: View {
    private let padding: CGFloat
    private let spacing: CGFloat
    private let background: Color
    private let content: Content

    @Environment(\.cardIsPlain) private var isPlain

    /// - Parameters:
    ///   - padding: 안쪽 여백 (기본 20)
    ///   - spacing: 안의 뷰 사이 간격 (기본 16)
    ///   - background: 카드 바탕 (기본 `Theme.card`)
    init(
        padding: CGFloat = Theme.cardPadding,
        spacing: CGFloat = 16,
        background: Color = Theme.card,
        @ViewBuilder content: () -> Content
    ) {
        self.padding = padding
        self.spacing = spacing
        self.background = background
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            content
        }
        .padding(isPlain ? 0 : padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if !isPlain {
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .fill(background)
            }
        }
    }
}

// MARK: - Plain cards

private struct CardIsPlainKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// true 면 `Card` 가 바탕과 여백을 그리지 않는다
    var cardIsPlain: Bool {
        get { self[CardIsPlainKey.self] }
        set { self[CardIsPlainKey.self] = newValue }
    }
}

extension View {
    /// 안의 `Card` 를 상자 없이 흰 바탕에 바로 놓는다 (가계부, 카테고리 상세, 카드 창)
    func plainCards() -> some View {
        environment(\.cardIsPlain, true)
    }
}

// MARK: - CardHeader

/// 카드 제목 줄: 제목(17 semibold) + 설명(선택) + 오른쪽 값(선택) + 오른쪽 링크 "전체보기 ›"(선택).
/// - 제목이 길면 조금 줄어들고, 오른쪽 링크는 절대 잘리지 않는다.
/// - 링크는 눌리는 영역이 44pt 이지만 줄 높이는 늘리지 않는다 (링크가 있는 카드와 없는 카드의 위쪽 여백이 같다).
/// - VoiceOver 에서 제목은 머리글로 읽힌다.
///
///     CardHeader(title: "예산", trailingText: "65%")
///     CardHeader(title: "고정 지출·수입", subtitle: "이번 달 6건", actionTitle: "관리") { openRules() }
struct CardHeader: View {
    private let title: String
    private let subtitle: String?
    private let trailingText: String?
    private let actionTitle: String?
    private let action: (() -> Void)?

    /// - Parameters:
    ///   - title: 카드 제목
    ///   - subtitle: 제목 아래 작은 설명 (최대 2줄)
    ///   - trailingText: 오른쪽에 보이는 값 (예: "65%")
    ///   - actionTitle: 오른쪽 링크 글자 (예: "전체보기"). action 과 함께 줘야 보인다.
    ///   - action: 링크를 눌렀을 때
    init(
        title: String,
        subtitle: String? = nil,
        trailingText: String? = nil,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
        self.trailingText = trailingText
        self.actionTitle = actionTitle
        self.action = action
    }

    /// 제목만 앞에 이름 없이 넘기는 편의 버전: `CardHeader("카테고리")`
    init(
        _ title: String,
        subtitle: String? = nil,
        trailingText: String? = nil,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.init(title: title, subtitle: subtitle, trailingText: trailingText, actionTitle: actionTitle, action: action)
    }

    @Environment(\.cardIsPlain) private var isPlain
    /// 흰 바탕에 바로 놓일 때의 제목 크기
    @ScaledMetric(relativeTo: .headline) private var plainTitleSize: CGFloat = 17

    /// 링크의 보이지 않는 위아래 터치 여백 (글자 높이 18 + 2 × 13 = 44pt)
    private let linkTouchPadding: CGFloat = 13

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(isPlain ? Font.system(size: plainTitleSize, weight: .bold) : Font.headline)
                    .foregroundStyle(Theme.textPrimary)
                    .shrinksOnlyIfNeeded(0.85)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if let trailingText, !trailingText.isEmpty {
                Text(trailingText)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .shrinksOnlyIfNeeded(0.7)
                    .layoutPriority(1)
            }
            if let actionTitle, let action {
                Button(action: action) {
                    HStack(spacing: 2) {
                        Text(actionTitle)
                            .font(.subheadline.weight(.medium))
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .accessibilityHidden(true)
                    }
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .padding(.vertical, linkTouchPadding)
                    .padding(.leading, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(SoftPressButtonStyle())
                .fixedSize()
                // 터치 영역은 그대로 두고 줄 높이에는 넣지 않는다.
                .padding(.vertical, -linkTouchPadding)
                .layoutPriority(2)
                .accessibilityLabel(title + " " + actionTitle)
            }
        }
    }
}
