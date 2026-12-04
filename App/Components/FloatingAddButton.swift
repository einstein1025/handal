import SwiftUI

/// 화면 오른쪽 아래에 떠 있는 + 버튼 (지름 58, 강조색).
/// 누르면 메뉴가 열린다: 지출 기록 / 수입 기록 / 일정 추가 (순서 고정).
/// iOS 26 에서는 강조색 Liquid Glass, 그 이전에는 강조색 원 + 옅은 그림자.
///
///     .overlay(alignment: .bottomTrailing) {
///         FloatingAddButton { kind in router.quickAdd(kind, now: store.now) }
///             .padding(.trailing, 20)
///             .padding(.bottom, 16)
///     }
struct FloatingAddButton: View {
    private let kinds: [QuickAddKind]
    private let onSelect: (QuickAddKind) -> Void

    @State private var selectionCount = 0

    /// - Parameters:
    ///   - kinds: 메뉴에 보일 항목 (기본: 지출, 수입, 일정)
    ///   - onSelect: 항목을 골랐을 때
    init(kinds: [QuickAddKind] = QuickAddKind.allCases, onSelect: @escaping (QuickAddKind) -> Void) {
        self.kinds = kinds
        self.onSelect = onSelect
    }

    var body: some View {
        Menu {
            ForEach(kinds) { kind in
                Button {
                    selectionCount += 1
                    onSelect(kind)
                } label: {
                    Label(menuTitle(for: kind), systemImage: kind.systemImage)
                }
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Theme.textOnAccent)
                .frame(width: Theme.floatingButtonSize, height: Theme.floatingButtonSize)
                .floatingSurface(in: Circle(), tint: Theme.accent)
                .contentShape(Circle())
        }
        .menuOrder(.fixed)
        .accessibilityLabel("추가")
        .accessibilityHint("지출, 수입, 일정을 추가할 수 있어요")
        .sensoryFeedback(.impact(weight: .light), trigger: selectionCount)
    }

    private func menuTitle(for kind: QuickAddKind) -> String {
        switch kind {
        case .expense: return "지출 기록"
        case .income: return "수입 기록"
        case .event: return "일정 추가"
        }
    }
}
