import SwiftUI

/// 가계부 맨 위의 요약 · 내역 · 분석. 글자만 있는 탭이고, 고른 탭 밑의 짧은 선이 옆으로 미끄러진다.
///
///     LedgerTabs(selection: router.ledgerPage) { page in … }
struct LedgerTabs: View {
    let selection: LedgerPage
    let onSelect: (LedgerPage) -> Void

    @Namespace private var underline

    var body: some View {
        HStack(spacing: 0) {
            ForEach(LedgerPage.allCases) { page in
                tab(page)
            }
        }
        .background(alignment: .bottom) {
            Rectangle()
                .fill(Theme.separator)
                .frame(height: 0.75)
        }
        .animation(Motion.settle, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func tab(_ page: LedgerPage) -> some View {
        let isSelected = page == selection
        return Button {
            onSelect(page)
        } label: {
            Text(page.title)
                .font(.subheadline.weight(isSelected ? .bold : .medium))
                .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 42)
                .overlay(alignment: .bottom) {
                    if isSelected {
                        Capsule()
                            .fill(Theme.textPrimary)
                            .frame(width: 64, height: 2)
                            .matchedGeometryEffect(id: "underline", in: underline)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.94))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}
