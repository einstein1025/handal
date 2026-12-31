import SwiftUI

/// 가계부 맨 위의 요약 · 내역 · 분석. 글자만 있는 탭이고, 고른 탭만 굵은 갈색이다 (사용자가 만든 그림, 2026-12-31. 밑줄은 뺐다).
/// 누르거나 화면을 옆으로 밀면 바뀐다. 가벼운 햅틱은 어느 쪽이든 여기서 한 번만 준다.
///
/// 고른 화면은 여기서 `router` 로 바로 읽는다. 옆으로 미는 도중에 바뀌므로, 머리글 전체가 아니라 이 줄만 다시 그리게 한다.
/// 화면이 밀려 가는 것은 `LedgerPagePager` 가 맡는다.
struct LedgerTabs: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {}

    var body: some View {
        let selection = router.ledgerPage
        HStack(spacing: 0) {
            ForEach(LedgerPage.allCases) { page in
                tab(page, isSelected: page == selection)
            }
        }
        .animation(reduceMotion ? nil : Motion.settle, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func tab(_ page: LedgerPage, isSelected: Bool) -> some View {
        Button {
            router.showLedgerPage(page)
        } label: {
            Text(page.title)
                .font(.subheadline.weight(isSelected ? .bold : .medium))
                .foregroundStyle(isSelected ? Theme.accentText : Theme.textSecondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.94))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}
