import SwiftUI

/// 머리글 오른쪽의 + 버튼. 누르면 메뉴가 열린다: 빠른 입력 / 지출 입력 / 수입 입력 / 일정 추가 (순서 고정).
/// 캘린더와 가계부가 같은 자리에 같은 모양으로 쓴다. 화면 아래에 떠 있으면 달력 칸이나 금액을 가리기 때문이다.
///
///     HeaderAddButton { kind in router.quickAdd(kind) }
struct HeaderAddButton: View {
    private let onSelect: (QuickAddKind) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectionCount = 0

    init(onSelect: @escaping (QuickAddKind) -> Void) {
        self.onSelect = onSelect
    }

    var body: some View {
        Menu {
            menuButton(.quick, title: "빠른 입력")
            Divider()
            menuButton(.expense, title: "지출 입력")
            menuButton(.income, title: "수입 입력")
            Divider()
            menuButton(.event, title: "일정 추가")
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Theme.textOnAccent)
                // 메뉴에서 고르면 + 가 반의반 바퀴 돌며 톡 튄다 (다 돌면 처음과 같은 모양이다)
                .rotationEffect(.degrees(Double(selectionCount) * 90))
                .animation(reduceMotion ? nil : Motion.bounce, value: selectionCount)
                .frame(width: 34, height: 34)
                .background(Theme.accent, in: Circle())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
                .pops(on: selectionCount)
        }
        .menuOrder(.fixed)
        // 메뉴 단추도 다른 단추처럼 눌리면 작아졌다 튕긴다
        .menuStyle(.button)
        .buttonStyle(SoftPressButtonStyle(scale: 0.86))
        .accessibilityLabel("추가")
        .accessibilityHint("지출, 수입, 일정을 추가할 수 있어요")
        .sensoryFeedback(.impact(weight: .light), trigger: selectionCount)
    }

    private func menuButton(_ kind: QuickAddKind, title: String) -> some View {
        Button {
            LabStacks.watch("open-" + title.replacingOccurrences(of: " ", with: ""))
            selectionCount += 1
            onSelect(kind)
        } label: {
            Label(title, systemImage: kind.systemImage)
        }
    }
}
