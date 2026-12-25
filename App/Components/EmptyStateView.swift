import SwiftUI

/// 비어 있을 때 보여 주는 안내: 옅은 노란 원 안의 아이콘(또는 오리) + 제목 + 설명 + (선택) 버튼.
/// 다음에 무엇을 하면 되는지 알려 주는 문장을 넣는다. 문장은 줄바꿈되며 잘리지 않는다.
///
/// - 기본: 화면·큰 카드 전체를 채우는 크기 (아이콘 64, 위아래 여백 32).
/// - `isCompact: true`: 시트·카드 안의 한 구역용 (아이콘 44, 위아래 여백 20). 하루 상세의 "일정이 없어요" 등.
///
///     EmptyStateView(symbol: "tray",
///                    title: "아직 기록이 없어요",
///                    message: "+ 버튼을 눌러 첫 지출을 기록해 보세요",
///                    actionTitle: "지출 기록하기") { router.quickAdd(.expense, now: store.now) }
///
///     EmptyStateView(symbol: "calendar", title: "일정이 없어요", isCompact: true)
struct EmptyStateView: View {
    private let symbol: String
    private let title: String
    private let message: String?
    private let isCompact: Bool
    private let showsDuck: Bool
    private let actionTitle: String?
    private let action: (() -> Void)?

    init(
        symbol: String,
        title: String,
        message: String? = nil,
        isCompact: Bool = false,
        showsDuck: Bool = false,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.symbol = symbol
        self.title = title
        self.message = message
        self.isCompact = isCompact
        self.showsDuck = showsDuck
        self.actionTitle = actionTitle
        self.action = action
    }

    private var iconSize: CGFloat { isCompact ? 44 : 64 }

    var body: some View {
        VStack(spacing: isCompact ? 6 : 10) {
            Group {
                if showsDuck {
                    Image("DuckStand")
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(height: isCompact ? 84 : 112)
                } else {
                    Image(systemName: symbol)
                        .symbolRenderingMode(.monochrome)
                        .font(.system(size: isCompact ? 19 : 26, weight: .semibold))
                        .foregroundStyle(Theme.accentText)
                        .frame(width: iconSize, height: iconSize)
                        .background(Theme.accentSoft, in: Circle())
                }
            }
            .padding(.bottom, isCompact ? 4 : 6)
            .accessibilityHidden(true)

            Text(title)
                .font(isCompact ? Font.subheadline.weight(.semibold) : Font.headline)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            if let message, !message.isEmpty {
                Text(message)
                    .font(isCompact ? Font.footnote : Font.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accentText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 40)
                        .background(Theme.accentSoft, in: Capsule())
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                }
                .buttonStyle(SoftPressButtonStyle())
                .padding(.top, isCompact ? 6 : 8)
            }
        }
        .padding(.vertical, isCompact ? 20 : 32)
        .padding(.horizontal, isCompact ? 16 : 24)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }
}
