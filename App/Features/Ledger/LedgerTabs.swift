import SwiftUI

/// 가계부 맨 위의 요약 · 내역 · 분석. 글자만 있는 탭이고, 고른 탭 밑의 짧은 선이 옆으로 미끄러진다.
/// 누르거나 화면을 옆으로 밀면 바뀐다. 가벼운 햅틱은 어느 쪽이든 여기서 한 번만 준다.
///
/// 고른 화면은 여기서 `router` 로 바로 읽는다. 옆으로 미는 도중에 바뀌므로, 머리글 전체가 아니라 이 줄만 다시 그리게 한다.
/// 화면이 밀려 가는 것은 `LedgerPagePager` 가 맡는다.
struct LedgerTabs: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let underlineWidth: CGFloat = 64

    init() {}

    var body: some View {
        let selection = router.ledgerPage
        HStack(spacing: 0) {
            ForEach(LedgerPage.allCases) { page in
                tab(page, isSelected: page == selection)
            }
        }
        .background(alignment: .bottom) {
            Rectangle()
                .fill(Theme.separator)
                .frame(height: 0.75)
        }
        .overlay(alignment: .bottom) {
            underline(below: selection)
        }
        .animation(reduceMotion ? nil : Motion.settle, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func tab(_ page: LedgerPage, isSelected: Bool) -> some View {
        Button {
            router.showLedgerPage(page)
        } label: {
            Text(page.title)
                .font(.subheadline.weight(isSelected ? .bold : .medium))
                .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.94))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    /// 선은 하나뿐이고 자리만 옮긴다. 세 탭의 폭이 같아서 몇 번째 탭인지로 자리가 정해진다
    private func underline(below selection: LedgerPage) -> some View {
        GeometryReader { proxy in
            let tabWidth: CGFloat = proxy.size.width / CGFloat(LedgerPage.allCases.count)
            let center: CGFloat = tabWidth * (CGFloat(selection.rawValue) + 0.5)
            Capsule()
                .fill(Theme.textPrimary)
                .frame(width: underlineWidth, height: 2)
                .offset(x: center - underlineWidth / 2)
        }
        .frame(height: 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
